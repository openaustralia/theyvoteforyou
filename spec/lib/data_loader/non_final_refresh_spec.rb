# frozen_string_literal: true

require "spec_helper"

# See https://github.com/openaustralia/theyvoteforyou/issues/1793
describe DataLoader::NonFinalRefresh do
  let(:date) { Date.new(2009, 11, 25) }
  let(:xml) { File.read(File.expand_path("../../fixtures/2009-11-25.xml", __dir__)) }
  let(:url) { DataLoader::Debates.xml_url("representatives", date) }
  let(:output) { StringIO.new }

  def refresh(**)
    described_class.new(pause: 0, out: output, **).run
  end

  def serve(proof: nil, body: xml)
    body = body.sub("<debates>", %(<debates proof="#{proof}">)) if proof
    stub_request(:get, url).to_return(body: body, headers: { "Content-Type" => "text/xml" })
  end

  before do
    # Debates.load! fetches both houses, and only the House of Representatives has XML here.
    stub_request(:get, DataLoader::Debates.xml_url("senate", date)).to_return(status: 404)

    # Every member the XML votes reference has to exist or the loader raises.
    xml.scan(%r{uk\.org\.publicwhip/member/(\d+)}).flatten.uniq.each do |id|
      Member.create!(gid: "uk.org.publicwhip/member/#{id}",
                     source_gid: "", title: "", first_name: "Member", last_name: id,
                     constituency: "", party: "Party A", house: "representatives",
                     entered_house: Date.new(2000, 1, 1), left_house: Date.new(2020, 1, 1),
                     person: create(:person))
    end
  end

  context "when the day was loaded as a proof and the XML is now final" do
    before do
      serve(proof: "1")
      DataLoader::Debates.load!(date)
      serve(proof: "0")
    end

    it "reports the day without changing anything by default" do
      results = refresh
      expect([results.map(&:outcome), Division.pluck(:proof)]).to eq([[:would_reload], [true, true]])
    end

    it "reloads the day as final when applying" do
      results = refresh(apply: true)
      expect([results.map(&:outcome), Division.pluck(:proof)]).to eq([[:reloaded_final], [false, false]])
    end

    it "reports the members whose votes differ from the XML" do
      vote = Vote.find_by(division: Division.find_by(number: 1))
      vote.update!(vote: vote.vote == "aye" ? "no" : "aye")
      expect(refresh.first.changed).to eq(1 => 1)
    end
  end

  context "when the day was loaded without a proof flag" do
    it "treats it as unknown and reloads it" do
      serve
      DataLoader::Debates.load!(date)
      serve(proof: "0")
      refresh(apply: true)
      expect(Division.pluck(:proof)).to eq([false, false])
    end
  end

  context "when the XML is still a proof" do
    it "reloads the day and reports it as still not final" do
      serve(proof: "1")
      DataLoader::Debates.load!(date)
      expect(refresh(apply: true).map(&:outcome)).to eq([:reloaded_not_final])
    end
  end

  context "when the day is already final" do
    it "does not fetch it again" do
      serve(proof: "0")
      DataLoader::Debates.load!(date)
      WebMock::RequestRegistry.instance.reset!
      refresh(apply: true)
      expect(a_request(:get, url)).not_to have_been_made
    end
  end

  context "when the source has no XML for the day" do
    it "leaves the day alone and reports it" do
      serve(proof: "1")
      DataLoader::Debates.load!(date)
      stub_request(:get, url).to_return(status: 404)
      expect([refresh(apply: true).map(&:outcome), Division.pluck(:proof)]).to eq([[:xml_missing], [true, true]])
    end
  end

  context "when a division we hold is not in the XML" do
    before do
      serve(proof: "1")
      DataLoader::Debates.load!(date)
      create(:division, date: date, house: "representatives", number: 9, proof: true)
      serve(proof: "0")
    end

    it "leaves the day for a person to review" do
      results = refresh(apply: true)
      expect([results.map(&:outcome), results.first.detail]).to eq([[:needs_review], "stored division 9 is not in the XML"])
    end

    it "does not reload any division on that day" do
      refresh(apply: true)
      expect(Division.where(date: date).pluck(:proof)).to all(be(true))
    end
  end

  context "when a division we hold is named differently in the XML" do
    it "leaves the day for a person to review" do
      serve(proof: "1")
      DataLoader::Debates.load!(date)
      Division.find_by(number: 1).update!(name: "A different division entirely")
      serve(proof: "0")
      expect(refresh(apply: true).map(&:outcome)).to eq([:needs_review])
    end
  end

  context "when the XML votes for a member we don't have" do
    it "leaves the day for a person to review, before loading any of it" do
      serve(proof: "1")
      DataLoader::Debates.load!(date)
      member = Member.first
      Vote.where(member: member).delete_all
      member.delete
      serve(proof: "0")
      results = refresh(apply: true)
      expect([results.map(&:outcome), Division.pluck(:proof)]).to eq([[:needs_review], [true, true]])
    end
  end

  describe "email" do
    let(:division) { Division.find_by(number: 1) }

    before do
      serve(proof: "1")
      DataLoader::Debates.load!(date)
      serve(proof: "0")
    end

    # A policy that someone is watching, with this division in it: the situation in which saving
    # the division's policy link would email the watcher.
    it "is not sent to people watching a policy that contains a reloaded division" do
      policy = create(:policy)
      create(:policy_division, policy: policy, division: division)
      Watch.create!(user: create(:confirmed_user), watchable: policy)
      ActionMailer::Base.deliveries.clear
      refresh(apply: true)
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "stops anything that tries to queue a policy alert while a refresh runs" do
      policy = create(:policy)
      expect { described_class.blocking_email { create(:policy_division, policy: policy, division: division) } }
        .to raise_error(described_class::EmailBlocked)
    end

    it "stops anything that tries to queue a mail while a refresh runs" do
      expect { described_class.blocking_email { AlertMailer.policy_updated(create(:policy), nil, create(:user)).deliver_later } }
        .to raise_error(described_class::EmailBlocked)
    end

    it "puts email back as it was afterwards" do
      adapter = AlertWatchesJob.queue_adapter
      described_class.blocking_email { nil }
      expect([AlertWatchesJob.queue_adapter, ActionMailer::Base.perform_deliveries]).to eq([adapter, true])
    end
  end

  describe "narrowing the days" do
    before do
      serve(proof: "1")
      DataLoader::Debates.load!(date)
    end

    it "skips days outside FROM and TO" do
      expect(refresh(from: Date.new(2010, 1, 1)).size).to eq(0)
    end

    it "skips other houses" do
      expect(refresh(house: "senate").size).to eq(0)
    end
  end
end
