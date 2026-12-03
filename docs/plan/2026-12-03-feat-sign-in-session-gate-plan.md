---
title: "feat(app): sign in with e-mail and password behind a session gate"
type: feat
date: 2026-12-03
---

## feat(app): sign in with e-mail and password behind a session gate - Standard

## Overview

M5 item "Auth (email + password or magic link), custom SMTP, profile"
(`docs/IMPLEMENTATION_PLAN.md`, M5), narrowed to the app's first slice:

- **Logowanie** (`/sign-in`): sign in, create an account, reset the password.
  Confirmation and reset use the 6-digit code from the mail, typed into the
  app (`verifyOTP`). No magic link, no deep links.
- **The gate.** With a backend (`AppConfig.hasSupabase`), no persisted session
  means Logowanie; a session means the app. Without a backend there is no gate
  and the app opens on Dziś, as today.
- **Auth mail.** Polish confirmation and recovery templates showing
  `{{ .Token }}`, wired in `supabase/config.toml` for the local stack. Hosted
  SMTP (Brevo) and templates are dashboard settings: human steps.

Out of scope (other slices): `SyncApi`, `SyncService`, `SyncStatusObserver`,
the `profiles` table, restore, `devices`, onboarding and the "session, no
profile" gate, sign-out and Settings, anything in `supabase/schemas` or
`supabase/migrations`.

## Problem Statement / Motivation

M5 puts the technician's data on the server, and every synced row is keyed by
`auth.uid()`. Nothing in the app knows a user yet: `bootstrap` initialises
Supabase when configured but nothing signs in, and the router has no gate
(`app_router_factory.dart` leaves a note for it). Sync, restore and deletion
all need a session to exist first.

## Proposed Solution

Follow the adapter slices (contacts, geocoding) and the tier comments in
`apps/mobile/lib/app/dependency/dependencies.dart`.

### 1. Models (`rewizyta_models`)

- `src/auth/user_session.dart`: `final class const UserSession({required final
  String userId}) with Equatable`. The user id only: the gate needs presence,
  sync and profiles need the id; nothing reads the e-mail yet.
- `src/auth/auth_rules.dart`: the rules the service enforces and the form
  mirrors: `const minPasswordLength = 8;` and `const codeLength = 6;` (kept in
  step with `minimum_password_length` and `otp_length` in
  `supabase/config.toml` and the hosted projects, D-06), `bool
  isEmailAddress(String)` (`x@y.z` shape), `String codeDigits(String)` (the
  digits only, so a pasted "123 456" works).
- `src/auth/auth_exceptions.dart`:
  - `final class const AuthFailedException(final AuthFailure failure) implements Exception`.
  - `enum AuthFailure { invalidCredentials, emailNotConfirmed, emailTaken,
    invalidEmail, weakPassword, invalidCode, resetIncomplete, rateLimited,
    offline, unknown }` (D-07, D-12). `offline` reads "Wymaga internetu."; a
    general offline exception waits for a second caller (export, deletion).
- Exported from the barrel.

### 2. Services (`rewizyta_services/lib/src/auth/`)

```dart
/// The auth server behind the app. The Supabase implementation lives in
/// apps/mobile/lib/app/integrations/; NoopAuthApi stands in without a backend.
abstract interface class AuthApi() {
  /// The session persisted on the phone, or null. Never a network call.
  UserSession? get currentSession;

  /// Every session change. A failed refresh (offline, 5xx) keeps the session;
  /// only a definitive sign-out from the server emits null.
  Stream<UserSession?> watchSession();

  Future<void> signIn({required String email, required String password});

  /// Creates the account; the server mails the 6-digit code. Throws
  /// AuthFailure.emailTaken for an existing confirmed account.
  Future<void> signUp({required String email, required String password});
  Future<void> confirmSignUp({required String email, required String code});
  Future<void> resendSignUpCode(String email);
  Future<void> sendPasswordResetCode(String email);

  /// Checks [code] and saves [newPassword]. If the code checks out but the
  /// password is not saved, signs out locally and throws
  /// AuthFailure.resetIncomplete: the code is spent.
  Future<void> resetPassword({required String email, required String code, required String newPassword});
}
```

Every method throws `AuthFailedException`; other errors are programming
errors and propagate.

- `noop_auth_api.dart`: `NoopAuthApi`: no session, an empty stream, methods
  that complete. Unreachable without a backend, because the router has no gate.
- `user_session_observer.dart` + `user_session_observer_impl.dart` (tier 2):
  `UserSession? session` (getter and setter; the setter ignores an equal
  value, so a token refresh is not a change), `Stream<UserSession?>
  watchSession()` that replays the current value and then every change
  (`Stream.multi`, the `flutter-feature-workflow` observer template),
  `Future<void> dispose()`. AuthService writes it; later services (sync,
  restore) read it.
- `auth_service.dart` + `auth_service_impl.dart` (tier 7):
  - `void init()`: seeds the observer from `api.currentSession`, then mirrors
    `api.watchSession()` into it. Called once from `bootstrap`.
  - `UserSession? get session`, `Stream<UserSession?> watchSession()`: from
    the observer.
  - `signIn`, `signUp`, `confirmSignUp`, `resendSignUpCode`,
    `sendPasswordResetCode`, `resetPassword`: trim and lower-case the e-mail,
    keep the code's digits, validate with `auth_rules.dart` (throwing
    `invalidEmail`, `weakPassword` for a new password, `invalidCode`), then
    delegate. Sign-in never checks the length, so older accounts still sign in.
  - `signIn` on `emailNotConfirmed` resends the sign-up code, ignores a failed
    resend (the first code may still be valid) and rethrows (D-10).
  - `resetPassword` holds the mirror while the API call runs, so the recovery
    session that `verifyOTP` creates never reaches the observer, then sets the
    observer from `api.currentSession` (D-05). The gate opens only when the
    password is saved.
  - `Future<void> dispose()`: cancels the mirror.

### 3. The Supabase adapter (`apps/mobile/lib/app/integrations/supabase_auth_api.dart`)

`SupabaseAuthApi(GoTrueClient auth) implements AuthApi`, read against
gotrue 2.27.3 / supabase_flutter 2.18.3 (the resolved versions):

- `currentSession`: `auth.currentSession` mapped to `UserSession(userId:
  user.id)`. `Supabase.initialize` restores it from local storage through
  `setInitialSession` without a network call, even when the access token has
  expired; `recoverSession` (the refresh) is not awaited.
- `watchSession()`: `auth.onAuthStateChange` mapped to the session, with
  errors dropped (`handleError`): an
  offline or 5xx refresh is reported as a stream error and keeps the session;
  only `signedOut` (an invalid refresh token, a deleted user) carries null.
- `signIn`: `signInWithPassword`.
- `signUp`: `signUp(email, password)`. With confirmations on, an existing
  confirmed address returns a user with no identities and no error: that is
  `emailTaken`. With confirmations off the call returns a session and the
  gate opens.
- `confirmSignUp`: `verifyOTP(email, token, type: OtpType.email)`.
- `resendSignUpCode`: `resend(email, type: OtpType.signup)`.
- `sendPasswordResetCode`: `resetPasswordForEmail(email)`.
- `resetPassword`: `verifyOTP(type: OtpType.recovery)`, then
  `updateUser(UserAttributes(password:))`. `same_password` counts as success
  (the password already is what the user typed). Any other update failure:
  `signOut(scope: SignOutScope.local)` (its server call may fail offline; the
  local session is gone before it) and throw `resetIncomplete`. Accepted
  limit: if the app dies between the two calls, supabase_flutter has already
  persisted the recovery session and the next start opens Dziś with the old
  password; the window is one round trip and the user has proved they own
  the inbox.
- Every call goes through `@visibleForTesting Object authError(Object error)`:

| GoTrue | Typed |
|---|---|
| `AuthWeakPasswordException`, code `weak_password` | `weakPassword` |
| `AuthRetryableFetchException` without a status (no response) | `offline` |
| `invalid_credentials` | `invalidCredentials` |
| `email_not_confirmed` | `emailNotConfirmed` |
| `user_already_exists`, `email_exists` | `emailTaken` |
| `email_address_invalid`, `validation_failed` | `invalidEmail` |
| `otp_expired` | `invalidCode` |
| `over_request_rate_limit`, `over_email_send_rate_limit` | `rateLimited` |
| any other `AuthException` (5xx, unknown code) | `unknown` |
| anything else | rethrown as is |

### 4. Blocs (`rewizyta_blocs`)

- `src/session/session_cubit.dart` + `session_state.dart`:
  `SessionState({bool isSignedIn = false})`. `SessionCubit(AuthService)`
  starts from `authService.session != null` (synchronous, so the first
  redirect is right and there is no splash) and `init()` subscribes to
  `watchSession()`. App-wide lazy singleton with a dispose hook.
- `src/sign_in/sign_in_cubit.dart` + `sign_in_state.dart`:
  - `enum SignInStep { signIn, signUp, confirmSignUp, requestReset, resetPassword }` (D-08).
  - `SignInState({step, email, password, code, isBusy})` with getters that
    reuse `auth_rules.dart`: `isEmailValid`, `isPasswordValid`, `isCodeValid`,
    `canSubmit` per step (sign in needs only a non-empty password).
    `toString` leaves out the password and the code: `AppBlocObserver` logs
    every state change in debug builds.
  - `update({email, password, code})`, `goTo(SignInStep)` (clears the code;
    clears the password when entering the reset flow), `submit()`,
    `resendCode()` (confirm step: `resendSignUpCode`; reset step:
    `sendPasswordResetCode`).
  - `submit()` by step: sign in (`emailNotConfirmed` → confirm step, no
    toast), sign up → confirm step, confirm, request reset → reset step with
    an empty password, reset (`resetIncomplete` → request-reset step with the
    e-mail kept, plus the error). Success on sign in, confirm and reset needs
    no state: the gate leaves the page. `isBusy` around each call, `isClosed`
    after each await, errors through `emitError(LocalizedException.create(e))`.
  - `enum SignInSignal { codeSent }`: toast "Wysłaliśmy nowy kod." after a
    successful `resendCode()`.

### 5. View models and l10n

- `LocalizedException.create`: `AuthFailedException` → `LocalizedAuthFailedException(failure)`
  (one class, a `switch` over the enum for the message; `offline` →
  "Wymaga internetu.").
- `app_pl.arb`: the Logowanie copy (D-09) under `signIn…` keys and the errors
  under `errorAuth…` / `errorOffline`, each with a description.

### 6. App

- `router/routes/routing/sign_in_route.dart`: `@TypedGoRoute<SignInRoute>(path:
  '/sign-in')`, outside the shell (no tab bar); spread in `routes.dart`.
- `router/app_router_factory.dart`: `create({String? initialLocation,
  SessionCubit? session})`. With a session cubit: `refreshListenable` is a
  small `ChangeNotifier` over `session.stream`, and `redirect` sends a
  signed-out user anywhere but `/sign-in` to `/sign-in`, and a signed-in user
  on `/sign-in` to `Routes.initialLocation`. Without one: no redirect, the
  existing tests unchanged (D-04).
- `pages/sign_in/sign_in_page.dart`: `SignInPage` (provides `SignInCubit`) +
  `@visibleForTesting SignInView` with `ErrorHandlerStateMixin` and
  `SignalHandlerStateMixin`. One column per step inside a
  `KeyedSubtree(ValueKey(step))` so fields rebuild with the step, each with
  `initialValue` from the state (the e-mail survives a step change); `LabeledField`
  labels; `AutofillGroup` with `email`, `password` / `newPassword`,
  `oneTimeCode` hints; obscured passwords; a helper "Co najmniej 8 znaków"
  on new passwords; `PopScope` that sends system back on any step but sign
  in to sign in.
- `dependencies.dart`: tier 2 `UserSessionObserver`; tier 3 `AuthApi`
  (`config.hasSupabase ? SupabaseAuthApi(Supabase.instance.client.auth) :
  const NoopAuthApi()`, lazy, so nothing touches `Supabase.instance` without
  a backend); tier 7 `AuthService` (dispose); tier 8 `SessionCubit` (lazy
  singleton, `..init()`, dispose) and `SignInCubit` (factory).
- `bootstrap.dart`: after DI, `get<AuthService>().init()`; `runApp(App(router:
  AppRouterFactory.create(session: config.hasSupabase ? get<SessionCubit>() : null)))`.

### 7. Supabase local config and templates

- `supabase/templates/confirmation.html`, `recovery.html`: Polish, the
  6-digit `{{ .Token }}` in large monospace, what to do with it, the expiry
  (1 hour), "if it wasn't you, ignore this". No links, no
  `{{ .ConfirmationURL }}`, no hostnames.
- `config.toml`: `[auth.email.template.confirmation]` and
  `[auth.email.template.recovery]` (Polish subjects, `content_path =
  "./supabase/templates/…"`), `enable_confirmations = true`,
  `minimum_password_length = 8`.

### 8. Docs

- `IMPLEMENTATION_PLAN.md` M5: the auth line becomes ticked and narrowed
  ("e-mail + password, codes typed in the app, … (2026-12-03)"); "custom SMTP
  (Scaleway TEM)" → Brevo; profile stays with the `profiles` item. M8's
  "Supabase Auth custom SMTP pointed at the same Brevo account" stays open
  (human step).
- `APP_FLOW.md`: "Start-up and gates" (no gate without a backend, the
  persisted session, `app_router_factory.dart`), the Logowanie row, the
  status line, the settled "sign in first" open question.
- `TRD.md`: the Supabase Auth row and "E-mail: auth, waitlist and
  unsubscribe" drop the magic link and describe the code mails, templates and
  hosted settings.

## Technical Considerations

- **Hard rule 1.** The gate reads a session restored from local storage; a
  refresh failure never signs out. Logowanie itself needs the network by
  nature; offline it says "Wymaga internetu" (D-11).
- **Layering.** Only `apps/mobile` knows GoTrue; `rewizyta_services` stays
  pure Dart; cubits inject `AuthService` only.
- **Security.** Passwords never leave the cubit state except to the auth
  call; no logging of credentials (state `toString` must not print the
  password or code). The session lives in supabase_flutter's
  SharedPreferences storage (M10 audits it with SQLCipher and the keystore).
- **PKCE.** supabase_flutter defaults to PKCE; `signUp` and
  `resetPasswordForEmail` send a code challenge. The typed-code `verifyOTP`
  is a POST that returns a session without the verifier (GoTrue uses the flow
  state only for the link's GET redirect); to be confirmed against the local
  stack (human step). Fallback if it fails: `authOptions:
  FlutterAuthClientOptions(authFlowType: AuthFlowType.implicit)` in
  `Supabase.initialize`, one line in `bootstrap`.
- **A second account on the same phone.** The local tables are not keyed by
  user: after a server sign-out, another account signing in would see the
  previous user's rows. The sign-out / restore slices own the local wipe;
  APP_FLOW notes it.

## Implementation Phases

### Phase 1: Models, services and the adapter

- **Status:** Done
- **Scope:** Typed auth errors and `UserSession`; `AuthApi`, `NoopAuthApi`, `UserSessionObserver`, `AuthService`; `SupabaseAuthApi` with its error mapping; all with tests.
- **Files touched:** `packages/rewizyta_models/lib/src/auth/*`, `packages/rewizyta_models/test/auth_rules_test.dart`, `packages/rewizyta_models/lib/rewizyta_models.dart`, `packages/rewizyta_services/lib/src/auth/*`, `packages/rewizyta_services/lib/rewizyta_services.dart`, `packages/rewizyta_services/test/auth_service_impl_test.dart`, `packages/rewizyta_services/test/user_session_observer_impl_test.dart`, `apps/mobile/lib/app/integrations/supabase_auth_api.dart`, `apps/mobile/test/app/integrations/supabase_auth_api_test.dart`
- **Acceptance criteria:** Service and adapter tests pass, including an offline refresh error that keeps the session and a `signedOut` event that clears it.
- **Validation:** `cd packages/rewizyta_services && dart test && cd ../../apps/mobile && flutter test test/app/integrations/supabase_auth_api_test.dart`

### Phase 2: Cubits, l10n and localized errors

- **Status:** Not started
- **Scope:** `SessionCubit`, `SignInCubit` and their states; ARB strings; `LocalizedException.create` branches.
- **Files touched:** `packages/rewizyta_blocs/lib/src/session/*`, `packages/rewizyta_blocs/lib/src/sign_in/*`, `packages/rewizyta_blocs/lib/rewizyta_blocs.dart`, `packages/rewizyta_blocs/test/session_cubit_test.dart`, `packages/rewizyta_blocs/test/sign_in_cubit_test.dart`, `packages/rewizyta_localization/lib/l10n/app_pl.arb`, `packages/rewizyta_view_models/lib/src/exceptions/localized_exception.dart`, `packages/rewizyta_view_models/test/localized_exception_test.dart`
- **Acceptance criteria:** Cubit tests cover every step's submit, the unconfirmed sign-in, resend, back, errors and busy flags.
- **Validation:** `melos run l10n && cd packages/rewizyta_blocs && flutter test && cd ../rewizyta_view_models && flutter test`

### Phase 3: Route, gate, page and DI

- **Status:** Not started
- **Scope:** `SignInRoute`, the redirect and refresh listenable, `SignInPage`/`SignInView`, DI registration and the bootstrap wiring.
- **Files touched:** `apps/mobile/lib/router/routes/routing/sign_in_route.dart`, `apps/mobile/lib/router/routes/routing/routes.dart`, `apps/mobile/lib/router/app_router_factory.dart`, `apps/mobile/lib/pages/sign_in/sign_in_page.dart`, `apps/mobile/lib/app/dependency/dependencies.dart`, `apps/mobile/lib/app/bootstrap.dart`, `apps/mobile/test/router/app_router_factory_test.dart`, `apps/mobile/test/pages/sign_in/sign_in_page_test.dart`
- **Acceptance criteria:** Router test: no session cubit → `/today`; signed out → `/sign-in`; signing in moves to `/today`; a sign-out moves back. Page tests per step. Every existing app test passes unchanged.
- **Validation:** `melos run gen && cd apps/mobile && flutter test`

### Phase 4: Supabase templates, config and docs

- **Status:** Not started
- **Scope:** The two mail templates and their `config.toml` wiring; the docs.
- **Files touched:** `supabase/templates/confirmation.html`, `supabase/templates/recovery.html`, `supabase/config.toml`, `docs/IMPLEMENTATION_PLAN.md`, `docs/APP_FLOW.md`, `docs/TRD.md`
- **Acceptance criteria:** Templates contain `{{ .Token }}` and no URL; config points at them; docs describe the gate and the code mails.
- **Validation:** `grep -q '{{ .Token }}' supabase/templates/confirmation.html && grep -q '{{ .Token }}' supabase/templates/recovery.html && ! grep -E 'ConfirmationURL|https?://' supabase/templates/*.html && grep -q 'templates/recovery.html' supabase/config.toml`

## Success Criteria

```success-criteria
GOAL: With a backend, the app opens on Logowanie without a persisted session and on Dziś with one (offline included); the user can sign in, create an account confirmed by a typed code and reset the password with a typed code; without a backend the app opens on Dziś as today.

SUCCESS CRITERIA:
- Analysis passes in every package | verify: melos run analyze
- Layering holds (no GoTrue or Flutter below the app, no repositories in blocs) | verify: melos run layering
- Service, observer and adapter tests pass, including the offline refresh that keeps the session | verify: (cd packages/rewizyta_services && dart test) && (cd apps/mobile && flutter test test/app/integrations/supabase_auth_api_test.dart)
- Cubit tests pass | verify: cd packages/rewizyta_blocs && flutter test
- View model tests pass | verify: cd packages/rewizyta_view_models && flutter test
- App tests pass, including the router gate test and every existing page test unchanged | verify: cd apps/mobile && flutter test
- No secrets or PII | verify: melos run secrets
- Templates show the code and no link | verify: grep -q '{{ .Token }}' supabase/templates/confirmation.html && grep -q '{{ .Token }}' supabase/templates/recovery.html && ! grep -E 'ConfirmationURL|https?://' supabase/templates/*.html
- Sign-up, confirmation and reset work against a real GoTrue | verify: manual 1. `supabase start` from the repo root. 2. Run the app with a `.env` pointing at the local stack. 3. Create an account; read the code in the mail catcher (port 54324); type it; Dziś opens. 4. Kill the app, turn on flight mode, open it: Dziś. 5. On a fresh install, "Nie pamiętasz hasła?", read the code, set a new password; Dziś opens; sign in again with it after reinstalling.
- The no-backend build opens on Dziś and every Maestro flow passes | verify: manual 1. `melos run e2e` on an emulator with an app built without `.env`.

NON-GOALS:
- Sync, restore, devices, profiles, onboarding, sign-out and Settings.
- Hosted SMTP and template settings (dashboard human steps).
- Disabling buttons while offline (needs a connectivity observer).
- A Maestro flow for sign-in (needs a backend; e2e builds without one).

VERIFICATION COMMAND: melos run analyze && melos run layering && (cd packages/rewizyta_services && dart test) && (cd packages/rewizyta_blocs && flutter test) && (cd packages/rewizyta_view_models && flutter test) && (cd apps/mobile && flutter test) && melos run secrets
```

## Success Metrics

A new phone with a backend shows Logowanie, and a returning user never sees
it again until the server ends the session.

## Dependencies & Risks

- **No local stack in this run** (another agent uses it): the code flow
  against real GoTrue, PKCE included, is a human step.
- **Hosted settings by hand:** custom SMTP (Brevo), the two templates and
  subjects, confirmations on, OTP length 6, OTP expiry 1 hour, minimum password
  8, no extra `password_requirements`, a resend interval (`max_frequency`) the
  "Wyślij kod ponownie" button can live with, on staging and production. Until then hosted sign-up mails go through Supabase's default
  sender, which only delivers to the project's team.
- **Parallel sync slice** edits `dependencies.dart` tiers 3 and 5; keep this
  slice's lines in tiers 2, 3, 7 and 8 short to keep the merge small.

## References & Research

- Adapter precedent: `packages/rewizyta_services/lib/src/geocoding/`, `apps/mobile/lib/app/integrations/platform_geocoding_service.dart`
- Form cubit precedent: `packages/rewizyta_blocs/lib/src/service_type_form/`
- Router: `apps/mobile/lib/router/app_router_factory.dart`, `apps/mobile/test/pages/more/more_page_test.dart`
- gotrue 2.27.3: `gotrue_client.dart` (`setInitialSession`, `recoverSession`, `_doRefresh`, `signUp`, `verifyOTP`, `updateUser`, `_signOut`), `fetch.dart` (`AuthRetryableFetchException` for no response and 5xx), `types/error_code.dart`
- supabase_flutter 2.18.3: `supabase.dart` (`recoverSession` not awaited), `supabase_auth.dart` (session persistence)
- Decisions: D-01 to D-11 in the agent-mode log (summarised in the PR body)
