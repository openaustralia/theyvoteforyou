# Production

## Extra Requirements

* Memcached

## Australia

### Deployment

The code is deployed using Capistrano. To deploy to production run:

    bundle exec cap production deploy

#### Sentry release tracking

Each deploy notifies [Sentry](https://oaf-org-au.sentry.io/) of the new
release so that errors can be linked back to the commits that introduced them.
This runs on your machine as part of the deploy and needs a one-off setup.
`make deploy-production` and `make deploy-staging` install the CLI if it's missing and remind you to log in, or you can
run `make sentry-check` beforehand. To do it by hand:

1. Install the [Sentry CLI](https://cli.sentry.dev/getting-started/) (v4,
   the `sentry` binary): `brew install getsentry/tools/sentry` on a Mac, or
   on Linux `curl https://cli.sentry.dev/install -fsS | bash`. The older v3
   `sentry-cli` binary is also still supported if you have it installed.
2. Authenticate. The easiest way is the browser-based login (v4 only):

   ```
   sentry auth login
   ```

   Alternatively (and for v3), create a personal auth token at
   https://oaf-org-au.sentry.io under Settings → Auth Tokens → Create New
   Token, with only the `project:releases` scope, and put it in
   `~/.sentryclirc`:

   ```
   [auth]
   token=your-token-here
   ```

   or set the `SENTRY_AUTH_TOKEN` environment variable. The org, project and
   URL are picked up automatically from this repository's `.sentryclirc`.
3. Check it works with `sentry auth status` (v4) or `sentry-cli info` (v3).

If you haven't done this setup, deploys still work as normal; the release
tracking step is skipped with a warning.

## Ukraine

### Server provisioning

Ukraine's server has its configuration management in [another repository](https://github.com/OPORA/publicwhip_server/). Once you've run the server provisioning tasks you can follow the instructions below to deploy the application.

### Deployment

After provisioning your development server, set up and deploy using [Mina](http://mina-deploy.github.io/mina/):

```
bundle exec mina ukraine_dev setup
bundle exec mina ukraine_dev deploy

# Now you can load people data
bundle exec mina ukraine_dev rake[application:load:popolo[https://raw.githubusercontent.com/everypolitician/everypolitician-data/master/data/Ukraine/Verkhovna_Rada/ep-popolo-v1.0.json]]

# And some vote data
bundle exec mina ukraine_dev rake[application:load:popolo[https://arcane-mountain-8284.herokuapp.com/vote_events/2015-07-14]]

# Setup caches
bundle exec mina ukraine_dev rake[application:cache:all_except_people_distances]

# Then build the index so search works
bundle exec mina ukraine_dev rake[searchkick:reindex:all]
```

To deploy to the **production** server, replace `ukraine_dev` with `ukraine_production` in the above commands.
