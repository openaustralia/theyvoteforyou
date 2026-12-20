# frozen_string_literal: true

require "net/http"
require "json"

# Disposable email domain detection using the UserCheck.com domain API, adapted from Right to Know
# (openaustralia/righttoknow#1201). See ADR 0009.
#
# PRIVACY CONTRACT: the only thing that ever leaves this server is the domain of an email address, such as
# `mailinator.com`. Never the part before the `@`, a name, an account id, or a hash of any of them, and never in a log
# line. Keep it that way: any change to what is sent needs a new decision in docs/adr/.
module UserCheck
  API_BASE_URL = "https://api.usercheck.com"
  REQUEST_TIMEOUT = 5 # seconds, for both opening the connection and reading

  # A domain flagged as disposable almost never becomes legitimate, so that verdict can live for a long time. A clean
  # verdict is the risky one: disposable providers register fresh domains that look clean for their first days, so it
  # expires quickly. Failures are cached briefly so an outage does not turn every sign-up into a 5 second timeout.
  FLAGGED_CACHE_DURATION = 28.days
  CLEAN_CACHE_DURATION = 2.days
  FAILURE_CACHE_DURATION = 5.minutes

  # How long a backfill remembers a clean verdict, kept apart from the live ones (see `lookup`).
  BACKFILL_CLEAN_CACHE_DURATION = 28.days

  # Letters, digits and hyphens in dot separated labels. Anything else, including a full email address or an
  # internationalised domain, is not looked up and so is never sent.
  DOMAIN_FORMAT = /\A(?=.{1,253}\z)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?
                   (?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+\z/x

  class << self
    # The key is `usercheck.api_key` in the encrypted credentials, where this app keeps its other secrets (and which
    # both Puma and a rake task on the server can read), or USERCHECK_API_KEY in the environment, which wins. With
    # neither set nothing is sent and nothing is checked, so merging this changes nothing on its own.
    def api_key
      ENV.fetch("USERCHECK_API_KEY", nil).presence || Rails.application.credentials.dig(:usercheck, :api_key).presence
    end

    def enabled?
      api_key.present?
    end

    # Returns `{ disposable: true | false }` for the domain, or nil when it could not be checked. Nil always means "no
    # signal", so an outage degrades to the behaviour we had before this existed.
    #
    # `backfill: true` is for DisposableAccounts, which paces itself: no rate limit, the live traffic reserve is left
    # alone, and its clean verdicts are kept for 28 days, apart from the live ones, so a run that stops early resumes
    # where it left off. They are kept apart because a clean verdict is only safe for sign-ups for 2 days.
    def lookup(domain, backfill: false)
      return unless enabled?

      domain = domain.to_s.strip.downcase
      return unless DOMAIN_FORMAT.match?(domain)

      cached = cached_verdict(domain, backfill)
      return cached || nil unless cached.nil? # `false` is a cached failure

      return unless Budget.claim?(backfill: backfill)

      result = request(domain)
      remember(domain, result, backfill)
      result
    end

    private

    def live_key(domain)
      "usercheck:domain:#{domain}"
    end

    def backfill_key(domain)
      "usercheck:backfill:domain:#{domain}"
    end

    def cached_verdict(domain, backfill)
      cached = Rails.cache.read(live_key(domain))
      cached = Rails.cache.read(backfill_key(domain)) if cached.nil? && backfill
      cached
    end

    # Flagged verdicts and failures are shared with live sign-ups. A backfill's clean verdict is not.
    def remember(domain, result, backfill)
      if result.nil?
        Rails.cache.write(live_key(domain), false, expires_in: FAILURE_CACHE_DURATION)
      elsif result[:disposable]
        Rails.cache.write(live_key(domain), result, expires_in: FLAGGED_CACHE_DURATION)
      elsif backfill
        Rails.cache.write(backfill_key(domain), result, expires_in: BACKFILL_CLEAN_CACHE_DURATION)
      else
        Rails.cache.write(live_key(domain), result, expires_in: CLEAN_CACHE_DURATION)
      end
    end

    # Log lines say what went wrong but never which domain was being checked.
    def request(domain)
      uri = URI("#{API_BASE_URL}/domain/#{domain}")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = REQUEST_TIMEOUT
      http.read_timeout = REQUEST_TIMEOUT

      get = Net::HTTP::Get.new(uri)
      get["Authorization"] = "Bearer #{api_key}"
      response = http.request(get)

      unless response.code == "200"
        Rails.logger.warn("UserCheck: lookup failed with HTTP #{response.code}")
        return
      end

      { disposable: JSON.parse(response.body)["disposable"] == true }
    rescue StandardError => e
      # Timeouts, DNS and TLS failures and bad JSON all mean the same thing here: carry on without a verdict rather
      # than block a sign-up.
      Rails.logger.warn("UserCheck: lookup failed (#{e.class})")
      nil
    end
  end
end
