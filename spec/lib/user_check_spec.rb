# frozen_string_literal: true

require "spec_helper"

describe UserCheck do
  let(:api_url) { "https://api.usercheck.com/domain/mailinator.com" }

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    ENV["USERCHECK_API_KEY"] = "test-key"
  end

  after { ENV.delete("USERCHECK_API_KEY") }

  describe ".lookup" do
    it "reports a disposable domain, sending only the domain" do
      stub = stub_request(:get, api_url)
             .with(headers: { "Authorization" => "Bearer test-key" })
             .to_return(status: 200, body: { disposable: true, relay_domain: false, mx: true }.to_json)

      expect(described_class.lookup("mailinator.com")).to eq(disposable: true)
      expect(stub).to have_been_requested.once
    end

    it "reads the key from encrypted credentials when USERCHECK_API_KEY is not set, as other secrets here are kept" do
      ENV.delete("USERCHECK_API_KEY")
      allow(Rails.application.credentials).to receive(:dig).with(:usercheck, :api_key).and_return("credentials-key")
      stub = stub_request(:get, api_url)
             .with(headers: { "Authorization" => "Bearer credentials-key" })
             .to_return(status: 200, body: { disposable: true }.to_json)

      expect(described_class.lookup("mailinator.com")).to eq(disposable: true)
      expect(stub).to have_been_requested.once
    end

    it "sends nothing and has no verdict without an API key" do
      ENV.delete("USERCHECK_API_KEY")

      expect(described_class.lookup("mailinator.com")).to be_nil
      expect(a_request(:any, /usercheck/)).not_to have_been_made
    end

    describe "remembering verdicts" do
      after { Timecop.return }

      def stub_verdict(disposable:)
        stub_request(:get, api_url).to_return(status: 200, body: { disposable: disposable }.to_json)
      end

      it "asks once for a domain flagged as disposable, and asks again only after 28 days" do
        stub = stub_verdict(disposable: true)
        described_class.lookup("mailinator.com")

        Timecop.travel(27.days.from_now) { expect(described_class.lookup("mailinator.com")).to eq(disposable: true) }
        expect(stub).to have_been_requested.once

        Timecop.travel(29.days.from_now) { described_class.lookup("mailinator.com") }
        expect(stub).to have_been_requested.twice
      end

      it "asks again for a clean domain after 2 days, since new disposable domains look clean at first" do
        stub = stub_verdict(disposable: false)
        described_class.lookup("mailinator.com")

        Timecop.travel(1.day.from_now) { described_class.lookup("mailinator.com") }
        expect(stub).to have_been_requested.once

        Timecop.travel(3.days.from_now) { described_class.lookup("mailinator.com") }
        expect(stub).to have_been_requested.twice
      end

      it "does not retry a failed lookup for 5 minutes, so an outage is not a timeout on every sign-up" do
        stub = stub_request(:get, api_url).to_return(status: 500)
        described_class.lookup("mailinator.com")

        Timecop.travel(1.minute.from_now) { expect(described_class.lookup("mailinator.com")).to be_nil }
        expect(stub).to have_been_requested.once

        Timecop.travel(6.minutes.from_now) { described_class.lookup("mailinator.com") }
        expect(stub).to have_been_requested.twice
      end
    end

    describe "the rate of lookups" do
      before do
        stub_request(:get, %r{\Ahttps://api\.usercheck\.com/domain/}).to_return(
          status: 200, body: { disposable: false }.to_json
        )
      end

      after { Timecop.return }

      it "asks for one new domain a second, and a domain that loses the race is not remembered" do
        described_class.lookup("one.example")

        expect(described_class.lookup("two.example")).to be_nil
        expect(a_request(:get, "https://api.usercheck.com/domain/two.example")).not_to have_been_made

        Timecop.travel(2.seconds.from_now) do
          expect(described_class.lookup("two.example")).to eq(disposable: false)
        end
      end
    end

    describe "the monthly lookup budget" do
      before do
        ENV["USERCHECK_MONTHLY_LIMIT"] = "2"
        stub_request(:get, %r{\Ahttps://api\.usercheck\.com/domain/}).to_return(
          status: 200, body: { disposable: false }.to_json
        )
      end

      after do
        ENV.delete("USERCHECK_MONTHLY_LIMIT")
        Timecop.return
      end

      # Lookups a second apart, so these examples are about the budget and not the rate of lookups.
      def spaced_lookup(domain)
        Timecop.travel(2.seconds.from_now)
        described_class.lookup(domain)
      end

      it "stops asking once the limit is used, and gives no verdict" do
        spaced_lookup("one.example")
        spaced_lookup("two.example")

        expect(spaced_lookup("three.example")).to be_nil
        expect(a_request(:get, "https://api.usercheck.com/domain/three.example")).not_to have_been_made
      end

      it "does not count answers that come from the cache" do
        5.times { spaced_lookup("one.example") }
        spaced_lookup("two.example")

        expect(spaced_lookup("three.example")).to be_nil
        expect(a_request(:get, "https://api.usercheck.com/domain/one.example")).to have_been_made.once
      end

      it "starts asking again once the lookups have fallen out of the last 31 days" do
        spaced_lookup("one.example")
        spaced_lookup("two.example")

        Timecop.travel(32.days.from_now) do
          expect(spaced_lookup("three.example")).to eq(disposable: false)
        end
      end

      it "logs once that checks have stopped, without naming a domain" do
        logged = []
        allow(Rails.logger).to receive(:warn) { |message| logged << message }
        spaced_lookup("one.example")
        spaced_lookup("two.example")

        3.times { |i| spaced_lookup("over#{i}.example") }

        expect(logged.size).to eq(1)
        expect(logged.first).to include("2 lookups used")
        expect(logged.first).not_to include("example")
      end
    end

    describe "for a backfill, which paces itself" do
      before do
        stub_request(:get, %r{\Ahttps://api\.usercheck\.com/domain/}).to_return(
          status: 200, body: { disposable: false }.to_json
        )
      end

      after do
        ENV.delete("USERCHECK_MONTHLY_LIMIT")
        Timecop.return
      end

      it "is not held to one lookup a second" do
        described_class.lookup("one.example", backfill: true)

        expect(described_class.lookup("two.example", backfill: true)).to eq(disposable: false)
      end

      it "leaves 300 lookups of the budget for live sign-ups" do
        ENV["USERCHECK_MONTHLY_LIMIT"] = "301"
        described_class.lookup("one.example", backfill: true)

        expect(described_class.lookup("two.example", backfill: true)).to be_nil

        Timecop.travel(2.seconds.from_now) do
          expect(described_class.lookup("two.example")).to eq(disposable: false)
        end
      end

      it "does not let its remembered clean verdict stand in for a live sign-up check, which asks again after 2 days" do
        described_class.lookup("one.example", backfill: true)

        Timecop.travel(3.days.from_now) { described_class.lookup("one.example") }

        expect(a_request(:get, "https://api.usercheck.com/domain/one.example")).to have_been_made.twice
      end

      it "shares a flagged verdict with live sign-ups, which then do not ask" do
        stub_request(:get, "https://api.usercheck.com/domain/bad.example")
          .to_return(status: 200, body: { disposable: true }.to_json)
        described_class.lookup("bad.example", backfill: true)

        Timecop.travel(2.seconds.from_now) { expect(described_class.lookup("bad.example")).to eq(disposable: true) }

        expect(a_request(:get, "https://api.usercheck.com/domain/bad.example")).to have_been_made.once
      end

      it "remembers a clean verdict for 28 days, so a run that stops early resumes where it left off" do
        described_class.lookup("one.example", backfill: true)

        Timecop.travel(27.days.from_now) { described_class.lookup("one.example", backfill: true) }

        expect(a_request(:get, "https://api.usercheck.com/domain/one.example")).to have_been_made.once
      end
    end

    describe "when the lookup fails" do
      let(:logged) { [] }

      before { allow(Rails.logger).to receive(:warn) { |message| logged << message } }

      {
        "an HTTP 500" => -> { { status: 500, body: "" } },
        "an HTTP 429 (throttled)" => -> { { status: 429, body: "" } },
        "a response that is not JSON" => -> { { status: 200, body: "<html>" } },
        "a timeout" => -> { { exception: Net::ReadTimeout } }
      }.each do |description, response|
        it "gives no verdict for #{description}, and logs without naming the domain" do
          stub_request(:get, api_url).to_return(response.call)

          expect(described_class.lookup("mailinator.com")).to be_nil
          expect(logged).not_to be_empty
          expect(logged.join).not_to include("mailinator")
        end
      end
    end

    ["jane@mailinator.com", "mailinator.com/extra", "mailinator.com?x=1", "localhost", "", nil,
     "bücher.example"].each do |bad|
      it "sends nothing for the malformed domain #{bad.inspect}, so a full address can never leave the server" do
        expect(described_class.lookup(bad)).to be_nil
        expect(a_request(:any, /usercheck/)).not_to have_been_made
      end
    end
  end
end
