# frozen_string_literal: true

require "spec_helper"

# The loader has to leave each division with its caches already built, otherwise
# the division pages 500 for as long as it takes the separate cache rake task to
# catch up. See https://github.com/openaustralia/theyvoteforyou/issues/1641
describe DataLoader::Debates do
  describe ".load!" do
    subject(:load_divisions) { described_class.load!(date) }

    let(:date) { Date.new(2009, 11, 25) }
    let(:xml) { File.read(File.expand_path("../../fixtures/2009-11-25.xml", __dir__)) }

    def url_for(house)
      "#{Rails.configuration.xml_data_base_url}scrapedxml/#{house}_debates/#{date}.xml"
    end

    before do
      stub_request(:get, url_for("representatives")).to_return(body: xml, headers: { "Content-Type" => "text/xml" })
      stub_request(:get, url_for("senate")).to_return(status: 404)

      # Every member the XML votes reference has to exist or the loader raises.
      # Split them across two parties so the whip guesses are meaningful.
      xml.scan(%r{uk\.org\.publicwhip/member/(\d+)}).flatten.uniq.each_with_index do |id, i|
        Member.create!(gid: "uk.org.publicwhip/member/#{id}",
                       source_gid: "", title: "", first_name: "Member", last_name: id,
                       constituency: "", party: i.even? ? "Party A" : "Party B",
                       house: "representatives",
                       entered_house: Date.new(2000, 1, 1), left_house: Date.new(2020, 1, 1),
                       person: create(:person))
      end
    end

    it "loads the divisions" do
      load_divisions
      expect(Division.count).to eq(2)
    end

    it "builds a division_info for every division it loads" do
      load_divisions
      expect(Division.all).to all(satisfy { |d| d.division_info.present? })
    end

    it "builds whips for every division it loads" do
      load_divisions
      expect(Division.all).to all(satisfy { |d| d.whips.any? })
    end

    it "leaves every division with a known outcome" do
      load_divisions
      expect(Division.all.map(&:outcome_known?)).to all(be(true))
    end

    it "records a turnout matching the votes it loaded" do
      load_divisions
      division = Division.find_by(number: 1)
      expect(division.division_info.turnout).to eq(division.votes.count)
    end

    it "calculates the aye majority" do
      load_divisions
      division = Division.find_by(number: 1)
      ayes = division.votes.where(vote: "aye").count
      noes = division.votes.where(vote: "no").count
      expect(division.division_info.aye_majority).to eq(ayes - noes)
    end

    it "rebuilds the caches when the same division is loaded again" do
      load_divisions
      expect { described_class.load!(date) }.not_to change(DivisionInfo, :count)
    end

    it "saves none of the day when one of its divisions fails" do
      second_division = xml.index('divnumber="2"')
      broken = xml[0...second_division] + xml[second_division..].sub(%r{uk\.org\.publicwhip/member/\d+}, "uk.org.publicwhip/member/0")
      stub_request(:get, url_for("representatives")).to_return(body: broken, headers: { "Content-Type" => "text/xml" })

      expect { load_divisions }.to raise_error("Couldn't find member by gid uk.org.publicwhip/member/0")
      expect(Division.count).to eq(0)
    end

    context "when the XML marks the day as a proof" do
      let(:xml) { super().sub("<debates>", '<debates proof="1">') }

      it "saves proof as true on every division" do
        load_divisions
        expect(Division.pluck(:proof)).to eq([true, true])
      end
    end

    context "when the XML marks the day as final" do
      let(:xml) { super().sub("<debates>", '<debates proof="0">') }

      it "saves proof as false on every division" do
        load_divisions
        expect(Division.pluck(:proof)).to eq([false, false])
      end
    end

    it "saves proof as null when the XML has no proof attribute" do
      load_divisions
      expect(Division.pluck(:proof)).to eq([nil, nil])
    end

    it "replaces proof when a day is reloaded after it goes final" do
      stub_request(:get, url_for("representatives")).to_return(body: xml.sub("<debates>", '<debates proof="1">'), headers: { "Content-Type" => "text/xml" })
      load_divisions
      stub_request(:get, url_for("representatives")).to_return(body: xml.sub("<debates>", '<debates proof="0">'), headers: { "Content-Type" => "text/xml" })
      described_class.load!(date)
      expect(Division.pluck(:proof)).to eq([false, false])
    end

    # One agent for the whole run lets Mechanize reuse its connections between requests.
    it "fetches every house's XML with one Mechanize agent" do
      allow(Mechanize).to receive(:new).and_call_original
      load_divisions
      expect(Mechanize).to have_received(:new).once
    end

    describe DataLoader::DailyDivisions do
      let(:empty_day) { date + 1 }
      let(:reps_index) { "#{Rails.configuration.xml_data_base_url}scrapedxml/representatives_debates/" }
      let(:published) { { stamp: "2009-11-26 09:05", xml: xml } }

      def listing(stamp)
        dates = [date, empty_day].map { |day| %(<a href="#{day}.xml">#{day}.xml</a>          #{stamp}  10K) }
        "<html><body><pre>#{dates.join}</pre></body></html>"
      end

      around do |example|
        original = Rails.cache
        Rails.cache = ActiveSupport::Cache::MemoryStore.new
        example.run
      ensure
        Rails.cache = original
      end

      before do
        stub_request(:get, reps_index).to_return { { body: listing(published[:stamp]), headers: { "Content-Type" => "text/html" } } }
        stub_request(:get, "#{Rails.configuration.xml_data_base_url}scrapedxml/senate_debates/")
          .to_return(body: "<html><body><pre></pre></body></html>", headers: { "Content-Type" => "text/html" })
        stub_request(:get, url_for("representatives")).to_return { { body: published[:xml], headers: { "Content-Type" => "text/xml" } } }
        stub_request(:get, DataLoader::Debates.xml_url("representatives", empty_day))
          .to_return(body: "<debates></debates>", headers: { "Content-Type" => "text/xml" })
      end

      def load_published
        described_class.load!(from: date, to: empty_day)
      end

      it "loads a published day the database does not have, and does not fetch it or an empty day again" do
        load_published
        ids = Division.order(:number).pluck(:id)
        vote_ids = Vote.order(:id).pluck(:id)
        expect(ids.size).to eq(2)
        Division.where(date: date).find_each { |division| division.update!(proof: false) }

        load_published
        expect(Division.order(:number).pluck(:id)).to eq(ids)
        expect(Vote.order(:id).pluck(:id)).to eq(vote_ids)
        expect(a_request(:get, url_for("representatives"))).to have_been_made.once
        expect(a_request(:get, DataLoader::Debates.xml_url("representatives", empty_day))).to have_been_made.once
      end

      it "does not give a division a new id when the published day is renumbered" do
        load_published
        before = Division.order(:number).pluck(:id, :number)
        published[:stamp] = "2099-01-01 00:00"
        published[:xml] = xml.sub('divnumber="1"', 'divnumber="9"')

        load_published
        expect(Division.order(:number).pluck(:id, :number)).to eq(before)

        load_published
        expect(a_request(:get, url_for("representatives"))).to have_been_made.twice
      end

      # The fixture's two divisions have the same title.
      it "does not swap two divisions with the same title when their numbers are swapped" do
        load_published
        before = Division.order(:number).pluck(:id, :number, :clock_time)
        published[:stamp] = "2099-01-01 00:00"
        published[:xml] = xml.sub("<debates>", '<debates proof="0">').gsub(/divnumber="([12])"/) { %(divnumber="#{3 - Regexp.last_match(1).to_i}") }

        load_published
        expect(Division.order(:number).pluck(:id, :number, :clock_time)).to eq(before)
      end

      it "saves corrected votes and rebuilds the totals when a proof day goes final" do
        published[:xml] = xml.sub("<debates>", '<debates proof="1">')
        load_published
        division = Division.find_by!(number: 1)
        majority = division.division_info.aye_majority
        voter = division.votes.find_by!(vote: "aye", teller: false).member
        corrected = xml.sub("<debates>", '<debates proof="0">')
        published[:xml] = corrected.sub(/id="#{voter.gid}"([^>]*) vote="aye"/, %(id="#{voter.gid}"\\1 vote="no"))
        expect(published[:xml]).not_to eq(corrected)

        load_published
        expect(Division.order(:number).pluck(:id, :proof)).to eq([[division.id, false], [Division.find_by!(number: 2).id, false]])
        expect(Vote.find_by!(division: division, member: voter).vote).to eq("no")
        expect(DivisionInfo.find_by!(division: division).aye_majority).to eq(majority - 2)
      end

      it "does not download a newer final file again once it has changed nothing" do
        published[:xml] = xml.sub("<debates>", '<debates proof="0">')
        load_published
        published[:stamp] = "2099-01-01 00:00"

        2.times { load_published }
        expect(a_request(:get, url_for("representatives"))).to have_been_made.twice
      end

      it "fetches a proof day again when its updated_at is already newer than the file" do
        load_published
        Division.where(date: date).find_each { |division| division.update!(proof: true) }

        load_published
        expect(a_request(:get, url_for("representatives"))).to have_been_made.twice
      end

      it "logs a dry run and writes nothing" do
        allow(Rails.logger).to receive(:info)
        described_class.load!(from: date, to: empty_day, dry_run: true)
        expect(Division.count).to eq(0)
        expect(Rails.cache.read("hansard_checked/representatives/#{empty_day}")).to be_nil
        expect(Rails.logger).to have_received(:info).with("representatives #{date}: would load")
      end
    end
  end

  describe ".xml_url" do
    it "names the house's debates file for the day under the data source" do
      expect(described_class.xml_url("senate", Date.new(2009, 11, 25)))
        .to eq("#{Rails.configuration.xml_data_base_url}scrapedxml/senate_debates/2009-11-25.xml")
    end
  end

  describe ".fetch_xml_document" do
    subject(:fetch) { described_class.fetch_xml_document("senate", date) }

    let(:date) { Date.new(2009, 11, 25) }
    let(:url) { described_class.xml_url("senate", date) }

    context "when the source has the day's XML" do
      before { stub_request(:get, url).to_return(body: "<debates><speech/></debates>") }

      it "returns the parsed document" do
        expect(fetch.search("speech").size).to eq(1)
      end
    end

    context "when the source has no XML for the day" do
      before { stub_request(:get, url).to_return(status: 404) }

      it "returns nil" do
        expect(fetch).to be_nil
      end
    end

    context "when the source fails for any other reason" do
      before { stub_request(:get, url).to_return(status: 500) }

      it "raises the error rather than reading it as a missing day" do
        expect { fetch }.to raise_error(Mechanize::ResponseCodeError)
      end
    end

    context "with an agent passed in" do
      let(:agent) { Mechanize.new }

      before do
        stub_request(:get, url).to_return(body: "<debates/>")
        allow(agent).to receive(:get).and_call_original
      end

      it "makes the request with that agent" do
        described_class.fetch_xml_document("senate", date, agent: agent)
        expect(agent).to have_received(:get).with(url)
      end
    end
  end
end
