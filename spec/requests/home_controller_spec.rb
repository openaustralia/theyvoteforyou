# frozen_string_literal: true

require "spec_helper"
require "open3"
# Compare results of rendering pages via rails and via the old php app

describe HomeController, type: :request do
  include HTMLCompareHelper

  include_context "with fixtures"

  it "#index" do
    member_tony_abbott
    member_john_alexander
    member_christopher_back
    member_christine_milne
    compare_static("/")
  end

  it "#faq" do
    member_tony_abbott
    member_kevin_rudd
    member_christine_milne
    member_john_howard
    member_maxine_mckew
    member_john_alexander
    member_christopher_back
    member_judith_adams
    member_paul_zammit
    member_disagreeable_curmudgeon
    member_surly_nihilist
    member_roger_price
    division_representatives_2013_03_14_1
    division_senate_2013_03_14_1
    division_representatives_2006_12_06_3
    division_senate_2009_11_25_8
    division_senate_2009_11_30_8
    division_senate_2009_12_30_8
    policy1
    policy2
    policy3
    compare_static("/help/faq")
  end

  describe "#about" do
    it "says which version of the site is running, linked to the commit on GitHub" do
      get("/about")

      sha = AppVersion.short_sha
      expect(response.body).to include("You are using version")
      expect(response.body).to include("https://github.com/openaustralia/theyvoteforyou/commit/#{sha}")
    end
  end

  describe "#search" do
    it { compare_static("/search") }

    it "loads the OpenAustralia API key from the environment when Rails starts" do
      env = { "RAILS_ENV" => "development", "OPENAUSTRALIA_API_KEY" => "example-key" }
      script = 'abort "API key was not loaded" unless Rails.configuration.x.openaustralia_api_key == "example-key"'
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, Rails.root.join("bin/rails").to_s, "runner", script)

      expect(status.success?).to be(true), "#{stdout}\n#{stderr}"
    end

    [nil, "", "  "].each do |missing_key|
      it "reports a missing OpenAustralia API key when it is #{missing_key.inspect}" do
        original_key = Rails.configuration.x.openaustralia_api_key
        Rails.configuration.x.openaustralia_api_key = missing_key

        expect { get("/search?query=2088") }.to raise_error(
          RuntimeError, /OpenAustralia API key is missing/
        )
      ensure
        Rails.configuration.x.openaustralia_api_key = original_key
      end
    end

    it "lists the MP and the state's current senators for a postcode" do
      member_tony_abbott
      create(:member, first_name: "Example", last_name: "Senator", house: "senate", constituency: "NSW")
      create(:member, first_name: "Former", last_name: "Senator", house: "senate", constituency: "NSW", left_house: "2011-06-30")
      create(:member, first_name: "Interstate", last_name: "Senator", house: "senate", constituency: "Queensland")

      VCR.use_cassette("openaustralia_postcode_api") { get("/search?query=2088") }

      page = Capybara.string(response.body)
      expect(page.find_by_id("representatives").all(".member-name").map(&:text)).to eq ["Tony Abbott"]
      expect(page.find_by_id("senators-nsw").all(".member-name").map(&:text)).to eq ["Example Senator"]
      expect(page).to have_css("h2", text: "Senators for New South Wales")
    end

    # Two electorates cover this postcode
    it do
      VCR.use_cassette("openaustralia_postcode_api") { compare_static("/search?query=2042") }
    end

    # Bad postcode
    it do
      VCR.use_cassette("openaustralia_postcode_api") { compare_static("/search?query=0000") }
    end

    context "with words rather than a postcode" do
      # The ids Elasticsearch finds in each index. CI doesn't run it.
      def stub_search(members: [])
        { "members" => members, "divisions" => [], "policies" => [] }.each do |index, records|
          hits = records.map { |record| { _index: "tvfy_#{index}_test", _id: record.id.to_s, _score: 1.0 } }
          stub_request(:post, "#{ELASTICSEARCH_ROOT}tvfy_#{index}_test/_search").with(query: hash_including({})).to_return(
            headers: { "Content-Type" => "application/json", "X-Elastic-Product" => "Elasticsearch" },
            body: { hits: { total: { value: hits.size, relation: "eq" }, hits: hits } }.to_json
          )
        end
      end

      def names_in(section)
        Capybara.string(response.body).find(section).all(".member-name").map(&:text)
      end

      it "shows someone once, however many times they were elected or changed party" do
        person = create(:person)
        name = { first_name: "Example", last_name: "Person" }
        earlier = create(:member, **name, person: person, party: "Example Party", left_house: "2010-01-01")
        current = create(:member, **name, person: person, party: "Another Party", entered_house: "2010-01-01")
        stub_search(members: [current, earlier])

        get "/search", params: { query: "Example Person" }

        expect(names_in("#people")).to eq ["Example Person"]
        expect(response.body).to include("1 person")
      end

      it "lists a state's current senators first, by any name for the state" do
        senator = create(:member, first_name: "Example", last_name: "Senator", house: "senate", constituency: "NSW")
        former = create(:member, first_name: "Former", last_name: "Senator", house: "senate", constituency: "NSW", left_house: "2011-06-30")
        stub_search(members: [senator, former])

        ["NSW", "new south wales", "Senators for New South Wales"].each do |query|
          get "/search", params: { query: query }

          expect(names_in("#senators-nsw")).to eq ["Example Senator"]
          expect(names_in("#people")).to eq ["Former Senator"]
        end
      end

      it "still lists other people when a state's current senators would fill the results" do
        senators = create_list(:member, 10, first_name: "Example", last_name: "Senator", house: "senate", constituency: "NSW")
        former = create(:member, first_name: "Former", last_name: "Senator", house: "senate", constituency: "NSW", left_house: "2011-06-30")
        stub_search(members: [*senators, former])

        get "/search", params: { query: "NSW" }

        expect(names_in("#people")).to eq ["Former Senator"]
      end
    end
  end
end
