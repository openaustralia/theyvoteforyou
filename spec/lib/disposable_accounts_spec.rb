# frozen_string_literal: true

require "spec_helper"

describe DisposableAccounts do
  let!(:jane) { create(:user, email: "jane@mailinator.com", name: "Jane Citizen") } # signed up before the check
  let!(:sam) { create(:user, email: "Sam@Mailinator.com", name: "Sam Citizen") }
  let!(:clean) { create(:user, email: "pat@example.org", name: "Pat Citizen") }
  let(:out) { StringIO.new }

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    ENV["USERCHECK_API_KEY"] = "test-key"
    stub_request(:get, "https://api.usercheck.com/domain/mailinator.com")
      .to_return(status: 200, body: { disposable: true }.to_json)
    stub_request(:get, "https://api.usercheck.com/domain/example.org")
      .to_return(status: 200, body: { disposable: false }.to_json)
  end

  after { ENV.delete("USERCHECK_API_KEY") }

  describe ".tag_accounts" do
    it "lists the accounts at disposable domains in a dry run, and changes nothing" do
      described_class.tag_accounts(pause: 0, out: out)

      expect(out.string).to include("DRY RUN: would tag 2 accounts")
      expect(out.string).to include("#{jane.id}\t#{jane.created_at.iso8601}\tmailinator.com")
      expect(out.string).to include("#{sam.id}\t#{sam.created_at.iso8601}\tmailinator.com")
      expect(out.string).not_to match(/^#{clean.id}\t/)
      expect([jane, sam, clean].map { |user| user.reload.disposable_email_detected_at }).to all(be_nil)
    end

    it "marks the accounts at disposable domains in a live run, whatever the capitalisation, and no others" do
      described_class.tag_accounts(dryrun: false, pause: 0, out: out)

      expect(out.string).to include("Tagged 2 accounts")
      expect(jane.reload.disposable_email_detected_at).to be_present
      expect(sam.reload.disposable_email_detected_at).to be_present
      expect(clean.reload.disposable_email_detected_at).to be_nil
    end

    it "does not touch an account that is already marked when run again" do
      marked_at = 3.days.ago.change(usec: 0)
      jane.update!(disposable_email_detected_at: marked_at)

      described_class.tag_accounts(dryrun: false, pause: 0, out: out)

      expect(jane.reload.disposable_email_detected_at).to eq(marked_at)
      expect(out.string).to include("Tagged 1 accounts")
    end

    it "does nothing, and says why, without an API key" do
      ENV.delete("USERCHECK_API_KEY")

      described_class.tag_accounts(dryrun: false, pause: 0, out: out)

      expect(out.string).to include("USERCHECK_API_KEY is not set")
      expect(a_request(:any, /usercheck/)).not_to have_been_made
    end

    it "gives up after 5 failed lookups in a row, rather than spend credits on a dead or misconfigured API" do
      stub_request(:get, %r{/domain/fail\d\.example}).to_return(status: 500)
      ENV.delete("USERCHECK_API_KEY") # these accounts predate the check, so creating them must not run it
      7.times { |i| create(:user, email: "x#{i}@fail#{i}.example", created_at: (i + 1).hours.from_now) }
      ENV["USERCHECK_API_KEY"] = "test-key"

      described_class.tag_accounts(dryrun: false, pause: 0, out: out)

      expect(a_request(:get, %r{/domain/fail\d\.example})).to have_been_made.times(5)
      expect(out.string).to include("5 lookups in a row failed. Check the API key.")
    end

    it "works newest accounts first, and stops before the budget kept for live sign-ups" do
      ENV["USERCHECK_MONTHLY_LIMIT"] = "301"
      clean.update!(created_at: 3.days.ago)

      described_class.tag_accounts(dryrun: false, pause: 0, out: out)

      expect(out.string).to include("Stopped at domain 2 of 2: the lookup budget for backfills is spent")
      expect(jane.reload.disposable_email_detected_at).to be_present
      expect(a_request(:get, "https://api.usercheck.com/domain/example.org")).not_to have_been_made
    ensure
      ENV.delete("USERCHECK_MONTHLY_LIMIT")
    end

    it "prints neither an email address nor a name, so the output is safe to paste into an issue" do
      described_class.tag_accounts(pause: 0, out: out)

      expect(out.string).not_to match(/@|Citizen|jane|sam|pat/i)
    end
  end
end
