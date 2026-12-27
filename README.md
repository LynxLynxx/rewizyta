# Rewizyta

[![CI](https://github.com/LynxLynxx/rewizyta/actions/workflows/ci.yml/badge.svg)](https://github.com/LynxLynxx/rewizyta/actions/workflows/ci.yml)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)

*Rewizyta* (Polish: a return visit) is an offline-first app for one-person field
technicians in Poland: chimney sweeps, gas and boiler servicemen. They look after
300–600 clients who each need a service every 3 or 12 months, and today they keep
those dates in their head, a notebook or phone contacts. Clients drift to competitors
because nobody reminds them.

**Core promise: no client gets lost, and the app works on one phone, without signal.**

The app keeps clients, their equipment and service cycles, calculates when each
visit is due, books appointments and sends SMS reminders from the server, so they
go out even when the phone is off. It is open source and the backend is meant to be
self-hosted with one command.

> Status: pre-MVP. The repository contains the structure and the design documents.
> See [`docs/IMPLEMENTATION_PLAN.md`](docs/IMPLEMENTATION_PLAN.md) for what is being built next.

## Documents

| Document | Read it for |
|---|---|
| [`docs/PRD.md`](docs/PRD.md) | The problem, the users, the feature set (MVP, V1, later) and the known risks. |
| [`docs/TRD.md`](docs/TRD.md) | How the app, the backend, the SMS pipeline and the websites fit together; the offline-first sync design. |
| [`docs/APP_FLOW.md`](docs/APP_FLOW.md) | Every screen of the app, the navigation and the key journeys as tap paths. |
| [`docs/DESIGN_BRIEF.md`](docs/DESIGN_BRIEF.md) | The user's setting, design principles, brand, copy and accessibility rules. |
| [`docs/BACKEND_SCHEMA.md`](docs/BACKEND_SCHEMA.md) | Every table, locally (drift/SQLite) and remotely (Postgres), plus the sync and RLS rules. |
| [`docs/IMPLEMENTATION_PLAN.md`](docs/IMPLEMENTATION_PLAN.md) | Milestones and their status. |
| [`CLAUDE.md`](CLAUDE.md) | Conventions and hard rules for anyone (human or AI) changing the code. |

## Repository layout

This is a [Melos](https://melos.invertase.dev) monorepo.

```
rewizyta/
├── apps/
│   ├── mobile/      Flutter app (Android first, iOS second): bootstrap, DI, router, pages.
│   └── website/     Public site: the waitlist until launch, then the app's info and support pages. Jaspr, static.
├── packages/        Layer packages: rewizyta_models, _repositories (drift), _services,
│                    _blocs (flutter_bloc), _view_models, _widgets (theme), _localization,
│                    _shared (get_it).
├── supabase/        Backend: SQL migrations, edge functions, local config.
├── tool/            Layering audit and format helper used by the melos scripts; QA emulator start/stop.
├── docs/            Design documents.
└── pubspec.yaml     Melos workspace root and scripts.
```

## Getting started

Prerequisites: Flutter 3.50 (bundles Dart 3.14), Docker (for the local backend),
and these global tools. The website still needs Dart 3.13 on `PATH` (Jaspr 0.23
does not resolve on Dart 3.14 yet); with only Flutter 3.50 installed,
`melos bootstrap` resolves the app's packages and skips the website with a note.

```bash
dart pub global activate melos
dart pub global activate jaspr_cli
brew install supabase/tap/supabase     # or: npm i -g supabase
```

Then:

```bash
melos bootstrap          # pub get for every package, incl. the Jaspr site
melos run gen            # code generation (json_serializable, drift)
melos run l10n           # AppLocalizations from app_pl.arb
melos run check          # everything CI runs: gen, l10n, format, analyze, test
melos run e2e            # Maestro flows on a running Android emulator (needs the maestro CLI)
melos run hooks          # once: pre-commit hook that blocks secrets and personal data

cd apps/mobile && flutter run --dart-define-from-file=../../.env
melos run website:serve  # http://localhost:8080, the waitlist page for now
```

Backend, locally:

```bash
supabase start                 # from the repo root: Postgres, Auth, Studio in Docker
supabase db reset              # applies migrations/ and seed.sql
cp .env.example .env           # then paste the URL and publishable key from `supabase status`
adb reverse tcp:54321 tcp:54321  # once per emulator boot, so the emulator's 127.0.0.1 is your Mac
```

`supabase/seed.sql` creates a dev account, `dev@example.com` / `password123`,
with invented clients, equipment due in every state, visit history and
appointments for today and tomorrow (the dates count from the day of the reset).
Sign in with it in the app (in VS Code, the "mobile · local" launch config).
Clear the app's data after the next reset, and whenever the same install moves
to another backend (no backend, local, staging): the local database and the
session stay with the install, so rows made on one backend can upload to the
account signed in on the next, or the first sync fails on them.

`supabase/config.toml` is committed, so there is no `supabase init` step. Staging
and production are hosted projects deployed by GitHub Actions; see
[`docs/TRD.md`](docs/TRD.md#environments-and-deployment).

`melos run --list` shows every script. The Jaspr sites keep their own lockfiles
(see the note in `pubspec.yaml`), which is why `melos bootstrap` runs their
`pub get` in a hook rather than as workspace members.

## Test coverage

Line coverage of the Flutter workspace, generated files (`*.g.dart`, `*.drift.dart`,
`lib/generated/`) excluded, measured on 2026-10-22:

| Package | Lines hit | Coverage |
|---|---:|---:|
| `apps/mobile` | 102 / 187 | 54.5% |
| `rewizyta_blocs` | 37 / 74 | 50.0% |
| `rewizyta_models` | 149 / 283 | 52.7% |
| `rewizyta_repositories` | 708 / 822 | 86.1% |
| `rewizyta_services` | 146 / 177 | 82.5% |
| `rewizyta_shared` | 4 / 32 | 12.5% |
| `rewizyta_view_models` | 29 / 50 | 58.0% |
| **Total** | **1175 / 1625** | **72.3%** |

```bash
melos run coverage       # flutter test --coverage in every package, then the table above
genhtml packages/rewizyta_services/coverage/lcov.info -o coverage/html   # browsable report (brew install lcov)
```

Only files that a test loads are counted, so a file no test imports does not pull the
number down. `rewizyta_localization` has no tests of its own. The figures above are a
snapshot: CI runs the tests but does not enforce a threshold. The Jaspr site (`dart test`),
the edge functions (`deno task check`) and the SQL (`melos run db:test`, pgTAP) have their
own suites, which are not included here.

## Contributing

Issues and pull requests are welcome. `main` is protected: every change lands through a
pull request that passes CI. See [`CONTRIBUTING.md`](CONTRIBUTING.md) for the
process and [`CLAUDE.md`](CLAUDE.md) for the rules the codebase follows (offline-first,
RLS on every table, Polish UI strings in ARB files, layers that only point down,
EU-hosted services) and the decisions that are already made. Stack: flutter_bloc +
Equatable + manual get_it in a layer-first Melos monorepo, `leancode_lint`, drift,
Supabase.

Security problems go through GitHub's private vulnerability reporting, not the issue
tracker: see [`SECURITY.md`](SECURITY.md).

## License

The code is released under the [MIT Licence](LICENSE). The *Rewizyta* name and logo
identify the hosted service and are not part of that grant; a self-hosted fork should
use its own name.
