# Rewizyta – working notes for contributors and AI assistants

Offline-first Flutter app (plus a Jaspr website and a Supabase backend) that
keeps a one-person field technician's clients, service cycles, due dates,
appointments and SMS reminders. Read `docs/PRD.md` (product requirements) for
what we are building and why, `docs/TRD.md` (technical requirements) for how,
`docs/APP_FLOW.md` for the screens and journeys, `docs/DESIGN_BRIEF.md` for how
they should look and read, `docs/BACKEND_SCHEMA.md` for the schema and
`docs/IMPLEMENTATION_PLAN.md` for what is next. Keep those documents current
when you change the thing they describe.

## Repo map

| Path | What | Toolchain |
|---|---|---|
| `apps/mobile` | The Flutter app (package `rewizyta`): bootstrap, DI container, router, pages. | Flutter 3.50 / Dart 3.14, flutter_bloc, go_router, drift_flutter, supabase_flutter |
| `packages/rewizyta_models` | Domain: Equatable entities, typed exceptions, pure rules (`nextDue`). Pure Dart; depends only on the `shared` leaf (`Optional`). | equatable |
| `packages/rewizyta_repositories` | Data: drift `AppDatabase`, tables, DTOs, repository interfaces + impls, outbox. Pure Dart. | drift, json_serializable |
| `packages/rewizyta_services` | Domain services (the only thing cubits inject), observers, sync managers, and the adapter interfaces for analytics, crash reporting, push, contacts and geocoding. Pure Dart. | uuid |
| `packages/rewizyta_blocs` | Cubits + Equatable states, error/signal side-channel mixins, `AppBlocObserver`. Re-exports flutter_bloc. | flutter_bloc, bloc_test |
| `packages/rewizyta_view_models` | What widgets render: view models, presentation enums, formatters, `LocalizedException`. | equatable, intl |
| `packages/rewizyta_widgets` | Shared UI: the app theme and every widget two or more screens use. | flutter, material_ui |
| `packages/rewizyta_localization` | `app_pl.arb` and the generated `AppLocalizations`; `context.l10n`. | gen-l10n |
| `packages/rewizyta_shared` | `DependencyProvider` (get_it wrapper), `Optional`. Leaf, pure Dart. | get_it |
| `apps/website` | The app's public website, not a web version of the app. Until launch the waitlist (sign-up form, promo code, `/potwierdz/`, `/wypisz/`, privacy); from launch the information and support pages the store listings link to (about and pricing, support, privacy policy, account deletion, terms). | Jaspr 0.23, static mode, jaspr_router, own lockfile |
| `supabase/` | Backend: `schemas/` (the database as deployed, declarative SQL per area; read this), `migrations/` (generated from it; what every database runs), `functions/` (Deno/TS edge functions), `config.toml`. | Supabase CLI |
| `tool/` | `check_layering.sh`, `format.sh` (used by the melos scripts), `check_release_manifest.py` (permissions and exported components of a built release; CI runs it), `setup_worktree.sh` (also the Orca setup hook), `qa_start.sh` / `qa_stop.sh` (the QA emulator, see "Project facts"). | bash |
| `docs/` | Design documents. | Markdown |

Melos 8 with a pub workspace at the root: the app and every `packages/rewizyta_*`
share one lockfile. The Jaspr site is **not** a workspace member (jaspr_builder
pins an older `analyzer` than drift_dev needs); it is driven through the
`sites:*` melos scripts. Don't try to add it to `workspace:` again. The same
pin keeps the site on Dart 3.13 (CI uses 3.13.2): on Dart 3.14, the one Flutter
3.50 bundles, its dependencies do not resolve (jaspr_builder 0.23 needs analyzer
12, build_web_compilers for Dart 3.14 needs 13), so `sites:get` and
`sites:test`, and with them `melos run check`, fail at version solving until
the site moves to a Jaspr whose builder is on analyzer 13 (0.24, in beta since
2026-10). `melos bootstrap` runs its `sites:get` hook only on Dart 3.13 and
otherwise prints a skip line, so it succeeds; a site that has never been resolved
needs a one-off `dart pub get --enforce-lockfile` in `apps/website` with a Dart
3.13 SDK. The app and the packages are unaffected.

## Commands

```bash
bash tool/setup_worktree.sh  # fresh git worktree: copy .env* and docs/private/ from the main checkout, bootstrap, gen, l10n (Orca runs it, orca.yaml)
melos bootstrap        # pub get everywhere (sites via the post-bootstrap hook)
melos run gen          # build_runner (json_serializable, drift, go_router_builder) where needed
melos run l10n         # regenerate AppLocalizations from app_pl.arb
melos run analyze      # dart analyze --fatal-infos, every package
melos run layering     # grep-based import-direction audit (tool/check_layering.sh)
melos run secrets      # gitleaks + PII greps over the tree (tool/check_secrets.sh); CI runs it on the history too
melos run hooks        # once per clone: pre-commit hook that runs the secrets scan on staged files
melos run test         # flutter test in every package with test/, the integration tag excluded
melos run e2e          # Maestro flows on a running Android emulator (brew install mobile-dev-inc/tap/maestro)
melos run coverage     # the same with --coverage, then line coverage per package (tool/coverage.sh)
melos run functions:check  # edge functions: deno fmt, lint, check, test (needs Deno 2)
melos run db:test      # pgTAP tests in supabase/tests against the local database
melos run test:integration  # sync round trip, sign-up and password reset vs the local stack (supabase start, db reset first)
melos run check        # gen + l10n + format + analyze + test, app and sites
melos run --list       # everything else (serve a site, build the sites, ...)
supabase start / db reset / functions serve     # from the repo root (the CLI finds supabase/)
```

Generated files (`*.g.dart`, `*.drift.dart`, `lib/generated/`) are git-ignored.
Run `melos run gen && melos run l10n` after pulling. The order gen → l10n →
format → analyze matters; `melos run check` does it right.

## Project facts

- Base branch: main
- Verify: `flutter pub get && melos run gen && melos run l10n && melos run format && melos run analyze && melos run layering && melos run test`
- QA start: `bash tool/qa_start.sh` (Android emulator, debug build without `.env`, no backend) or `bash tool/qa_start.sh --supabase` (the same against the local stack, to sign in with the account from `supabase/seed.sql`; needs Docker, `supabase start` and `supabase db reset`); `--analytics` after `--supabase` adds a fake PostHog key and a host where nothing listens, so the first run asks about analytics and no event is sent; all of them print the device id, `emulator-5580`, as their last line and need the generated code, so run Verify first
- QA stop: `bash tool/qa_stop.sh`
- QA driver: Maestro
- QA reports: `docs/qa/runs/issue-<N>/`
- E2E: Maestro — `MAESTRO_CLI_NO_ANALYTICS=1 maestro --device emulator-5580 test apps/mobile/.maestro/<file>.yaml` (rebuild and install first: `cd apps/mobile && flutter build apk --debug && flutter install --debug -d emulator-5580`)
- E2E dir: `apps/mobile/.maestro/`
- Design: none
- Never: `.env`, `.env.staging`, `.env.production`, hosted Supabase, deploys

## Hard rules

1. **The UI never waits on the network.** Cubits subscribe to drift streams
   through services. Every write goes to the local database and an `outbox`
   row in the same transaction; `SyncService` pushes the outbox and pulls
   changes later. If a feature "needs" a network call to render, redesign it.
2. **IDs are UUIDs generated on the phone.** Records must be creatable offline.
3. **`next_due_at` is derived, never authored.** It is `last_visit_at` plus the
   service type's cycle (`nextDue` in `rewizyta_models`). The column on
   `equipment` is a cache recomputed whenever a visit, a visit item, an
   equipment row or a cycle changes. See `docs/BACKEND_SCHEMA.md`, "Due dates".
4. **Every remote table has RLS enabled and forced, with a policy on `user_id = auth.uid()`,
   in the same migration that creates it.** Schema changes are migrations under
   `supabase/migrations/`; never edit the database by hand.
5. **Secrets never enter the repo.** Supabase URL and publishable key and the
   PostHog key come from `--dart-define-from-file=.env`; gateway tokens
   live in Supabase function secrets. `.env.example` documents the keys. An
   empty key means the no-op adapter, so the app always builds. The repo is
   public: no hosted project refs or hostnames (use `<ref>.supabase.co`), no real
   client data in seeds, fixtures or docs (the one fixture number is
   `+48 601 234 567`), no prices, margin sheets or competitor research in `docs/`; those go in
   the git-ignored `docs/private/` (see `docs/private/BUSINESS.md` locally).
   `melos run secrets` and the CI `secrets` job scan for the mechanical part;
   `/publish-review` (the `publish-reviewer` agent in `.claude/agents/`) reads
   the docs for the rest. Run it before making anything public.
6. **SMS and e-mail are sent by the server, never by the phone or the browser.**
   The app only writes `reminders` rows; edge functions render, send and
   record delivery through gateway adapters. The one hand-off: the client
   card's SMS sheet prefills the phone's own messaging app, and the user
   sends it from their number themselves.
7. **Polish is the product language.** User-facing strings go in
   `packages/rewizyta_localization/lib/l10n/app_pl.arb` and are read through
   `context.l10n`. No hardcoded UI strings. Code, comments, commit messages
   and docs are in English.
8. **Money is an integer in grosze; phone numbers are E.164 (`+48…`);
   timestamps are ISO-8601 UTC text; dates are `YYYY-MM-DD`.** Locally and remotely.
9. **Soft delete.** Rows get `deleted_at`, so deletions sync like any other
   change. Nothing is physically deleted on the server except by the nightly
   `purge_deleted()` (a row 30 days after the server received its deletion, a reminder 12 months
   after its `send_at`, each leaving a tombstone) and by account deletion.
10. **Layers point down, never up.** `app → blocs → services → repositories →
    models`; `view_models` beside `blocs`; `widgets` sits under the app, over
    `view_models`, and never reaches `blocs`; `shared` and `localization` are
    leaves. A cubit never imports a repository; only `dependencies.dart` in
    the app may. `melos run layering` fails otherwise.
11. **EU first.** Every hosted service we add must offer EU data residency or
    be self-hostable in the EU. A service that nothing people enter reaches may
    be elsewhere: Cloudflare serves the static site and sees only request
    metadata such as IP addresses (disclosed on `/prywatnosc/`), while the forms
    post straight to Supabase. See `docs/TRD.md`, "EU stance".
12. **A migration must keep working for the previous app release.** Phones are
    offline-first and can run last month's build; the server cannot wait for
    them. Expand, then contract: add columns with defaults, add tables, add
    function parameters with fallbacks; rename or drop only in a later release,
    after the old build is gone. Edge functions accept the previous payload shape.

## Conventions – the Flutter side

- **Layer-first Melos monorepo**, the Bodyspace / Catalyst Voices layout. Each
  package has `lib/<name>.dart` (the only public file) and `lib/src/<feature>/`.
  Read one vertical slice before adding to it: `Client` → `ClientDto` +
  `ClientsRepository` → `ClientsService` → `ClientsCubit` →
  `ClientListItemViewModel` → `ClientsPage`.
- **State: flutter_bloc, Cubit by default.** `Bloc` only when events need
  transformers (debounce, drop-while-busy). States are `final class … with
  Equatable`: a single class with `copyWith` when the UI needs several facts at
  once, a `sealed` hierarchy when states are mutually exclusive. `Optional<T>`
  from `rewizyta_shared` clears nullable fields in `copyWith`, in states and
  domain models alike (`deletedAt: const Optional.empty()` restores a
  soft-deleted row). Screen states of which only one can be true at a time are
  one enum or a sealed state, never several booleans. Cubits are plain
  `class` (not `final`) so widget tests can mock them.
- **No code generation for models or state.** Equatable + primary
  constructors + hand-written `copyWith`; no freezed. Codegen is limited to DTOs (json_serializable),
  drift, routes (go_router_builder) and l10n.
- **Errors and effects leave cubits through side-channels**, never through a
  dead error state: `emitError(LocalizedException.create(e))` and
  `emitSignal(...)`; pages consume them with `ErrorHandlerStateMixin` /
  `SignalHandlerStateMixin` from `apps/mobile/lib/common/handlers/`. Field
  validation is state (an enum on the state, localized in `view_models`). A failed read never
  shows the text of an empty list. A sheet or page that closes itself after an
  `await` or on a late signal does it with `context.popIfCurrent(result)`
  (`apps/mobile/lib/common/pop_if_current.dart`), which pops only while its
  route is current, or it pops the page under it.
- **A translated sentence is one ARB message.** Code never joins a translated
  text with other words, a number or a date (interpolation, `+`, `join`): each
  language orders its parts and picks its plural forms itself. Pass the values
  as placeholders, keep the plural inside the message, and write one message
  per variant. A symbol next to one whole text (the back arrow) and a list of
  independent items (town and services) may be joined in code.
- **An error message says what did not work and what to do next**, never that
  the app does not know what happened.
- **Every error a service or repository throws is typed**: an
  `XNotFoundException(id)` or `XValidationException(XValidationError.…)` in
  `rewizyta_models` (see `client_exceptions.dart`), never a bare `StateError`,
  `ArgumentError` or `Exception('…')`, so any of them can get a Polish message
  in `LocalizedException.create` the day a screen shows it.
- **Guard every async boundary**: `if (isClosed) return;` after each `await`.
  Streams go through `SubscriptionManagerMixin`, which cancels them in `close()`.
  A write that belongs to an account reads the user id once, before the first
  `await`, and checks inside its transaction that the session is still that
  user's.
- **Map domain → view model before emitting.** Widgets never see a domain model.
  A view model earns its place with real transforms (formatting, derived flags)
  or 2+ domain models; otherwise pass parameters. Sorting, filtering,
  removing duplicates and derived flags that turn domain models into rows belong
  in the view model's factory; the cubit loads, calls it and emits.
- **Services are the only tier cubits inject.** Repositories are API/DB-only
  and do the mapping: DTO ↔ model on the DTO (`fromDomain` / `toDomain`), drift
  row ↔ model as extensions in `<entity>_row_mapping.dart` (`row.toDomain()`,
  `model.toCompanion()`) that every query on the table shares, never as private
  methods of one repository. Caching, orchestration and validation live in
  services. A service that writes through several repositories wraps the calls
  in `TransactionRunner.run`, so the rows, derived caches and outbox entries
  commit together; drift is never imported above the repositories
  (`melos run layering` checks it). A
  change to a synced row gets an `updated_at` later than the row's own, even
  when the phone's clock is behind, because `sync_push` applies only a strictly
  newer one (`stamp_after.dart` shows the pattern). Interfaces are `abstract interface class X`, implementations
  `final class XImpl implements X` in the same folder; barrels export both
  (the DI container needs the impl).
- **DI is manual get_it** behind `DependencyProvider`; the one container is
  `apps/mobile/lib/app/dependency/dependencies.dart`, registered bottom-up in
  tiers (config → databases → observers → network → repositories → sync
  managers → reporting → services → blocs). Register against the interface;
  add `dispose:` to anything owning a stream, a DB handle or a cubit. Pages
  resolve cubits only inside `BlocProvider(create: …)`; nothing deeper in the
  tree touches the locator. Per-page cubits are factories, app-wide ones lazy
  singletons.
- **Page pattern:** `pages/<feature>/<feature>_page.dart` holds `XPage`
  (stateless, provides the cubit) and `XView` (`@visibleForTesting`, mixes in
  the handlers, builds the `Scaffold`) and nothing else. Every widget that
  reads the cubit is its own file under `pages/<feature>/widgets/`: a public
  widget holding the one `BlocSelector` / `context.select`, and a private `_X`
  that renders from parameters and never sees the cubit (Catalyst Voices'
  ADR 0010); a trivial widget of two children or fewer may skip the split.
  A page file past about 300 lines, or a widget file past about 150, is
  split. A widget two screens use moves to `packages/rewizyta_widgets` the
  day the second caller appears: widgets there take view models and callbacks
  and never import a cubit, a service or a repository. Widget tests pump
  `XView` with a `MockCubit` through `test/helpers/pump_app.dart`; they are
  the contract a refactor keeps.
- **Dialogs:** a dialog uses `AppDialog` from `rewizyta_widgets`, never a bare
  `AlertDialog`.
- **Wrapped behaviour is a widget:** behaviour put around a screen or the whole
  app (a gesture, a listener, a focus rule) is a small named widget in its own
  file, not an inline tree in a `builder`.
- **Rebuild scope:** `BlocProvider` high, builders low. The `Scaffold`, app
  bar and bottom bar are never inside a builder; no `context.watch` and no
  bare `BlocBuilder` above a leaf (`BlocBuilder(buildWhen:)` when a widget
  really renders most of the state). Select a scalar, an Equatable view model
  or a record of two to four of those; never a list the state builds per emit
  (`TodayState.days`) or a getter that builds one (`visibleItems`,
  `serviceTypesFor`): select the item with `days.elementAtOrNull(index)`,
  never `days[index]` (a selector runs against the new state for every
  mounted widget before any parent rebuilds, so a shorter list throws), or
  select the fields the getter reads. `context.read` only in callbacks and
  for a text field's one-time `initialValue`, which a version key resets. In
  a form every field selects its own error or flag and the submit button its
  own `canSave`, so a keystroke never rebuilds the form. View chrome (the
  Dzień / Tydzień toggle) is state of a stateful leaf under the body, never
  of the view that owns the `Scaffold`. A widget passed down as a `child` is
  built once by its owner.
- **Lists are lazy:** `ListView.builder` / `.separated` or slivers for any
  list that grows (clients, due rows, a visit history), rows keyed
  `ValueKey(id)`; a horizontal strip of chips is the package's `ChipStrip`.
  Never a `SingleChildScrollView` with a `Row` or `Column` of items: it lays
  out all of them. `ListView(children: [for …])` constructs every row widget
  up front and builds them lazily, so it is for a fixed handful only. A
  `SingleChildScrollView` is only for a form that must scroll under the
  keyboard. A row takes its view model and callbacks, never the state.
  `const` constructors and literals everywhere; no `Widget _buildX()`
  methods. See `docs/plan/2026-12-08-refactor-pages-rebuild-scope-plan.md`
  for the refactor that brings the existing pages here.
- **Gaps:** equal gaps in a `Column` or `Row` use `spacing`, not `SizedBox` children.
- **go_router** with typed routes (`go_router_builder`), the Bodyspace /
  Catalyst Voices layout under `apps/mobile/lib/router/`: one
  `routes/routing/<feature>_route.dart` per feature (its `GoRouteData` classes),
  `routes/routing/routes.dart` spreading each file's `$appRoutes` once, and
  `app_router_factory.dart` building the `GoRouter`, called from `bootstrap`.
  Screens navigate with `ClientDetailRoute(id: id).push<bool>(context)`, never a
  path string.
- **Theming** (`packages/rewizyta_widgets/lib/src/theme/`): Material 3 from a seed colour, semantic colours (overdue, due
  soon, booked) in the `AppColors` `ThemeExtension`, `AppSpacing` constants.
  No `Colors.*` literals in widgets; read `context.appColors` / `context.colorScheme`.
- **Lints: `leancode_lint`** (LeanCode, Warsaw) through the root
  `analysis_options.yaml`, which every package includes. `dart analyze
  --fatal-infos` must pass. We track the latest Dart syntax: **primary
  constructors and declaring parameters everywhere** (`final class const
  Client({required final String id, …}) with Equatable`, `class XCubit(final
  XService _service) extends Cubit<XState> { this : super(const XState()); }`,
  `class MockX() extends Mock implements X;`). `dart fix --apply` migrates
  old-style code. Formatter: page width 100, `trailing_commas: preserve`.
- **Tests**: `test` for pure-Dart packages, `flutter_test` + `bloc_test` +
  `mocktail` above. Repositories run against `NativeDatabase.memory()`. Every
  service method, every cubit and every page gets a test; a
  single-subscription `StreamController` in a test must be `broadcast()` or
  its `close()` hangs the tearDown.
  A journey from `docs/APP_FLOW.md` gets a Maestro flow in
  `apps/mobile/.maestro/` (CI: `.github/workflows/e2e.yml`). Flows start from
  an empty database (`clearState`), type ASCII only, and match a form field by
  its label, a list tile by its first line (`"(?s)Name.*"`): merged semantics
  is what Maestro reads, so a missing label is a missing selector.
- **Third-party SDKs sit behind adapters** in `rewizyta_services`
  (`AnalyticsService`, `ReportingService`, `PushNotificationsService`,
  `ContactsService`, `GeocodingService`) with a no-op implementation each.
  Vendor implementations (PostHog EU, FCM, flutter_contacts, the
  platform geocoder through `geocoding`) live in
  `apps/mobile/lib/app/integrations/` and are chosen in
  `_registerReporting()` from `AppConfig`. Nothing else knows the vendor.

## Conventions – website (apps/website)

- One site: the waitlist until launch, then the app's information and support
  site that the Play and App Store listings link to (support URL, privacy policy
  URL, Play's account-deletion URL). It is never a web version of the app; the
  app is phone-only. Launch swaps the home page; `/potwierdz/`, `/wypisz/` and
  `/prywatnosc/` stay, because every mail already sent links to them (decided
  2026-09-29; there is no `apps/waitlist`).
- Same approach as the author's `portfolio_rs`: Jaspr **static** mode, every
  route pre-rendered to HTML at build time, no Dart shipped to the browser unless a
  component really needs interactivity (the sign-up form and the confirm and
  unsubscribe buttons are the only `@client` components).
- Polish first, English second, each language on its own path (`/`, `/en/`).
  Until launch the site is Polish only.
- Styling through Jaspr `@css` rules and a small `styles.css`; self-hosted fonts;
  no third-party scripts, no cookies, no analytics that need a consent banner.
- Hosting is static on Cloudflare Workers (assets only, `apps/website/wrangler.jsonc`,
  headers in `web/_headers`) at `rewizyta.rsapps.org`, staging at
  `staging.rewizyta.rsapps.org`, deployed by `.github/workflows/deploy-website.yml`
  on the same triggers as the backend. The waitlist form posts to a Supabase edge
  function that inserts into `waitlist_signups`, sends a double-opt-in e-mail
  and returns the promo code.

## Conventions – backend (supabase/)

- `schemas/` is the database as deployed, declarative: `_globals/` plus one
  folder per area, split into `<area>_tables|functions|triggers|security|indexes|cron.sql`.
  Change the schema there, then `supabase db schema declarative sync --no-apply
  --name <what>` writes `migrations/YYYYMMDDHHMMSS_<what>.sql` (never type the
  timestamp). Read it, drop noise, hand-write the data statements `schemas/` may
  not hold (seed rows, backfills), and commit both together; CI fails when they
  drift. Not `supabase db diff`: with pg-delta on it ignores `schemas/`. Remote
  databases only ever run `migrations/`, one file per change, so a table and its
  RLS, policies, indexes and triggers ship in one migration.
- Edge functions in TypeScript, one folder per function, shared code under
  `functions/_shared/`. Each function is `index.ts` (reads env, wires the real
  dependencies, `Deno.serve`) plus `handler.ts` (`createXHandler(deps)`) tested
  with fakes in `handler_test.ts`; nothing in a handler reads `Deno.env`. SQL
  behaviour (RLS, grants, functions) is tested with pgTAP under `supabase/tests/`.
  Public functions set `verify_jwt = false` in `config.toml` and do their own
  origin and input checks, plus a rate limit wherever a call can send mail or
  cost money (`waitlist-signup`). Token-only endpoints (`waitlist-confirm`,
  `waitlist-unsubscribe`) have none: the tokens are unguessable, and an
  opt-out from a mail provider must never be throttled; neither has
  `sms-webhook`, which checks only the secret in its path. Functions a user calls
  with their own session (`export-account`, `delete-account`, `redeem-promo`) keep
  `verify_jwt = true` and still verify the caller themselves with
  `signedInUser` from `_shared/auth.ts` (`getClaims`, then role, `sub` and
  `is_anonymous`), taking the user id only from that token: the gateway also
  lets the legacy anon and service-role keys through, and a self-hosted stack
  with `FUNCTIONS_VERIFY_JWT=false` checks nothing. Gateways (SMS, e-mail, push) are behind small adapter
  interfaces selected by `SMS_PROVIDER` / `EMAIL_PROVIDER` / `PUSH_PROVIDER`
  secrets, each with a console stub and a shared contract test. Interfaces
  expose only what every vendor offers, so switching to a cheaper vendor is
  one class plus a secret. Start free: Brevo, SMSAPI pay-as-you-go, FCM.
- Scheduled work uses `pg_cron` calling the edge function over HTTP; the schedule
  is documented in `docs/TRD.md`.
- Everything must run locally with `supabase start`; a self-hoster must never
  need a vendor account beyond Supabase, an SMS gateway and an SMTP provider.
- The Supabase project lives in an EU region (Frankfurt). Staging and, for now,
  production are on the free tier, kept awake by
  `.github/workflows/supabase-keepalive.yml`; production moves to Pro or
  self-hosted before reminders ship (a paused project stops reminders).
- Three targets, one set of migrations: **local** (`supabase start` from the
  repo root), **staging** (hosted, free tier, deployed by
  `.github/workflows/deploy-supabase.yml` on every merge to `main` that touches
  `supabase/`) and **production** (hosted, free tier until reminders ship, deployed by the same
  workflow, started by hand from `main`, after approval on the `production` GitHub environment).
  A release goes backend, website, app.
  The access token, project ref and database password live as secrets on the
  GitHub environments; function secrets are set per project by hand. The app
  picks its backend with `.env`, `.env.staging` or `.env.production`, all
  git-ignored. See `docs/TRD.md`, "Environments and deployment".
  The app is released by starting `codemagic.yaml`'s workflow by hand from
  `main`; its fastlane lanes take the release keys from Infisical (EU).

## Claude Code setup (.claude/)

`.claude/settings.json`, `.claude/agents/`, `.claude/commands/` and
`.claude/skills/` are tracked;
everything else under `.claude/` is per-machine and ignored.

- **Hooks** (`tool/claude_hook.sh`): every edited `.dart` file is formatted on
  the spot; when a turn ends, the packages edited in it go through `dart analyze
  --fatal-infos` and `tool/check_layering.sh`, and the findings come back to the
  assistant once; packages that still fail are checked again at the end of the
  next turn. Analysis waits for the end of the turn because a single-file
  analyze takes about 20 s. The hook skips generated files, only formats
  `apps/website` (it does not resolve on Dart 3.14) and does not analyze before
  the first `pub get`. It does not run tests: run the tests of what you changed
  before calling it done.
- **Skills, when they disagree with this file, lose.** The matching ones are the
  `flutter-*` skills (clean architecture, state management, DI, drift,
  navigation, testing) and the Supabase plugin's `supabase` and
  `supabase-postgres-best-practices`: load the latter before touching a
  migration, an RLS policy or a pgTAP test. The Very Good Ventures skills assume
  `RepositoryProvider`, four layers without a services tier and
  `very_good_analysis`; here it is get_it, a services tier and `leancode_lint`,
  so take their Bloc and testing advice and ignore their wiring and layout.
- **The Supabase plugin's hosted MCP server is denied** in the project settings:
  it can run SQL against hosted projects, and schema changes are migrations
  (hard rule 4). Use the Supabase CLI against the local stack instead.
- **Project skills** (`.claude/skills/`): `maestro-flows` holds the conventions of
  `apps/mobile/.maestro`; the `jaspr-*` skills are the ones Jaspr ships, copied
  from the `jaspr-v0.23.5` tag because the site pins that version. Replace them
  from the matching tag when the site moves to a newer Jaspr; do not edit them.
- `/publish-review` runs the `publish-reviewer` agent (hard rule 5).

## Ponytail in this repo

The ponytail plugin (a YAGNI ruleset for AI assistants) is on. Its ladder applies
*inside* the architecture above, not to it: the layers, the `X` / `XImpl`
interface pairs, the per-feature file split, DI registration and "every service
method, cubit and page gets a test" are required, not speculative. Apply YAGNI to
features, fields, options and helpers. Don't add `ponytail:` comments; use a plain
comment that names the limit.

## Decisions already made (don't relitigate without a reason)

- Supabase over Firebase: SQL schema, RLS and Docker-based local setup fit an
  open-source, self-hosted backend better. EU region; self-host on Hetzner is
  the fully-EU option.
- flutter_bloc + Equatable + manual get_it, layer-first packages (2026-09-28,
  replaced Riverpod + freezed + feature-first). Reason: same conventions as the
  author's other apps, no codegen for state.
- leancode_lint over very_good_analysis: equally strict, Polish/EU, ships as an
  analyzer plugin so no custom_lint/melos conflict.
- Android first. The caller card on incoming calls is Android-only; iOS gets the
  same app without it (CallKit caller-ID at most).
- Last-write-wins on `updated_at` for sync conflicts. One user per account for now.
- Reminders are materialised and sent by a daily server job, not by the phone.
- Route ordering for a day is nearest-neighbour on straight-line distance, on the phone.
- Melos + pub workspace for the Flutter side; Jaspr sites keep separate lockfiles.
- Error reports and analytics: PostHog EU cloud (2026-12-29 for error reports:
  one vendor, one key, one privacy-policy entry). Push: FCM behind the adapter (no EU alternative reaches
  Android reliably). E-mail: Brevo (free plan) now, Scaleway TEM at volume.
- The site: Cloudflare Workers static assets, DNS at Cloudflare for
  `rsapps.org` (2026-09-30). US, but form data never reaches it (it sees request
  metadata only), the free plan has no traffic cap, and the DNS was there already. Firebase Hosting was rejected (a
  daily transfer cap on the free plan); Bunny.net (about $1/month) is the
  fully-EU fallback.
- Trades and service types are per-user rows seeded from a Dart default
  catalogue, not global tables (works offline, fully editable, self-hoster can
  change the defaults in code).
- MIT licence.
- MVP scope (2026-12-02): first-run onboarding, the Android caller card,
  per-user column encryption (Vault, plus SQLCipher on the phone) and a
  security audit before launch (M10) are in the MVP; billing stays V1.
- Trunk-based git: `main` is the only long-lived branch, protected by a ruleset
  (PR required, five CI checks, squash-only, linear history). Releases start by
  hand from `main` (backend, website, app); no `develop` or `release/*`
  branches. Hotfixes are ordinary PRs.
- Secrets: the app's release keys are in Infisical (EU cloud, 2026-12-30); deploy
  secrets stay in GitHub environments and Supabase function secrets; `.env` files
  (git-ignored) are for development. Doppler was rejected (US-only hosting), and
  a self-hoster needs no secrets manager.
- CodeRabbit reviews every PR (`.coderabbit.yaml`, reads `CLAUDE.md`). It is
  free for the public repo and only sees code that is public anyway; it is not a
  required check and does not replace CI.
