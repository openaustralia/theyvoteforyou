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

    # Goes direct to MP page (only one MP covered by this postcode)
    it do
      member_tony_abbott
      VCR.use_cassette("openaustralia_postcode_api") do
        get("/search?query=2088")
        expect(response).to redirect_to("/people/representatives/warringah/tony_abbott")
      end
    end

    # Two electorates cover this postcode
    it do
      VCR.use_cassette("openaustralia_postcode_api") { compare_static("/search?query=2042") }
    end

    # Bad postcode
    it do
      VCR.use_cassette("openaustralia_postcode_api") { compare_static("/search?query=0000") }
    end
  end
end
