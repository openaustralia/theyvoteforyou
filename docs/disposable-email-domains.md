# Disposable email domains

New sign-ups, and people changing their email address, are checked against [UserCheck](https://www.usercheck.com/) to
see whether the domain of the address is a disposable email domain, so spam accounts made with temporary addresses are
caught. Right to Know did this first ([righttoknow#1201](https://github.com/openaustralia/righttoknow/pull/1201)); this
is the same feature here. Decision and privacy contract: [ADR 0009](adr/0009-disposable-email-checks-send-only-the-domain.md).
Tracked in [#1953](https://github.com/openaustralia/theyvoteforyou/issues/1953).

## Switching it on and off

It is off unless a key is set. With no key nothing is sent and nobody is rejected, so merging the code changes
nothing on its own. To turn it off again, remove the key. Accounts already marked stay marked.

The key goes in the encrypted Rails credentials, where this app keeps its other secrets (SMTP, urlbox), because the web
server and a rake task run on the server both read them:

```yaml
usercheck:
  api_key: ...
```

Add it with `bin/rails credentials:edit --environment staging` (or `production`), then deploy, as the credentials key is
linked on the server. `USERCHECK_API_KEY` in the environment is also read, and wins if both are set. The specs use it.

| Setting                   | Default | What it does                                                                         |
|---------------------------|---------|--------------------------------------------------------------------------------------|
| `usercheck.api_key` (credentials) or `USERCHECK_API_KEY` | unset | The key. Blank means off. |
| `USERCHECK_MONTHLY_LIMIT` | 10,000  | Lookups this site may make in any rolling 31 days (environment only). Our UserCheck plan is a pool shared by every OAF site. |

The default of 10,000 is a placeholder, about 5% of the pool, and has not been measured against this site's sign-ups.
Revisit it once there is real traffic. Lookups are counted in `Rails.cache`, which is memcached in production, so a
restart loses the count. That only ever lets a few extra lookups through.

## What it does

- Only the domain (for example `example.org`) is sent, never the part before the `@`, a name or an account id, and no
  log line carries an address or domain.
- A new sign-up, or an email change, at a disposable domain is refused with a plain message on the email field, which
  includes the contact address in case it is a mistake. Relay addresses (such as hide-my-email) are allowed.
- Sign-in is not checked, and someone already at a disposable domain can still edit their name and password.
- A lookup that fails, is throttled or is over budget gives no answer, and the sign-up goes ahead as it did before. One
  line is logged, without the domain. When the budget runs out it is logged once a day.
- Answers are remembered per domain: 28 days if flagged, 2 days if clean (new disposable domains look clean at first),
  5 minutes if the lookup failed. One new domain is looked up a second at most.

## Marking existing accounts

Accounts that signed up before the check are never blocked. To find the ones at disposable domains:

```
bundle exec rake application:users:tag_disposable_email                  # dry run: lists, changes nothing
DRYRUN=0 bundle exec rake application:users:tag_disposable_email         # sets disposable_email_detected_at
LIMIT=200 bundle exec rake application:users:tag_disposable_email        # cap the number of domains looked up
```

It works newest accounts first, since spam is recent, and stops when only 300 lookups of the budget are left, which are
kept for sign-ups. Domains it has checked are remembered for 28 days, so running it again carries on where it stopped.
Even a dry run looks each domain up, because that is the only way to know what it would mark, so it spends budget.

It prints one line per account as `id`, `created_at` and `domain`, never the address or name, so the output is safe to
paste into an issue. Staff review the marked accounts in the admin panel: type `disposable:` in the users search box.
What happens to a marked account is a separate decision.

## Rollout

Only new sign-ups are blocked and a failed lookup lets people through, so there is no one to lock out and no
"detect only" stage.

1. Merge it with no key set.
2. Add the key to staging's credentials and deploy, then try signing up with an address at a domain you have confirmed
   UserCheck reports as disposable. Expect it to be refused. If the sign-up goes through, check that memcached is
   reachable from the app: when it isn't, every lookup quietly gives no answer and nothing is logged.
3. Before production, decide whether the sign-up page's privacy note ("None of your information will ever be given to
   third parties") needs new wording now that the domain is sent to UserCheck, and check the privacy policy covers it.
4. Add the key to production's credentials and deploy.
5. Run the marking task as a dry run, review the list, then run it with `DRYRUN=0`.
