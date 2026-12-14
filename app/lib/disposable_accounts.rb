# frozen_string_literal: true

# Finds existing accounts whose email domain UserCheck reports as a disposable email domain, so staff can review them.
# It only marks them: what happens to a marked account is a separate decision. See ADR 0009, and
# docs/disposable-email-domains.md for how to run it.
module DisposableAccounts
  # Dry unless DRYRUN=0, so a bare run never changes anything. Even a dry run looks each domain up, because that is the
  # only way to know what it would mark, so it spends lookup budget.
  #
  # Prints one line per account as `id<TAB>created_at<TAB>domain`, deliberately without the email address or name, so
  # the output is safe to paste into an issue. The domains printed are only ones UserCheck says are disposable.
  #
  # Works newest accounts first, since spam is recent, and keeps UserCheck::Budget::LIVE_TRAFFIC_RESERVE back for
  # sign-ups and email changes, stopping when the rest is spent. Verdicts from a run are remembered for 28 days, so
  # running it again picks up where it stopped. LIMIT caps the number of domains looked up.
  def self.tag_accounts(dryrun: ENV["DRYRUN"] != "0", limit: ENV["LIMIT"].presence&.to_i, pause: 1.1, out: $stderr)
    unless UserCheck.enabled?
      out.puts "USERCHECK_API_KEY is not set and there is no usercheck.api_key in the credentials, " \
               "so there is nothing to check against."
      return
    end

    domains = email_domains
    domains = domains.first(limit) if limit
    out.puts "Checking up to #{domains.size} distinct email domains, newest accounts first. " \
             "Lookup budget: #{UserCheck::Budget.remaining} of #{UserCheck::Budget.limit} left, " \
             "#{UserCheck::Budget::LIVE_TRAFFIC_RESERVE} of them kept for sign-ups and email changes."

    tagged = check_domains(domains, dryrun, pause, out)
    out.puts "#{dryrun ? 'DRY RUN: would tag' : 'Tagged'} #{tagged} accounts"
  end

  def self.check_domains(domains, dryrun, pause, out)
    tagged = 0
    failures = 0
    domains.each_with_index do |domain, index|
      sleep(pause) unless index.zero?

      result = UserCheck.lookup(domain, backfill: true)
      failures = result.nil? ? failures + 1 : 0
      if (reason = stop_reason(result, failures))
        out.puts "Stopped at domain #{index + 1} of #{domains.size}: #{reason}"
        break
      end

      tagged += tag_domain(domain, dryrun, out) if result&.fetch(:disposable)
    end
    tagged
  end
  private_class_method :check_domains

  # A lookup that fails is not retried, so a run gives up after this many in a row rather than burn through the budget
  # against a dead or misconfigured API.
  MAX_CONSECUTIVE_FAILURES = 5

  def self.stop_reason(result, failures)
    return if result

    if UserCheck::Budget.remaining <= UserCheck::Budget::LIVE_TRAFFIC_RESERVE
      return "the lookup budget for backfills is spent. Run it again once lookups fall out of " \
             "the last #{UserCheck::Budget::WINDOW_DAYS} days. Domains already checked are remembered."
    end

    "#{failures} lookups in a row failed. Check the API key." if failures >= MAX_CONSECUTIVE_FAILURES
  end
  private_class_method :stop_reason

  # Lists and (unless dry) marks the unmarked accounts at one disposable domain.
  def self.tag_domain(domain, dryrun, out)
    users = User.where(disposable_email_detected_at: nil).where("lower(substring_index(email, '@', -1)) = ?", domain)
    users.order(:id).pluck(:id, :created_at).each do |id, created_at|
      out.puts "#{id}\t#{created_at.iso8601}\t#{domain}"
    end
    count = users.count
    # rubocop:disable Rails/SkipsModelValidations
    users.update_all(disposable_email_detected_at: Time.current) unless dryrun
    # rubocop:enable Rails/SkipsModelValidations
    count
  end
  private_class_method :tag_domain

  # Domains are lowercased because the lookup is, and because grouping on the raw column would split one domain across
  # its capitalisations. Newest accounts first, since spam is recent. Anything UserCheck.lookup would refuse as
  # malformed is left out here, so it is not mistaken for a failed lookup.
  def self.email_domains
    domain = Arel.sql("lower(substring_index(email, '@', -1))")
    User.where.not(email: [nil, ""])
        .group(domain)
        .order(Arel.sql("max(created_at) DESC"))
        .pluck(domain)
        .grep(UserCheck::DOMAIN_FORMAT)
  end
  private_class_method :email_domains
end
