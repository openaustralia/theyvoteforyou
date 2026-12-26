# frozen_string_literal: true

require "spec_helper"

# UserCheck against a real memcached through dalli, the production cache store (config/environments/production.rb).
# user_check_spec.rb uses an in-memory store, so it can't catch a dalli upgrade changing how verdicts, counters or
# long keys built from a person's email domain are stored. Uses the Docker stack's memcached (`make services-up`), or
# MEMCACHE_SERVERS if set, as in the app container.
#
# memcached keeps its own clock, so expiry is left to user_check_spec.rb, where Timecop can move time.
describe UserCheck do
  let(:server) { ENV["MEMCACHE_SERVERS"].presence || "127.0.0.1:#{ENV.fetch('MEMCACHED_PORT', 11_211)}" }

  # A namespace per example rather than clearing the cache, which on memcached flushes every key on the server.
  let(:cache) do
    ActiveSupport::Cache.lookup_store(:mem_cache_store, server, namespace: "tvfy-spec-#{SecureRandom.hex(4)}")
  end

  before do
    # MemCacheStore turns connection errors into cache misses, so without this a missing server would look like a pass.
    raise "memcached at #{server} is not answering; start it with `make services-up`" unless cache.write("probe", true)

    allow(Rails).to receive(:cache).and_return(cache)
    ENV["USERCHECK_API_KEY"] = "test-key"
  end

  after { ENV.delete("USERCHECK_API_KEY") }

  def stub_verdict(domain, disposable:)
    stub_request(:get, "https://api.usercheck.com/domain/#{domain}")
      .to_return(status: 200, body: { disposable: disposable }.to_json)
  end

  it "remembers a disposable verdict" do
    stub = stub_verdict("mailinator.com", disposable: true)

    described_class.lookup("mailinator.com")

    expect(described_class.lookup("mailinator.com")).to eq(disposable: true)
    expect(stub).to have_been_requested.once
  end

  # A backfill skips the one-a-second limit, which would otherwise stop a second request even if `false` were lost.
  it "remembers a failed lookup, which is cached as false" do
    stub = stub_request(:get, "https://api.usercheck.com/domain/mailinator.com").to_return(status: 500)

    described_class.lookup("mailinator.com", backfill: true)

    expect(described_class.lookup("mailinator.com", backfill: true)).to be_nil
    expect(stub).to have_been_requested.once
  end

  it "counts each lookup against the monthly budget" do
    stub_verdict("one.example", disposable: false)

    expect { described_class.lookup("one.example") }.to change(UserCheck::Budget, :used).from(0).to(1)
  end

  it "holds back a second new domain while the first lookup's limit lasts" do
    # memcached's clock ticks once a second, so a one-second key can expire before the second lookup.
    stub_const("UserCheck::Budget::MIN_SECONDS_BETWEEN_LOOKUPS", 60)
    stub_verdict("one.example", disposable: false)
    stub_verdict("two.example", disposable: false)

    described_class.lookup("one.example")

    expect(described_class.lookup("two.example")).to be_nil
    expect(a_request(:get, "https://api.usercheck.com/domain/two.example")).not_to have_been_made
  end

  # memcached keys are limited to 250 bytes, so dalli shortens longer ones. Two long domains that differ only at the
  # end must still get their own verdicts. A backfill skips the one-a-second limit, so both are looked up.
  it "keeps verdicts apart for long domains that differ only at the end" do
    base = Array.new(3) { "a" * 63 }.push("b" * 57).join(".")
    first = stub_verdict("#{base}.au", disposable: true)
    second = stub_verdict("#{base}.nz", disposable: true)

    described_class.lookup("#{base}.au", backfill: true)
    described_class.lookup("#{base}.nz", backfill: true)

    expect(described_class.lookup("#{base}.au", backfill: true)).to eq(disposable: true)
    expect(described_class.lookup("#{base}.nz", backfill: true)).to eq(disposable: true)
    expect(first).to have_been_requested.once
    expect(second).to have_been_requested.once
  end
end
