# AGENTS.md

This file provides guidance to AI coding agents (Claude Code, GitHub Copilot, Codex, and others) when working with code
in this repository. `CLAUDE.md` and `.github/copilot-instructions.md` point here, so there is one file to keep current
rather than several that drift apart.

## What this is

They Vote For You (theyvoteforyou.org.au) is a Rails 8 app that makes Australian parliamentary voting data
understandable. It's an evolution of the UK Public Whip PHP project, and the same codebase (via the `php-compatibility`
branch) also serves the UK. A parallel Ukraine deployment loads data from morph.io scrapers via Popolo format instead of
the Australian Hansard XML pipeline.

Small team, low-capacity charity (OpenAustralia Foundation). Favour simple, low-maintenance solutions over ones that
need ongoing attention.

This repo is worked on via terminal Claude Code, GitHub Copilot, VS Code, RubyMine, and cloud IDEs alike. Keep guidance
and commands in this file working across all of them, not just one, both when following it and when adding to it.

`design_docs/principles.md`, `design_docs/design_persona.md` and `design_docs/user-questions.md` describe who the site
is for and how it should behave. Read them before changing anything user-facing.

## Org-wide standards

OAF keeps its shared process and agent rules in [`openaustralia/.github`](https://github.com/openaustralia/.github),
and this repository has no `CONTRIBUTING.md`, issue templates or pull request template of its own. Read these before
you start, and follow them over this file where the two differ. Flag the difference to the human before editing this file:

- [`AGENTS.md`](https://github.com/openaustralia/.github/blob/main/AGENTS.md): how OAF writes (non-partisan, Australian
  English, no em dashes, fictional placeholders) and how agents operate in any OAF repository (staging commits, draft
  pull requests, drafting issues rather than creating them, secrets, AI disclosure).
- [`.github/CONTRIBUTING.md`](https://github.com/openaustralia/.github/blob/main/.github/CONTRIBUTING.md): branch
  naming, DCO sign-off and the `Assisted-by:` trailer.
- The pull request and issue templates in the same repository.

OAF does not ask for a Contributor Licence Agreement.

`.github/CODEOWNERS` here is repo-local and overrides the org default.

## Development environment

Ruby is pinned in `.ruby-version`. MySQL 8.4, Elasticsearch 7.17.7, dejavu, mailpit and memcached always run in
Docker. Setup, first-time data loading, troubleshooting and port clashes are in
[docs/development.md](docs/development.md), so read that rather than restating it here. In short:

```
make setup                  # Ruby, gems, config/database.yml, and the database with seed data
bundle exec rake            # full spec suite
bundle exec rails server    # http://localhost:3000
```

Details agents trip over:

- `make setup` runs `bin/setup --skip-server`, which is safe to rerun. Without `--skip-server`, `bin/setup` ends by
  starting Rails. The app container runs `bin/setup` too, so it mustn't depend on mise or rbenv.
- Running Rails on the host with `make services-up` is the usual choice, as specs, debuggers and IDE integrations work
  as normal.
- Confirmation emails in development are caught by mailpit (<http://localhost:1088>), a Docker service, not a gem.
- A second checkout, such as a worktree, shares containers and data unless its gitignored `.env` sets its own ports and
  `COMPOSE_PROJECT_NAME`. See [Port clashes](docs/development.md#port-clashes).

### Makefile targets

Run `make` (or `make help`) to list the targets, including `make up`, `make test`, `make lint`, `make seed` and
`make status`. When adding a target, put a `## ` description on the same line as the target name, or `make help` won't
list it.

One stack, defined in `.devcontainer/compose.yaml`, serves `make`, plain `docker compose` and the dev container.
`make up` and `make services-up` return once every service passes its healthcheck, and a start slower than
`START_LIMIT` fails loudly on purpose; see [If the app won't start](docs/development.md#if-the-app-wont-start).

## Tests and linting

`make test` and `make lint` run the commands below in the app container, so they need nothing but Docker on the
host. `make test` also resets the test database first, as CI does. On the host:

```
bin/rake                                   # default task: full spec suite (this is what CI runs)
bin/rspec spec/models/division_spec.rb     # single file
bin/rspec spec/models/division_spec.rb:42  # single example by line
bin/rubocop                                # style and lint checks
bin/rubocop --parallel                     # as CI runs it
bundle exec ruby-audit                     # Ruby security advisories
bundle exec bundle-audit                   # gem security advisories
```

CI (`.github/workflows/rubyonrails.yml`) runs on every pull request and on pushes to `main`, with three jobs: `test`
(MySQL 8.4 and memcached services, `apt install tidy`, `bin/rails db:schema:load`, then `bin/rake`), `test-arm` (the
same on Ubuntu ARM, not yet blocking) and `lint` (`bin/rubocop --parallel`). Brakeman is commented out pending a Rails
upgrade, so `bin/brakeman` exists but isn't a gate.

Qlty (`.qlty/qlty.toml`) runs RuboCop plus checks for the other file types. `qlty check` covers the files your branch
changes. RuboCop formats Ruby, and `.editorconfig` covers everything else. Qlty can't read `Gemfile.lock`, so when you
update RuboCop or its plugins, change the versions in `.qlty/qlty.toml` to match. CI also uploads spec coverage to Qlty.

Specs use RSpec with Capybara (features), FactoryBot, VCR/WebMock for external HTTP (cassettes in
`spec/vcr_cassettes`), and SimpleCov with `app/controllers/admin/` and `app/dashboards/` filtered out of coverage.

### Writing specs

Follow [Better Specs](https://www.betterspecs.org/) in new specs, and in the examples you change. In particular:

- Name the method in `describe`: `.finish` for a class method, `#finish` for an instance method.
- Start each `context` with "when", "with" or "without".
- Keep descriptions under 40 characters, in the present tense, without "should".
- Check one thing per example. Slow specs, such as feature specs, can check several.
- Use `subject` and `let` rather than instance variables.
- Mock only what the specs can't use, such as external HTTP (use VCR or WebMock), and run this repository's own code for
  real.

Many older specs don't follow this yet. Leave them alone unless you're changing them anyway.

### Test gotchas worth knowing before you debug

- **HTMLTidy must be on `PATH`.** `spec/html_compare_helper.rb` shells out to the `tidy` binary to normalise HTML before
  comparing it, and fails with a clear error if it's missing. The dev image includes it. It
  uses `/usr/local/bin/tidy` if that exists (Intel Homebrew) and otherwise whatever `tidy` is on `PATH`, which is where
  Apple Silicon Homebrew (`/opt/homebrew/bin`) puts it.
- **`FactoryBot.lint` runs in `before(:suite)`.** One broken factory fails the whole run before a single example
  executes, so a confusing "nothing ran" failure usually means a factory, not the spec you just wrote.
- **Searchkick callbacks are disabled in tests** (`Searchkick.disable_callbacks`). Code that reindexes must guard on
  `Searchkick.callbacks?`, as `WikiMotion` does, or it will blow up under test.
- **Delayed Job runs inline in tests** (`Delayed::Worker.delay_jobs = false`), so queued work executes synchronously.
- The Docker stack runs Elasticsearch 7.17.7, matching production, and the Gemfile has
  `elasticsearch, "~> 7"`. Check what's actually running before blaming a version mismatch.

## Architecture

### Domain model

The core relational chain, from a single parliamentary vote up to policy analysis:

- **`Person`**, a real individual, persists across time. Has many **`Member`**s (one per stint representing an
  **`Electorate`**/**`Office`** in a **`House`**, `representatives` or `senate`). Delegates most display info (name,
  party, current status) to `latest_member`.
- **`Division`**, a single vote event in parliament (has a motion, a date, a house). Has many **`Vote`**s (one per
  member who voted), and a cached `Whip` per party (aggregate aye/no/tell counts, used for fast tallies instead of
  counting `Vote` rows). `DivisionInfo` holds computed aggregates (turnout, majority) that `Division` delegates to.
- **`WikiMotion`**, a user-editable title/description overlay on a `Division`'s raw imported motion text. Each edit is
  a new row, so the rows are the history. `Division#name`/`#motion` prefer the wiki version over the raw imported one
  when present.
- **`Policy`**, a curated topic (e.g. "climate change") linking a set of `Division`s via `PolicyDivision` (each
  recording whether an aye/no vote counts *for* or *against* the policy). Policies are user-authored/edited content
  (`has_paper_trail`), reviewed via an admin workflow (`private` enum: `published` / `provisional` / legacy).
- **`PolicyPersonDistance`** / **`PeopleDistance`**, precomputed "how closely does this person's voting record align
  with this policy / with this other person" scores, recalculated by background jobs
  (`CalculatePolicyPersonDistancesJob`) rather than on read.
- **`Watch`**, lets a `User` subscribe to a `Policy` or `Division`; `AlertWatchesJob` emails on relevant changes.

`House.australian` is the single list of valid house names (`representatives`, `senate`). It's the main place the schema
is Australia-specific.

### Data loading

`app/lib/data_loader/` ingests data from two distinct sources into the same schema:

- **Australia**: `debates_xml.rb` / `division_xml.rb` parse ParlParse-format debate XML from data.openaustralia.org.au
  (produced by the separate `openaustralia-parser` project) into `Division`/`Vote`/`Whip` records.
  `members.rb`/`offices.rb`/`electorates.rb` load MP/electorate data. Invoked via `application:load:*` rake tasks;
  `application:load:daily` runs nightly via cron in production (09:15).
- **Ukraine (and other Popolo countries)**: `popolo.rb` loads people *or* vote data from Popolo-format JSON (produced by
  EveryPolitician / a morph.io scraper plus the `morph_popolo` proxy) via `application:load:popolo[url]`. Whichever
  Popolo content the file contains determines what gets loaded. No separate flag needed.

Both paths converge on the same `Person`/`Member`/`Division`/`Vote` models. The rest of the app (policies, distances,
views) doesn't care which country the data came from.

Rake tasks live in `lib/tasks/application.rake`, grouped into `application:load:`, `application:cache:`,
`application:cards:` (social sharing images, generated by `app/lib/card_screenshotter/`), `application:portraits:`
(mirrors MP portraits from openaustralia.org.au into `public/system/portraits/`, see ADR 0004),
`application:links_valid:`, `application:seed:`, `application:config:`, `application:cron:` (the nightly refresh),
`application:email_suppressions:` and `application:users:`.

### Authorization and admin

- Pundit policies (`app/policies/`) gate actions like editing divisions and policies; `ApplicationPolicy` is the base.
- The `administrate` gem powers a separate admin panel (`app/dashboards/`, `Admin::` namespaced controllers) at
  `/admin`, restricted to `User#admin?`. The first admin must be granted via `rails console` (see
  "Accessing the admin panel" in docs/admin.md).
- `flipper` feature flags gate in-progress features. Flag names created in the admin UI
  (`/admin/flipper/features`) must match the symbols used in code, and the description list in
  `config/initializers/flipper.rb` should be kept in step. Nothing checks this for you.
- Devise handles authentication, with `invisible_captcha` on public sign-up forms.

### Search

`searchkick`-backed Elasticsearch indices exist on `Division`, `Policy` and `Member`, with index names of the form
`tvfy_divisions_#{Rails.env}` so test/dev/prod don't collide. `WikiMotion` isn't indexed itself; creating one reindexes
its `Division`. Reindex with `bundle exec rake searchkick:reindex:all` after bulk data loads.

### Deployment

- Australia: Capistrano (`make deploy-production` / `make deploy-staging`, or `bundle exec cap production deploy`).
  Config in `Capfile` and `config/deploy/`.
- Ukraine: Mina, config in `Minafile`. The `ukraine_dev` and `ukraine_production` stages that `docs/production.md`
  uses aren't defined in this repo, so check with someone who deploys Ukraine before relying on those commands. Server
  provisioning lives in a separate repo (`OPORA/publicwhip_server`).
- These, and any rake task run with `RAILS_ENV=production` (see docs/loading-data.md), are reference
  material, not routine commands. **Never run one without an explicit, specific go-ahead for that exact action, right
  now**, regardless of how confident the request sounds.

## Conventions worth knowing

- Use https://rubystyle.guide/ as the baseline Ruby style guide, customised by `.rubocop.yml`. Run `bin/rubocop` rather
  than trying to memorise every rule. A few customisations worth knowing up front:
    - Add `frozen_string_literal: true` at the top of every new Ruby file (RuboCop's own default, not a project
      customisation, but easy to forget).
    - Use double-quoted strings, not single quotes (`Style/StringLiterals`; the community default is single quotes and
      this repo deliberately overrides it).
    - `Layout/LineLength` and most `Metrics/*` cops are deliberately disabled, not because long lines or methods are
      wanted, but because there's existing code to clean up first. Try to keep new lines to a maximum of 120 characters.
    - Likewise, keeping methods to 20 lines and files to 200 lines (400 for specs), and one responsibility per file, are
      guidelines rather than hard limits. Use size as a trigger to ask "would breaking this up make it easier to
      understand and test?", not as a number to enforce.
    - `config/initializers/*`, `config/routes.rb`, `db/migrate/*`, `db/schema.rb`, `bin/*` and `vendor/` are excluded
      from RuboCop entirely, so a clean `bin/rubocop` says nothing about those files.
- Aim to work through and clear `.rubocop_todo.yml` when you're already working on relevant code. It lists specific
  cop/file exclusions still to be fixed, for example `Rails/StrongParametersExpect` across most controllers.
- A spec file 2-3x the size of the file it tests is not unusual; 5x or more is a sign the spec (or the code under it)
  needs restructuring, not just patience. Flag it and ask rather than restructuring anything unprompted.
- Comments explain why, not what, when that isn't self-evident; prefer clearer code to a comment describing it. Write
  for a Ruby developer returning after a long gap: no need to teach Ruby or Rails basics, but point succinctly to
  relevant docs in the file or class comment.
- Views are HAML, styles are Sass with Bootstrap 3.

## Working with AI tools

Org-wide agent rules are in "Org-wide standards" above. Short versions of the ones this project leans on, for tools
that can't fetch the org file:

- Never imply that OAF endorses or criticises any party, candidate, vote or position, in copy, comments or admin text.
  Report what the data says and let it speak.
- Use Australian spelling in new code ([ADR 0001](docs/adr/0001-australian-spelling-in-new-code.md)), and no em dashes
  anywhere.
- Use fictional placeholders in specs, factories and test data. This database holds records about real people.
- Don't fabricate citations, figures or URLs. Say when something is unverified.

Specific to this repository:

- Test reality, not mocks, for internal objects. VCR/WebMock cover external calls. (`RSpec/SubjectStub` is disabled in
  RuboCop because of existing debt, not because stubbing internals is the goal.)
- Check `docs/adr/` for past cross-cutting decisions, and `GLOSSARY.md` for canonical vocabulary, before assuming in an
  unfamiliar area of the codebase. When a decision spans multiple files, record it as a new ADR (numbered sequentially,
  one short file per decision) rather than repeating the same comment in several files.
- When staging a commit, write the proposed message to `.git/GITGUI_MSG` (used by `git gui`), or wherever your IDE picks
  up a prepared message. Check that file first, and ask before overwriting a draft that's already there.
- When a commit message body covers more than one distinct point, use a markdown bullet list rather than one flowing
  paragraph; it's easier to scan and review.

## Agent skills

Per-repo configuration for the engineering skills lives in `docs/agents/`. Each file below is the source of truth for
one thing the skills need to know; edit them directly rather than re-running the setup.

### Issue tracker

Issues live as GitHub issues in `openaustralia/theyvoteforyou`, driven through the `gh` CLI. See
`docs/agents/issue-tracker.md`.

### Triage labels

The five canonical triage roles use their default label strings: `needs-triage`, `needs-info`, `ready-for-agent`,
`ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context. `GLOSSARY.md` holds the domain glossary and `docs/adr/` the decisions, alongside `design_docs/`. See
`docs/agents/domain.md`.
