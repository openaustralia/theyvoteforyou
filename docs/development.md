# Development

[AGENTS.md](../AGENTS.md) carries the working knowledge of the codebase for AI coding agents
(and is a useful orientation for humans too). Cross-cutting engineering decisions are recorded as Architecture
Decision Records in [docs/adr/](adr); add a new numbered file when you make one. [GLOSSARY.md](../GLOSSARY.md) holds
the canonical vocabulary for concepts with more than one plausible name.

## Requirements

- Docker, running natively on your machine. On a Mac with Apple Silicon, use the arm64 build of Docker Desktop (or
  OrbStack). Every image in `.devcontainer/compose.yaml` has an arm64 build, so nothing runs under emulation.
- [mise](https://mise.jdx.dev) (preferred) or rbenv, which `make setup` uses to install the Ruby in `.ruby-version`.
- A MySQL client library, to build the `mysql2` gem, and HTML Tidy, which the specs need:

  ```
  brew install mysql tidy-html5                       # macOS
  sudo apt-get install default-libmysqlclient-dev tidy  # Debian/Ubuntu
  ```

  On macOS the `mysql` formula includes a MySQL server. Don't start it, because the MySQL container uses port 3306.

On a fresh machine, run `bin/setup-host` (or `make host-setup`), which installs all of these, then runs `make setup`.
It supports:

- Ubuntu 22.04, 24.04 and 26.04 LTS
- Debian 12 (bookworm) and 13 (trixie)
- macOS recent enough to run Docker Desktop, with [Homebrew](https://brew.sh)

It also makes a best effort on WSL2 running Ubuntu or Debian, and on other Ubuntu or Debian derivatives such as Mint
or Pop!_OS, with a warning. Native Windows, outside WSL2, isn't supported. The `setup-host-test` workflow, run by hand
from GitHub Actions, tests it on each Linux release above.

If a port the containers need is already in use, or you run more than one worktree at once, see
[Port clashes](#port-clashes) for the variables that move each one.

## First-time setup

```
make setup
```

This starts MySQL, Elasticsearch, dejavu, mailpit and memcached in Docker, installs Ruby and the gems, copies
`config/database.yml` from its example (which works as it is), and creates the database with seed data. It's safe to
rerun, for example after pulling changes.

The seed data is only a few records. For real data, run `make seed` (or `make seed FROM=2024-02-01 TO=2024-03-31` for
other dates). It needs network access to [data.openaustralia.org.au](http://data.openaustralia.org.au/), and is
slow: about 4 minutes on a fast connection, mostly loading members, as it checks every person's photo. It runs
these, which you can also run on the host:

```
bundle exec rake application:load:members
bundle exec rake "application:load:divisions[2021-07-01,2021-10-31]"
bundle exec rake application:cache:all_except_people_distances
bundle exec rake searchkick:reindex:all
```

`make seed` skips people distances, how similarly each pair of people votes, which the "friends" pages show. They
take a long time to calculate, so `make seed` uses `application:cache:all_except_people_distances`. Run
`application:cache:all` when you need them.

Start the app with `bundle exec rails s`, then open <http://localhost:3000>.
Mail sent in development is caught by mailpit at <http://localhost:1088>, and
<http://localhost:3000/rails/mailers> previews the app's emails without sending them.

To run the app in Docker instead, run `make up`, or open the repo as a dev container. The app container installs gems
and sets up the database itself, and `make shell` gives you a shell in it for the data loading commands above.

`make down` stops either setup and keeps the data. `make clean` also removes what was built (images, gems), so the
next start rebuilds from scratch, still keeping the data. `make clobber` removes the data too, then prunes stopped
containers, unused images and build cache for every project on the machine, which is worth doing after switching
branches or changing dependencies. Other projects only have to download or rebuild again; their data is untouched.
`make status` shows what's running, on which ports, and the addresses to browse with a sign-in. Run `make` to list all the targets.

> [!CAUTION]
> As a last resort, `docker system prune --all --volumes --force` also deletes unused volumes, which can include the
> databases of every stopped Docker project on the machine, not just this one.

## Port clashes

| Variable             | Default | Publishes                                                   |
|----------------------|---------|-------------------------------------------------------------|
| `WEB_PORT`           | 3000    | the app                                                     |
| `DB_PORT`            | 3306    | MySQL. Rails reads it too, via `config/database.yml`        |
| `ELASTICSEARCH_PORT` | 9200    | Elasticsearch. Rails builds `ELASTICSEARCH_URL` from it     |
| `DEJAVU_PORT`        | 1358    | dejavu Elasticsearch browser                                |
| `MAILPIT_SMTP_PORT`  | 1025    | mailpit SMTP. Rails reads it too, in `development.rb`       |
| `MAILPIT_WEB_PORT`   | 1088    | mailpit web UI                                              |
| `MEMCACHED_PORT`     | 11211   | memcached. Rails and the memcached specs read it too        |
| `CHROMEDRIVER_PORT`  | 9515    | chromedriver for browser specs on the host, not Docker      |

Selenium also locks the port just below `CHROMEDRIVER_PORT` while it starts chromedriver, so checkouts that run
browser specs at the same time need values at least 2 apart. Without that, a run can fail with "unable to bind to
locking port".

Put overrides in `.env` at the repo root, which is gitignored, with different values in each worktree. Compose reads
it however you start the stack. Containers and data are named `theyvoteforyou` (`name:` in `compose.yaml`), so a second
checkout of this repo, such as a worktree, shares them unless its `.env` also sets its own `COMPOSE_PROJECT_NAME`.
`make setup` loads `.env` for you. For other host-side commands to see the same values, put `dotenv` in a gitignored
`.envrc` if you use direnv, or run `set -a; . ./.env; set +a`. Services you rarely need from the host get a random
port, which `make status` shows. To see what holds a port, use `ss -ltnp | grep 3306` (Linux) or
`lsof -iTCP:3306 -sTCP:LISTEN` (macOS); a database server installed on the host is the usual culprit.

## If the app won't start

Startup fails loudly on purpose, so a broken setup gets noticed instead of hiding behind a container that looks fine.
If setup fails, or takes longer than `START_LIMIT` (5 minutes here, set in `.devcontainer/compose.yaml`), the `app`
container stops, `make up` reports the failure, and the dev container shows an error instead of opening.

To fix it:

1. `make status` shows which container stopped, and `make logs SERVICE=app` shows why.
2. `make shell` opens a shell in a fresh `app` container even when it has stopped, so you can rerun the setup by hand
   and fix the problem.
3. `make up`, or reopen the dev container, to start again.

On a slow machine, a longer limit can go in `.env`, for example `START_LIMIT=20m`.

## Running the specs

```
bundle exec rake
```

Or `make test` to run them in Docker, as CI does (`ARGS=spec/models/division_spec.rb` runs just one file).

The specs use the `tvfy-test` database in the same MySQL container, which `make setup` creates.

The memcached specs use the memcached container, on `MEMCACHED_PORT`. If you started the stack before it had memcached,
run `make services-up` again, or they fail with "memcached ... is not answering".

## Caching

Development caches with memcached, as production does, so the Rails server, rake tasks and the console share one cache.
That cache outlives restarts and branch switches, so a cached value from earlier work can explain odd behaviour, such
as a remembered email domain verdict. To empty it, run `bin/rails runner 'Rails.cache.clear'`, or `make down` then
`make services-up`. To keep the cache in each Rails process instead, set `DEV_CACHE_STORE=memory` in `.env`.

If memcached isn't running, Rails logs the connection errors and carries on without caching. The specs use no
cache, apart from the memcached specs.

## How development differs from production

- Production serves the app with nginx and Passenger. Development uses the Rails server.
- Production uses RDS MySQL 8.4 and Elasticsearch 7.17.7. Development runs the same versions in containers, with
  databases named `tvfy-development` and `tvfy-test` where production uses `tvfy-production` and `tvfy-staging`.

## Memory requirements

Add enough swap that the machine noticeably slows down before the out-of-memory killer starts closing programs, so
you get the chance to close things yourself: half your RAM on a hard disk, or as much as your RAM on an SSD. To
hibernate, swap must be at least as big as RAM.

| RAM   | What to expect                                                                                            |
|-------|-----------------------------------------------------------------------------------------------------------|
| 8 GB  | Fine with a light editor such as vim, but not a full IDE such as VS Code or RubyMine                      |
| 16 GB | Comfortable for one project at a time with a full IDE, including in the dev container. We design for this |
| 32 GB | Comfortable switching between two projects, or running heavier tools alongside                            |

VS Code and RubyMine each run part of themselves inside the dev container, so the `app` container's limit is 8 GB, as
RubyMine recommends. Running Rails on the host with `make services-up` uses less. The limits in
`.devcontainer/compose.yaml` are ceilings, not reservations, so they cost nothing when unused. See
[#1649](https://github.com/openaustralia/theyvoteforyou/issues/1649) for the reasoning.

## Bundler platforms

`Gemfile.lock` lists these platforms, so `bundle install` on any of them leaves it unchanged:

| Platform        | Covers                                                                        |
|-----------------|-------------------------------------------------------------------------------|
| `aarch64-linux` | Docker on Apple Silicon (containers run `linux/arm64`), and ARM Linux or WSL2 |
| `x86_64-linux`  | Docker on Intel, and x86_64 Linux or WSL2                                     |
| `arm64-darwin`  | Running Ruby directly on an Apple Silicon Mac                                 |
| `x86_64-darwin` | Running Ruby directly on an Intel Mac                                         |

The macOS platforms have no version number, so a macOS upgrade doesn't add another. To restore them:

```
bundle lock --add-platform aarch64-linux arm64-darwin x86_64-darwin x86_64-linux
```

The generic `ruby` platform is left out on purpose: several gems here (such as ffi, nokogiri and libv8-node) only ship
precompiled builds for the platforms above, and `ruby` makes Bundler compile them from source instead.

## Search

Search requires [Elasticsearch](https://www.elastic.co/elasticsearch). In development, `make services-up` runs it
in Docker on port 9200, and the dejavu browser at <http://localhost:1358> lets you look at the index.

Add data to your index the first time with `bundle exec rake searchkick:reindex:all` and
[Searchkick](https://github.com/ankane/searchkick) should take care of updates from there.

## To run style and coding checks

    bundle exec rubocop

Or `make lint` to run them in Docker.

## To check for security updates

Either check [Dependabot alerts](https://github.com/openaustralia/theyvoteforyou/security/dependabot)
for the main branch, taking note of when the last check was run, **or** run manually on current branch:

    bundle exec ruby-audit
    bundle exec bundle-audit
