# Rewizyta – App flow

## Contents

- [Scope](#scope)
- [Start-up and gates](#start-up-and-gates)
- [Navigation](#navigation)
- [Screens](#screens)
- [Journeys](#journeys)
- [Cross-cutting behaviour](#cross-cutting-behaviour)
- [Website flows](#website-flows)
- [Open questions](#open-questions)

## Scope

Every screen of the mobile app, how they connect and what the user does on
each. What the features are and why is in `PRD.md`; how they are built is in
`TRD.md`; the order they are built in is in `IMPLEMENTATION_PLAN.md`. Screen
names are the Polish titles the user sees; route paths are the constants in
`apps/mobile/lib/router/route_paths.dart`.

The screens follow the claude.ai/design prototype "Rewizyta App v2" (export
and handoff notes in the git-ignored `docs/private/design/`; looks, tokens and
the places where it disagrees with the other docs in `DESIGN_BRIEF.md`). Its
copy is final; take strings from it.

Status today (2026-12-03): with a backend configured, Logowanie stands in
front of the app (sign in, create an account, reset the password), the
restore screen brings an account's data back after a sign-in on a new phone
(and replaces another account's data on a shared one), and the app syncs in
the background while signed in, with a banner on every tab while the phone is
offline; the tab bar has Dziś (the
start screen: Dzień with the strip, banner, next-stop card with Dojazd, rows,
drag and "Ułóż trasę", and Tydzień; the route, leg ("~km, ~min") and saved km
show once the day's clients are located by the platform geocoder), Terminy,
Klienci and Więcej. Klient, Nowy klient / edycja, the visit sheet, the booking
sheet (with proposed days) and the Dojazd sheet exist; see
`IMPLEMENTATION_PLAN.md` for what each still lacks. Everything
else here is the target for the MVP milestones M2–M7 and V1, and changes when
a milestone decides otherwise; update this file when it does.

## Start-up and gates

```
launch
  └─ bootstrap (config → Supabase → DI → reporting → sync state → runApp)
       ├─ no session ───────────────────────────► Logowanie (sign in / create account)
       ├─ session, phone lacks the account's data ─► Przywracanie (first pull) ─┐
       │    (new phone, another account's data, an unfinished restore)       │
       ├─ session, data, never had a catalogue ─► first-run screen ───────────┤
       └─ session, data and a catalogue ──────────────────────────────────────► Today
```

- The gates are `GoRouter` redirects driven by the app-wide `SessionCubit`
  through `refreshListenable` (`AppRouterFactory.create(session:)` in
  `app_router_factory.dart`). A screen never checks auth itself.
- Sign in first (settled 2026-12-03, was an open question): only a build
  with a backend (`AppConfig.hasSupabase`) has the gates, and there nothing
  is usable before an account exists. A build without one (no `.env`: the
  e2e workflow, a self-hoster trying the app) has no session and opens on
  Dziś.
- The session is the one supabase_flutter persisted on the phone, restored
  without the network. After the first sign-in the app opens from the local
  database: no network call stands between launch and the first screen. An
  offline start with an expired access token still opens Dziś; only a
  sign-out from the server (a revoked refresh token, a deleted user) sends
  the user back to Logowanie. It does not take effect at once: the phone
  learns of it at the next token refresh, up to an hour later (`jwt_expiry`).
  The exported files go at that sign-out, as at one by the user; unsent
  changes stay.
- The restore gate (settled 2026-12-03): a session whose account's first
  pull has not completed on this phone goes to Przywracanie (`/restore`):
  a new phone, a restore the app was killed in, or a phone holding another
  account's data. `SyncService` knows which account the local database
  holds (`sync_state.user_id` with `last_pulled_at` set), read before
  `runApp`, so a phone already restored opens straight on Dziś. The pull
  committing opens the gate, even when the push of the same run failed.
- The first-run gate: the server creates the profile at sign-up, so the
  profile says nothing and the catalogue decides. A restored account that
  never had one (no service type, deleted defaults counted as had, and purged ones this phone heard of)
  goes to the first-run screen (`/onboarding`); saving trades or skipping
  opens the gate without the network. `moreOnboarding` opens the same screen
  later.
- Przywracanie is the only screen that waits on the network. It shows
  indeterminate progress (the pull is one response; the gate leaves the
  moment it lands, so there are no counts). Offline or on a server error it
  says so ("Brak internetu. Spróbujemy ponownie, gdy wróci zasięg.") with
  "Spróbuj ponownie"; the sync also retries on its own (5 s to 5 min) and
  when the connection returns. It can be left running in the background:
  the user may switch apps, the pull goes on while Android keeps the app,
  coming back retries a failed pull at once, and an app that was killed
  restores again on its next start. There is no skip: rows written before
  the first pull would carry newer `updated_at` values than the account's
  own and there is no catalogue yet. "Wyloguj" is offered in every state as
  the way out (a wrong account, a server that keeps refusing); it loses
  nothing.
- Another account (settled 2026-12-03: wipe, not refuse). When the session's
  account is not the one whose data the phone holds, the previous account's
  local data is deleted before the restore, in one transaction: every synced
  table, the outbox, `sync_state` (the phone's device id stays) and that
  account's progress in `app_settings` (the theme stays). When all of it reached the server this
  happens without asking. When changes are unsent, Przywracanie asks first,
  naming their count: "Usuń i kontynuuj" deletes them and restores, "Wyloguj"
  signs out and keeps them, so the previous account can sign in again and
  send them. This is the second confirmed action, after deleting the
  account.

## Navigation

A bottom navigation bar with four tabs (`StatefulShellRoute.indexedStack`, so
each tab keeps its own stack and scroll position):

| Tab | Route | Screen | Why it is a tab |
|---|---|---|---|
| Dziś | `/today` | Day plan, Dzień / Tydzień toggle | Where the working day starts. |
| Terminy | `/due` | Due list | The core promise: nobody gets lost. |
| Klienci | `/clients` | Client list | Lookup during a call. |
| Więcej | `/more` | Reminders, settings, summary, account | Everything used rarely. |

Klient and the forms are pushed above the shell, on the root navigator, so
they cover the tab bar and one card route serves every tab; the card adds a
sticky "Zapisz wizytę" at the bottom. (The prototype keeps the tab bar under
the card; that would need the card route inside each tab's branch.) Short tasks (save a visit,
book, SMS, directions, import) are bottom sheets, not routes. The system back
button closes a sheet or pops; on a tab root it goes to Dziś, and on Dziś it
leaves the app. The settings screens under Więcej stay inside the tab, and
their sheets cover the bar.

## Screens

| Screen | Route | Reached from | Main actions | Milestone |
|---|---|---|---|---|
| Przywracanie | `/restore` | Gate | No tab bar. "Pobieramy Twoje dane" with progress while the first pull runs; a failure in Polish with "Spróbuj ponownie"; with another account's unsent changes, their count, "Usuń i kontynuuj" and "Wyloguj"; "Wyloguj" in every state, no skip. When the pull lands the gate leaves for the Today tab, or for the first-run screen if the account never had a catalogue | M5 |
| Logowanie | `/sign-in` | Gate | No tab bar. Sign in (e-mail, password; "Załóż konto", "Nie pamiętasz hasła?"). Załóż konto: e-mail and a password of 8+ characters, then "Potwierdź e-mail" takes the 6-digit code from the mail ("Wyślij kod ponownie"); signing in to an account never confirmed mails a new code and opens that step. Nowe hasło: the e-mail, then the code with the new password. A session sends the gate to the Today tab, or to the first-run screen for an account that never had a catalogue, through the restore screen when the phone lacks the account's data. System back on any step but sign in returns to sign in. An e-mail or a code in the wrong shape is named under its field; a running call spins in the submit button and is read aloud. Offline, a submit says "Wymaga internetu." | M5 |
| Pierwsze uruchomienie | `/onboarding` | The first-run gate, Więcej | Built: no tab bar; up to five steps (without a profile on the phone the promo code is left out; the analytics question is left out once the account has answered on this phone, and in a build without a PostHog key; a phone that cannot show the caller card, Android 10 or older included, has no caller card step), each with progress bars and `onboardingStep`. Step 1: business name, owner's name and the phone given to clients, filled from the profile and left out while the phone has no profile; a chip per default trade, several can be picked, those already owned stay selected; `onboardingNext` (enabled with a trade picked or owned) saves those three fields when they were changed, copies the new trades and opens the next step; `onboardingSkip` seeds the whole catalogue when there is none yet and opens the Today tab, saving no fields, or, while the analytics question is open, opens that question first; if the owned trades cannot be read, only `onboardingSkip` works. Step 2, the promo code: `onboardingPromoTitle`, `onboardingPromoHint` and the field `onboardingPromoCode`; `onboardingPromoUse` (disabled for a blank field, while the call runs, and offline with `errorOffline` under it) sends it; `onboardingSkip` goes on without it. A refused code is named under the field (`promoUnknownCode`, `promoCodeUsed`, `promoUnconfirmed`, `promoAccountRedeemed`, `promoRateLimited`) until the next edit; any other failure is a snackbar and the code stays. After success `onboardingPromoDone` with the date the server returned replaces the field, with `onboardingNext` and `back`. While the code is being sent the field is read-only and back does nothing. Step 3, the caller card: `onboardingCallerTitle`, `onboardingCallerHint` and `onboardingCallerPermissions`. Without the call-screening role the buttons are `onboardingCallerEnable` (Android's dialog for the role, then, once it is given, the contacts) and `onboardingSkip`; after a refusal `onboardingCallerRefused` and `onboardingCallerSettings` (the phone's default apps) are added. With the role the buttons are `onboardingNext` and `back`, with `onboardingCallerNoContacts` and `onboardingCallerContacts` (asks again, and opens the app's page in the phone's settings when Android no longer shows a dialog) or `onboardingCallerOn` and `onboardingCallerSettings`. The buttons are disabled while a dialog is open, the result is read out by a screen reader, and coming back to the app reads the phone's answer again. Step 4, analytics: `onboardingAnalyticsTitle` and `onboardingAnalyticsHint` over `onboardingAnalyticsAgree` and `onboardingAnalyticsRefuse`, two buttons of one kind, and `onboardingSkip`, which stores nothing. An answer is stored before the next step opens; while it is being stored the three buttons are disabled and back does nothing, and a failed write is a snackbar on the same step. Reached by skipping step 1, each of the three leaves for the Today tab and back returns to step 1. Step 5, where the clients come from: `onboardingSourceContacts` (selected at first) or `onboardingSourceManual`; `onboardingStart` opens the import sheet (after an import, the Clients tab with `contactsImportAdded`; closing the sheet stays on that step) or the new-client form; `back` and system back return to the step before. Not built yet: the notification permission step (comes with the FCM adapter) | M7 |
| Dziś – Dzień | `/today` | Tab | Subtitle "28.09 · 4 wizyty · ok. 18,5 km · 1 zrobione"; Dzień / Tydzień toggle; 7-day strip (dot on days with visits); red banner "N klientów po terminie bez umówionej wizyty ›" → Terminy; the next-stop card (Dojazd, Zadzwoń, Zapisz wizytę, Nie było klienta); the rest of the day as rows (time, name, town · service, "zrobione", "nie było" or "~{km} km, ~{min} min"); "Ułóż trasę najkrócej · {x} km mniej". Empty: "Wolne." + "Otwórz terminy" | M4 |
| Dziś – Tydzień | `/today` (toggle) | Dziś | One card per day: "{n} · {km} km" or "wolne", rows of time + "name · town" | M4 |
| Terminy | `/due` | Tab | "{n} klientów do obsłużenia", followed by "· SMS-y idą same" when automatic reminders are on (switched on, business name and phone filled in, paid until today or later), by "· SMS-y wyłączone" when they are switched off, and by nothing otherwise (a profile not on the phone included); groups "PO TERMINIE" and "NAJBLIŻSZE 60 DNI"; each row a status tag plus "umówiony pn 29.09, 09:30" or, without a booking, the SMS status of the latest automatic reminder about a date that is due now (none without such a reminder), an "Umów termin" button ("Zmień termin" once booked) that opens the booking sheet over the list, and a round "Dzwoń" button | M3 |
| Klienci | `/clients` | Tab | Count; "Dodaj klienta", under it "Import z kontaktów" (the import sheet; then "Dodano {n} klientów…"); search "Nazwisko, miejscowość, telefon" (digits match without spaces); list by name in Polish order with status tags | M2 |
| Klient | `/clients/:id` | Klienci, Terminy, Dziś, the button on the caller card | "‹ {previous}"; name, phone, `clientRemindersOff` under it when the client's automatic reminders are off, address, due status, equipment tags, note; Zadzwoń, SMS, Dojazd, Umów termin ("Zmień termin" once booked, with a green "umówiony pn 29.09, 09:30" tag); "HISTORIA" (visits and SMS reminders in one list, newest day first: a visit with date, work, price, note, a tap opens it on the sheet; a reminder with date, status and, if it failed, the reason, not tappable); the `clientExport` button with `clientExportLead` above `clientDelete` (a ZIP of this client's data, `rewizyta-klient-YYYY-MM-DD.zip`, to the share sheet, needs the internet, asks first when changes are unsent; the file on the phone stays as long as the account's export, see `moreAccount`); sticky "Zapisz wizytę" | M2–M3 |
| Nowy klient / edycja | `/clients/new`, `/clients/:id/edit` | Klienci, Klient, `moreOnboarding` | Name or company, phone, the `clientFormReminders` switch with `clientFormRemindersHint` (on for a new and an imported client; saved off, it cancels the client's pending reminders), address, town; on a new client "Wybierz z kontaktów" opens the phone's contact picker and fills the name, phone (mobile first) and address, replacing what was typed, and a refused contacts permission says so in a snackbar and leaves the fields to type; a number copied elsewhere pastes into the phone field; one or more equipment rows, each with a service chip (its cycle comes from the user's service type), an optional label and "Ostatnia wizyta" (DD.MM.RRRR) with a live "Następny przegląd: {date}", or the hint "Nie pamiętasz? Zostaw puste – policzymy po pierwszej wizycie." A saved last visit is read-only; it is corrected in the card's history. Save enabled when the name has 2+ characters, the phone 9+ digits and no last visit is an unreadable or future date. The prototype sets one service and cycle per client; the equipment model in `BACKEND_SCHEMA.md` wins (`DESIGN_BRIEF.md`, "Where the prototype and the docs disagree") | M2 |
| Zapisz wizytę | sheet | Klient, Dziś, a visit in Klient's history | Work-done chips, price in zł, "Następny przegląd {date}"; from the history titled "Wizyta", prefilled, with "Usuń wizytę" | M3 |
| Umów termin | sheet | Klient, Terminy, call screen | "PROPONOWANE": up to three days of the next two weeks with a free hour and stops nearest the client ("śr 09.12 · 2,4 km"; a tap shows and picks that day; none for a client without coordinates); 7-day picker ("{n} wiz." / "wolne"), free slots, "Umów na {day}, {time}"; replaces the client's open booking, which "Odwołaj wizytę" cancels; a switch "Klient chce dokładnie tę godzinę" pins the hour against the route optimiser. Opened from Klient and Terminy | M4 |
| SMS | sheet | Klient | The Ustawienia template filled for the client (`{imie}` the name, `{usluga}` and `{termin}` from the equipment due soonest, `{firma}` and `{telefon}` from the profile; a placeholder without a value stays to fill in), editable, "{n} znaków · {m} SMS"; "Otwórz w Wiadomościach" hands it to the phone's messaging app, which sends it from the technician's number. The app never sends it (hard rule 6); reminders are the server's | M7 (2026-12-14) |
| Dojazd | sheet | Klient, Dziś (next-stop card) | The address; "Otwórz w mapach" (the address only: `geo:` on Android, Apple Maps on iOS), "Kopiuj adres". No button without an address | M4 |
| Import z kontaktów | sheet | Klienci, `moreOnboarding` | Built: "Kontakty z telefonu" with "Anuluj"; the contacts that have a name and a valid number, one row per number, in Polish order; numbers already in the book greyed out ("już w bazie") and not tickable; "Zaznacz kontakty" until one is ticked, then "Dodaj {n} kontaktów"; a spinner while loading; a refused permission, a failed read or a book without numbers says so where the list would be; a failed import keeps the sheet and the ticks and says so above the button, until a row is ticked or unticked or the button is tapped again. No search or select all | M7 (2026-12-28) |
| Więcej | `/more` | Tab | Przypomnienia SMS · Podsumowanie miesiąca · Usługi i cykle · Ustawienia · Pierwsze uruchomienie · `moreLicenses`; profile line at the bottom; today `remindersTitle`, Usługi i cykle, Podsumowanie miesiąca, Ustawienia, Konto, Pierwsze uruchomienie and `moreLicenses` | M7 |
| Usługi i cykle | `/more/services` | Więcej | The service types grouped by trade, each row "co {n} mies.", the default price and "w archiwum"; a tap opens Usługa; "Dodaj usługę" under each trade, "Dodaj branżę", "Przywróć domyślne"; an empty catalogue says to restore the defaults or add a trade | M7 |
| Usługa | sheet | Usługi i cykle | Name (a default shows its own name until renamed; blank brings it back), cycle in months, 1 to 120 (moves the due dates), default price in zł, "W archiwum" (hidden from pickers, kept in history and due dates); new ones titled "Nowa usługa" | M7 |
| Nowa branża | sheet | Usługi i cykle | A name, Zapisz | M7 |
| Przypomnienia SMS | `/more/reminders` | Więcej | `remindersTitle`; the `remindersAuto` switch with the offsets under it (works offline); one status line (`remindersActiveUntil`, `remindersOff`, `remindersMissing` or `remindersPeriodEnded`); the SMS preview from the profile; `remindersOpenSettings` to Settings. Offsets and text are edited there. Then `remindersUpcoming` (the SMS of the next 30 days: planned and pending ones, soonest first, or `remindersNoneUpcoming`; a planned one that will not go out says `remindersAfterPeriod` or `remindersForeignNumber`) and `remindersRecent` (sent, delivered and failed ones of the last 30 days, newest first; hidden when there are none). Each row: day, client, SMS status; a tap opens the client card | M6 |
| Podsumowanie miesiąca | `/more/summary` | Więcej | Month switcher (back to the earliest month with a visit, not past the current one), visits and the change on the month before, revenue (the visits' prices) and the average over the priced ones, weekly bars (Monday to Sunday, the current week in the accent colour), services (equipment serviced per service type); a month without visits says so. Built from local visits, no server. Not built yet: next month's due count, send to the accountant (V1) | V1, pulled forward 2026-12-09 |
| `moreAccount` | `/more/account` | `moreTitle` | What signing out keeps; a card above the switch: `signInEmail` with the account's address, `accountEmailHint` and the button `accountChangePassword` (works offline, disabled while an export runs; no card without a session, as in a build without a backend); then the switch `accountAnalytics` with `accountAnalyticsHint` under it (off until the account agrees; not there in a build without a PostHog key; an answer that cannot be stored leaves it as it was and shows a snackbar); `accountExport` with `accountExportLead` under it: the account's data as `rewizyta-YYYY-MM-DD.zip` (dated by the phone) handed to the system share sheet, with progress on the button meanwhile; offline it is disabled with `errorOffline` under it; with changes still unsent a dialog first (`accountExportUnsentQuestion`, `cancel` / `accountExportAnyway`); a failure is a snackbar; leaving the screen while it runs (for another page or tab too, even if back before it ends) drops the result: no share sheet, dialog or snackbar; an export that ends while the app is in the background opens the share sheet after the return; the exported file stays in the app's temporary folder until the next export, app start, sign-out (also one from the server, which takes effect at the next token refresh, up to an hour later (`jwt_expiry`)) or account deletion; `accountSignOut`, with changes still unsent a dialog first (`accountUnsent`, `cancel` / `accountSignOutAnyway`). The data stays on the phone, the exported files do not. Last, `accountDelete`: a quiet text button in the error colour, disabled offline (`errorOffline` under it) and while an export runs. It opens a bottom sheet: `accountDeleteQuestion`; `accountDeleteWarning` on the error container colour; `accountDeleteExportHint` with `accountExport`, which closes the sheet and starts the export on this screen (disabled offline, with `errorOffline` under it); the password; the word `accountDeleteWord` (case and Polish letters do not matter, and the keyboard does not submit); `accountDeleteSubmit`, which needs both and a connection; `cancel`. While it runs the button shows progress, the fields and the other buttons are disabled, and neither back nor a tap outside closes the sheet; a swipe does, and the deletion goes on. Deleted: the gate opens the sign-in screen and a toast says `accountDeleted`. A refused password is `accountPasswordWrong` under its field until it is edited; any other failure stands above the buttons and is read aloud. A failure that arrives while the sheet is being swiped away, or after, is a toast with a close button that leaves after 25 seconds; it replaces any other toast, and the next submit takes it down. `accountChangePassword` opens a bottom sheet: that title, `accountCurrentPassword`, `resetPasswordNewPassword` with `signInNewPasswordHelper`, `resetPasswordSubmit` and `cancel`. `resetPasswordSubmit` needs both passwords, the new one long enough, and a connection (offline: `errorOffline` under it); the keyboard does not submit. While it runs the button shows progress, the fields and `cancel` are disabled, and neither back nor a tap outside closes the sheet; a swipe does, and the change goes on. Changed: the sheet closes, a toast says `accountPasswordChanged` and the account stays signed in. A wrong current password is `accountPasswordWrong` under its field until that field is edited; any other failure stands above the buttons and is read aloud, and the typed text stays. After a swipe, a failure is a toast as for the deletion | M7 |
| `moreSettings` | `/more/settings` | `moreTitle` | Built: `settingsYourData` (business name, owner, phone), `settingsTemplate` with placeholder chips, live preview and `settingsSmsCount` (with a warning under the count when the text needs more than three SMS; saving is not blocked), `settingsWhen` (offset chips), `settingsPlanner` (`settingsHome`: a typed address that `settingsHomeLocate` geocodes, kept as coordinates only, with `settingsHomeClear`; an address not found is named under the field, offline is a snackbar, and saving with an address never set says so; then hours, visits per day, visit length, travel speed), `settingsSave`. Not built: trade chips (they are `catalogTitle`), SMS balance, delete account (the export and the deletion are on the Account screen). No route mode (dropped 2026-12-14) and no use-my-location button (it would need a location permission) | M7 |
| `moreLicenses` | `/more/licenses` | `moreTitle` | Flutter's own licence list: the app name, then every package shipped, the native Android libraries, SQLCipher and IBM Plex included; a tap opens the licence text, back returns to the list. No version | M7 |
| Połączenie przychodzące | system overlay | Incoming call | the app's name and a close button, then name, due tag, equipment, last visit, address; a line with nothing to say is left out, and several clients with one number give their names only. The phone's own buttons answer; after the answer the card is a strip with the name and the tag (a tap opens it, another shrinks it). On an unlocked phone the open card of one client ends with the button `callerCardOpen`, which opens `/clients/:id` and closes the card; the call goes on. It closes with the call | M7 |
| Połączenie wychodzące | `/call/:clientId` | Zadzwoń | "Łączenie…", then a timer; "Umów termin" or "Zmień termin wizyty"; hang up → toast "Rozmowa mm:ss z: {name}." | V1 |

## Journeys

The key flows from `PRD.md` as tap paths. Fewer taps is the product goal, so
each path is a budget: a change that adds a step needs a reason.

1. **Add a client.** Klienci → Dodaj klienta → name, phone, address (or
   Wybierz z kontaktów, which fills them from a contact; a copied number
   pastes into the phone field) → an equipment row
   (service chip, last visit; "Dodaj urządzenie" for another) → Zapisz →
   Klient. Each row's next due date shows while typing; a row without a last
   visit is "bez terminu" until the first visit.
2. **Record a visit.** Dziś → next-stop card → Zapisz wizytę (sheet: work-done
   chips, price) → Zapisz. The due date moves, the appointment is done and the
   card moves to the next stop.
3. **Work the due list.** Terminy → Dzwoń on the row → after the call, Umów
   termin on the same row → day and slot → Umów. The row shows "umówiony pn 29.09, 09:30".
4. **Run the day.** Dziś → Ułóż trasę najkrócej (reorders the open stops; fixed
   hours stay) → Dojazd (sheet → maps) → Zadzwoń → Zapisz wizytę.
5. **Client calls (Android).** The client card shows over the incoming call;
   the phone's own buttons answer, and the card closes with the call. Answering
   does not open the app; the button on the card (`callerCardOpen`, one client,
   unlocked phone) opens the client, on top of what was open.
6. **Lost phone.** New phone → Logowanie with the same account →
   Przywracanie (progress; offline, "Spróbuj ponownie") → Dziś with
   everything back, purchases included.
7. **Leave.** More tab → `moreAccount` → `accountDelete` → `accountExport` (offered first; it closes
   the sheet, and `accountDelete` opens it again) → the password and the word `accountDeleteWord` →
   `accountDeleteSubmit` → local wipe → the sign-in screen with `accountDeleted`.
8. **Tune the catalogue.** Więcej → Usługi i cykle → a service → name, cycle,
   price, archive → Zapisz (the due dates follow the cycle); Dodaj branżę →
   Dodaj usługę; Przywróć domyślne.
9. **First run.** `moreTitle` → `moreOnboarding` → details and trades →
   `onboardingNext` → with a profile, the promo code (`onboardingPromoUse` then
   `onboardingNext`, or `onboardingSkip`) → on Android 11 or later, the caller
   card (`onboardingCallerEnable`, the role and the contacts, then
   `onboardingNext`, or `onboardingSkip`) → while unanswered, the analytics
   question (`onboardingAnalyticsAgree`, `onboardingAnalyticsRefuse` or
   `onboardingSkip`) → `onboardingSourceContacts` or `onboardingSourceManual` → `onboardingStart` → the Clients tab (after the
   import) or the new-client form. Someone who skipped the first run types the
   code and switches the caller card on here later; it is switched off in the
   phone's default apps (`onboardingCallerSettings`).

## Cross-cutting behaviour

- **Offline.** Every screen works without signal. Without one, a dark banner
  under the status bar says "Bez zasięgu. Wszystko działa." with the count of
  changes waiting to sync ("2 do wysłania", left out at zero); nothing blocks
  on it. It is on the tabs only, not on Klient, the forms or the sheets.
  A change saved offline confirms with the usual toast plus "Wyślemy, gdy
  wróci zasięg." (`showWriteConfirmation`). Both read the app-wide
  `ConnectionCubit`; a build without a backend never shows them, because it
  sends nothing. Actions that need the server (buy, export, delete account,
  promo code) say "Wymaga internetu" and stay disabled until online
  (`NeedsInternet`; built for the export, the account deletion and the promo code, buying uses it when it arrives).
- **A refused change.** When the server rejected the same change in two
  answers in a row, the notice `syncRejectedBanner` takes the banner's place on
  the tabs; without a connection the offline banner comes first. A tap on it
  opens the mail app to the contact address (a snackbar says so when there is
  none), and a screen reader hears it once. A change that only waits for its
  parent (23503) and a run with no answer do not count. The notice goes by
  itself once no change is refused: it was edited, deleted or taken by the
  server. It is read from the outbox, so it survives a restart.
- **Length of texts.** Every text field has a limit (`TextLimits` in
  `rewizyta_models`): notes 2,000 characters, addresses 300, names and titles
  200, the SMS template and text 1,000, e-mail 254, password 256, phone and
  promo code 32, short values (codes, dates, hours, numbers, prices, postal
  code, the deletion word) 16. A field takes no more, typed or pasted; of a
  paste, what fits comes in. Under a field with less than a tenth left a counter
  appears, announced once to a screen reader. A stored text that is already
  longer opens whole, can be edited, shortened and saved, grows back at most to
  the length it opened with (so undo restores it), and is never cut. Contacts
  taken from the phone are cut to the limits, apart from the number, which is
  checked as a number.
- **Data loaded again.** When the local database could not be opened and a new
  one was started, the next time the app is on screen a dialog says
  `databaseResetTitle` and `databaseResetNotice`, once, on whatever screen is up; only its OK button
  closes it. A build without a backend shows nothing. A first install, a
  sign-out and an account switch never show it.
- **Empty states.** Every list has one that says what to do next ("Dodaj
  pierwszego klienta", "Wolne." + "Otwórz terminy").
- **Failed reads.** The client list, due list, catalogue and month summary
  never show the empty state when the local data could not be read: they say so
  (`listLoadFailed`) until data arrives. Rows already on screen stay.
- **Toasts** sit at the bottom, ink with paper text, for 3.4 s. Errors reach
  them through `ErrorHandlerStateMixin`, confirmations ("Zapisano", "Trasa
  ułożona") through `SignalHandlerStateMixin`; field errors are inline.
- **Destructive actions** (delete client, delete equipment, delete visit) are soft deletes
  with an "Cofnij" snackbar, not a confirmation dialog. Deleting the account and
  deleting another account's unsent changes on Przywracanie ("Usuń i
  kontynuuj") are the two confirmed actions.
- **Deep links.** Push notifications open a route (`/due`, `/more/reminders`);
  the button on the caller card opens `/clients/:id` (answering does not), only
  while the session gate is open. No link or route from another app is opened.

## Website flows

The site (`apps/website`) is not part of the app; its flows are in `TRD.md`,
"Websites" and "Client portal". In short: waitlist sign-up → confirmation mail
→ `/potwierdz/` → promo code, which the app accepts only after that confirmation
(`promoUnconfirmed` before it); `/wypisz/` from any mail; after the MVP the
client portal at `/klient/` (e-mail code → overview of their technicians).

## Open questions

- The SMS sheet on Klient sends through the server (hard rule 6: it writes a
  `reminders` row of kind `manual`), so it needs an active pass and counts
  against the pool. Does a technician without a pass get the system SMS app
  instead (`url_launcher`, free, no history)?
