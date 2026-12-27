# QA report: issue #80, contact import services (round 1)

**Verdict:** no failures found; the new behaviour is verified by tests and code reading only (it has no screen yet), and `FlutterContactsService.listContacts` was not run against a real contact book.

Branch `issue/80-contact-import`, commit `5bdb51d`, compared with `origin/main`. Android emulator `emulator-5580`, debug build without `.env`, driven with Maestro.

## Failures

None.

## Results

"Test-only" and "code read" rows were not checked on the device.

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| `ContactsService.listContacts()` with the doc comment from the issue | ✅ | Code read | |
| `ClientsService.importContacts()` with the doc comment from the issue | ✅ | Code read | |
| `ContactsService` class comment no longer says only the picked contact is read or nothing is imported in bulk | ✅ | Code read | |
| `FlutterContactsService.listContacts`: `PermissionType.read` with no platform branch, `granted` and `limited` allowed, `getAll` with phone and address, mapped through `pickedContactFrom`; `requestPermission` and `pickContact` unchanged | ✅ | Code read only; the plugin calls have no unit test | |
| `FlutterContactsService.listContacts` on a device | ⏭️ | No caller yet; not run against a real contact book, on Android or iOS | |
| `NoopContactsService.listContacts` returns null | ✅ | Code read | |
| `importContacts` calls `saveClient` inside `TransactionRunner.run`; address kept | ✅ | Code read; test "adds the contacts in one transaction, addresses kept" passes | |
| S16: two contacts added in one transaction | ✅ | Test-only, passes | |
| S16: `601 234 567` skipped when `+48601234567` is in the book | ✅ | Test-only, passes | |
| S16: same number twice added once | ✅ | Test-only, passes | |
| S16: a deleted client's number added again | ✅ | Test-only, passes; code read: the real `watchAll` leaves out soft-deleted rows, as the test's fake does | |
| S16: an invalid phone throws | ✅ | Test-only, passes | |
| A failed import adds nothing | ✅ | Test-only: "a contact import that fails adds nothing" (real in-memory database, no client and no outbox row) | |
| `docs/TRD.md`: whole book read on the phone, only ticked contacts stored, iOS asks for permission, device contact id not stored | ✅ | Read | |
| `flutter test test/clients_service_impl_test.dart` in `packages/rewizyta_services` | ✅ | Exit 0, 35 tests | |
| Project facts `Verify` | ✅ | Exit 0; tree clean afterwards | |
| Design | ⏭️ | No design linked | |

## Smoke test on the emulator (app still works)

| Check | Result | Notes | Screenshot |
|---|---|---|---|
| Fresh install starts | ✅ | Opens on "Dziś" | `r1-first-screen.png` |
| Tabs "Terminy", "Klienci", "Więcej" | ✅ | Empty states shown | `r1-terminy.png`, `r1-klienci.png`, `r1-wiecej.png` |
| "Pierwsze uruchomienie" opens from "Więcej", system back leaves it | ✅ | Trades not submitted; after back the tab bar was tappable again | `r1-onboarding.png` |
| Add a client by hand | ✅ | "Jan Testowy", `601 234 567`; "Dodano klienta."; listed under "Klienci" | `r1-client-form.png`, `r1-client-card.png`, `r1-client-list.png` |
| "Wybierz z kontaktów" | ✅ | Permission dialog, "Allow", system picker, made-up contact "Anna Probna" filled name and phone. Form not saved; address mapping and "Don't allow" not tried | `r1-contacts-tap.png`, `r1-contacts-picker.png`, `r1-contacts-filled.png` |
| App logs (`flutter` warnings, `AndroidRuntime` errors) | ✅ | Nothing at warning level or above | |

## Notes

- As the issue specifies, one invalid phone makes the whole import add nothing. The next issue's sheet will need to handle that for contacts with unusual numbers.
- The made-up contact was deleted from the emulator afterwards, and the emulator was stopped with `bash tool/qa_stop.sh`.
