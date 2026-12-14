# Disposable email checks send only the domain, and only reject new sign-ups

We ask UserCheck whether the domain of an email address is a disposable email domain, so spam accounts made with
temporary addresses are caught. Only the domain, such as `example.com`, ever leaves this server: never the part before
the `@`, a name, an account id, or a hash of any of them, and no log line carries an address or domain. Text that is
not an address is never sent. Results are cached per domain in `Rails.cache` (memcached in production), so the cache
holds the domains we have looked up, and a domain we have already seen sends nothing more. A flagged verdict is kept for
28 days, but a clean one for only 2, because disposable providers register fresh domains that look clean at first. That
is shorter than the 28 days in the issue.

The check runs as a `User` validation on sign-up and when someone changes their email, and rejects only when the domain
is disposable. Relay and invalid-MX results are ignored, because relay addresses are a legitimate privacy tool for
people. Sign-in is not checked, and existing disposable accounts are marked for staff review, never blocked. A lookup
that fails, is throttled or is over budget lets the sign-up through, so an outage leaves sign-up as it was. With no key
set (`usercheck.api_key` in the encrypted credentials, or `USERCHECK_API_KEY`) nothing is sent and nothing is rejected,
so merging this changes nothing on its own.

This follows Right to Know's version (openaustralia/righttoknow#1201), copied and adapted rather than shared, because a
shared gem would need upkeep we don't have capacity for. It keeps that version's rolling 31-day lookup count, with the
monthly limit set through `USERCHECK_MONTHLY_LIMIT` and raised well above Right to Know's free-plan default, because the
plan is now a pool shared by every OAF site.

Assumption, not legal advice: a domain alone is not personal information. A domain can identify a person when it is
their own, so the "domain only" rule above is the safeguard, and any change to what is sent needs a new decision here.
