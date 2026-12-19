# frozen_string_literal: true

module UserCheck
  # Caps UserCheck lookups. OAF's UserCheck plan is a monthly pool of credits shared by every site, so this site keeps
  # to its own slice of it. Set USERCHECK_MONTHLY_LIMIT to change the slice; the default is a placeholder, not a
  # measured figure.
  #
  # Lookups are counted over a rolling 31 days, never shorter than a billing cycle whatever day it starts. The count
  # lives in Rails.cache (memcached in production), so a restart loses it, and the plain read and write below can lose
  # a count under concurrency. Both only ever let a few extra lookups through.
  module Budget
    WINDOW_DAYS = 31
    DEFAULT_LIMIT = 10_000

    # The backfill (DisposableAccounts) may not use this much of the budget, which is kept for sign-ups and email
    # changes.
    LIVE_TRAFFIC_RESERVE = 300

    # One lookup a second across every web process. A lookup that loses the race has no verdict and is not remembered,
    # so the next attempt tries again.
    MIN_SECONDS_BETWEEN_LOOKUPS = 1

    class << self
      def limit
        Integer(ENV.fetch("USERCHECK_MONTHLY_LIMIT", nil), exception: false) || DEFAULT_LIMIT
      end

      def used
        keys.sum { |key| Rails.cache.read(key).to_i }
      end

      def remaining
        [limit - used, 0].max
      end

      # Returns true, and counts the lookup, if one may go ahead now, so asking has a side effect. Counted before the
      # request, since a failure may still use credits. A backfill paces itself, so skips the rate limit, but leaves the
      # live traffic reserve alone.
      def claim?(backfill: false)
        reserve = backfill ? LIVE_TRAFFIC_RESERVE : 0
        unless remaining > reserve
          warn_once unless remaining.positive?
          return false
        end
        return false unless backfill || not_throttled?

        key = key_for(Time.current.utc.to_date)
        Rails.cache.write(key, Rails.cache.read(key).to_i + 1, expires_in: (WINDOW_DAYS + 1).days)
        true
      end

      private

      def not_throttled?
        Rails.cache.write("usercheck:throttle", true, unless_exist: true,
                                                      expires_in: MIN_SECONDS_BETWEEN_LOOKUPS.seconds)
      end

      def key_for(date)
        "usercheck:lookups:#{date.iso8601}"
      end

      def keys
        today = Time.current.utc.to_date
        (0...WINDOW_DAYS).map { |ago| key_for(today - ago) }
      end

      # Once a day, so a site can tell the checks have stopped without the log filling up.
      def warn_once
        return unless Rails.cache.write("usercheck:budget_warned", true, unless_exist: true, expires_in: 1.day)

        Rails.logger.warn("UserCheck: #{limit} lookups used in the last #{WINDOW_DAYS} days, " \
                          "so no new domains are being checked until some fall out of that window")
      end
    end
  end
end
