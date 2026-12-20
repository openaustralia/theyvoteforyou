<p align="center">
  <a href="https://theyvoteforyou.org.au">
    <img src="app/assets/images/tvfy_general_social_card.png" width="600"
      alt="They Vote For You: how does your MP vote on the issues that matter to you?">
  </a>
</p>

<p align="center">
  The code behind <a href="https://theyvoteforyou.org.au">theyvoteforyou.org.au</a>, which shows how your MP votes in
  Federal Parliament.
</p>

<p align="center">
  <a href="#getting-started">Getting started</a> · <a href="#documentation">Documentation</a> ·
  <a href="#contributing">Contributing</a> · <a href="#support-our-work">Support</a> · <a href="#licence">Licence</a>
</p>

<p align="center">
  <a href="https://github.com/openaustralia/theyvoteforyou/actions/workflows/rubyonrails.yml"><img
    src="https://github.com/openaustralia/theyvoteforyou/actions/workflows/rubyonrails.yml/badge.svg"
    alt="Build status"></a>
  <a href="https://www.skylight.io/app/applications/WaEcq22vbGmE"><img
    src="https://badges.skylight.io/status/WaEcq22vbGmE.svg?token=vUJxZEeaJsAHAZwuG7jUg1kAynbWf1OKnhhXosl9ibc"
    alt="View performance data on Skylight"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-AGPL--3.0--or--later-blue"
    alt="Licence: AGPL-3.0-or-later"></a>
</p>

## Introduction

In our democracy the definitive exercise of the power we give our politicians
when we vote them into office is how they vote in our parliaments on our behalf.
Yet you probably don't know how your MP votes. This isn't your fault.

Parliamentary voting information is notoriously difficult to find and analyse.
This project changes that by making it understandable and easy to use.

Over 10 years ago the pioneering [Public Whip](http://www.publicwhip.org.uk/) project was created in the UK. This is an evolution of that original PHP application into a modern Rails application.

### Process overview

The [OpenAustralia.org](https://www.openaustralia.org.au) project
[parses](https://github.com/openaustralia/openaustralia-parser) the Australian
Federal Hansard into [ParlParse](http://parser.theyworkforyou.com/) format (this
due to its history of being a fork of the UK
[TheyWorkForYou](http://www.theyworkforyou.com/) project). The debates XML files the parser creates, also available on
[data.openaustralia.org](http://data.openaustralia.org.au/), contain voting data
and we load this into a Rails application.

[Other countries](docs/other-countries.md) covers the upgrade path for the UK Public Whip and how Ukraine's data is
loaded.

## Getting started

On a fresh machine, run `bin/setup-host`, which installs the [requirements](docs/development.md#requirements), then
runs `make setup`. With the requirements already installed:

```
make setup
bundle exec rails s
```

Then open <http://localhost:3000>. Run the specs with `bundle exec rake`. [Development](docs/development.md) covers
everything else, including real data, running in Docker and what to do if the app won't start.

## Documentation

- [Development](docs/development.md): requirements, first-time setup, running the specs, search, and style and
  security checks
- [Loading data](docs/loading-data.md): the rake tasks that load members, divisions and Popolo data
- [Production](docs/production.md): deploying, Sentry release tracking and the Ukraine server
- [Admin panel and feature flags](docs/admin.md): making the first admin, announcements and feature flags
- [Other countries](docs/other-countries.md): the UK upgrade path and Ukraine's data
- [AGENTS.md](AGENTS.md): working knowledge of the codebase for AI coding agents, and a useful orientation for
  people too
- [Architecture decision records](docs/adr) and the [glossary](GLOSSARY.md)

## Contributing

Contributions are welcome. This repository follows the OpenAustralia Foundation's
[contributing guide](https://github.com/openaustralia/.github/blob/main/.github/CONTRIBUTING.md), which covers
branches, pull requests, sign-off and how to disclose help from AI tools. Report a bug or suggest a feature in
[GitHub issues](https://github.com/openaustralia/theyvoteforyou/issues).

## Support our work

We're powered by donations from people like you. Your donations keep They Vote For You running.

[![Donate](https://img.shields.io/badge/Donate-800000?style=for-the-badge&logo=data:image/svg%2bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZmZmZiI+PHBhdGggZD0iTTEyIDIxLjM1bC0xLjQ1LTEuMzJDNS40IDE1LjM2IDIgMTIuMjggMiA4LjUgMiA1LjQyIDQuNDIgMyA3LjUgM2MxLjc0IDAgMy40MS44MSA0LjUgMi4wOUMxMy4wOSAzLjgxIDE0Ljc2IDMgMTYuNSAzIDE5LjU4IDMgMjIgNS40MiAyMiA4LjVjMCAzLjc4LTMuNCA2Ljg2LTguNTUgMTEuNTRMMTIgMjEuMzV6Ii8+PC9zdmc+)](https://donate.oaf.org.au)
[![Sponsor on GitHub](https://img.shields.io/badge/Sponsor_on_GitHub-800000?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/openaustralia)

OpenAustralia Foundation is an online library and a charity registered with ACNC, endorsed for charity tax
concessions. At this time, donations are **not** tax deductible.

## Credits

The hand logo is by Miška Mandić.

This project uses some icons from the noun project under creative commons licenses:

* Check icon by useiconic.com from The Noun Project
http://thenounproject.com/term/check/45904/
* Delete icon by useiconic.com from The Noun Project
http://thenounproject.com/term/delete/45301/
* Speech Icon by Lissette Arias from the Noun Project
http://thenounproject.com/term/lecturer/8076/
* User Icon by Universal Icons from the Noun Project
https://thenounproject.com/icon/user-3692903/

## Licence

They Vote For You is free software under the
[GNU Affero General Public License](https://www.gnu.org/licenses/agpl-3.0.html), version 3 or later. It builds on
the UK Public Whip. See [LICENSE](LICENSE) for the full terms.
