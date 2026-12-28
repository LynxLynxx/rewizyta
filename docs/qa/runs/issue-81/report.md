# QA report: issue #81, contact import sheet (round 1)

**Verdict:** every on-screen criterion I ran passes, including the first real run of `ContactsService.listContacts`; one note (the state class has one field more than the issue lists) and one command not run here (Maestro `clients.yaml`).

Branch `issue/81-contact-import-sheet`, commit `3f8c077`. AVD `rewizyta_qa` (`emulator-5580`, API 33), debug build without `.env`, font scale 1.0, 1080x2400 at 420 dpi. Driven with `adb` taps and `uiautomator` dumps.

## Failures and warnings

- ⚠️ **Interface listing.** `ContactsImportState` also has `final bool isFailed`, and `toggle` is ignored while saving as well as for in-book rows. The issue's listing has neither. Both are additions (failed read, frozen ticks while saving); nothing listed is missing. No on-screen effect seen.

No ❌.

## Raw observations from the real contact book

- Empty book: the sheet listed nothing and showed "W telefonie nie ma kontaktów z numerem." with "Zaznacz kontakty" disabled.
- One contact saved in the Google Contacts editor (stored by Android with brackets and a dash, no normalised form): listed as one row "Jan Kowalski" with the fixture number regrouped 3-3-3 with spaces.
- After "Don’t allow", a screenshot taken 3 s later (dialog gone) still showed the spinner and "Wczytuję kontakty z telefonu…"; the refused text was in the element dump right after and on the next screenshot. Cause not investigated.
- "Coś poszło nie tak" never appeared. No app errors or `flutter` warnings in logcat for the app process after permission, listing or import.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| Outlined "Import z kontaktów" under "Dodaj klienta", without and with clients | ✅ | 48 dp high, 8 dp gap, full width | `r1-clients-empty.png`, `r1-clients-with-client.png` |
| Sheet "Kontakty z telefonu", "Anuluj" closes it | ✅ | "Anuluj" and Android back both close it; no client added, no toast seen | `r1-after-cancel.png` |
| S12 refused permission | ✅ | "Brak dostępu do kontaktów. Wpisz dane ręcznie albo zezwól na dostęp w ustawieniach telefonu."; no list, no main button; count stays 0 | `r1-refused.png` |
| S13 no contact with a number | ✅ | Hint, empty text, "Zaznacz kontakty" disabled. Checked with an empty book; a book holding only number-less contacts was not tried | `r1-empty.png` |
| S14 list, tick, add, reopen | ✅ | "Dodaj 1 kontakt"; sheet closes; "Dodano 1 klienta. Adresy uzupełnisz przy wizycie."; count 1; row "Jan Kowalski / Brak adresu" with no due tag; reopened row "już w bazie", disabled, a tap changes nothing | `r1-listed.png`, `r1-ticked.png`, `r1-added.png`, `r1-in-book-after-tap.png` |
| Spinner and "Wczytuję kontakty z telefonu…" while loading | ✅ | Seen on screen behind the permission dialog | `r1-loading-dialog.png` |
| S15 row filtering, order, one per number, in-book in any spelling | ✅ | Cubit tests, exit 0 | |
| S17 plurals for 1, 2, 5, 22; second `submit()` does nothing | ✅ | Tests present for both strings; exit 0 | |
| Import throws: sheet stays, ticks kept, button enabled | ✅ | By cubit test only ("a failed import keeps the ticks, ends saving and reports the error"; the enabled button follows from that state); not provoked on the device | |
| `flutter test test/contacts_import_cubit_test.dart` | ✅ | exit 0 | |
| `flutter test test/pages/contacts_import test/pages/clients` | ✅ | exit 0 | |
| Maestro `clients.yaml` | ⏭️ | Run separately, per the task | |
| `Verify` command | ✅ | exit 0; tree unchanged apart from this folder | |
| Interface: cubit, state, row, signal | ⚠️ | See above | |
| `locateClients` after import | ✅ | Code read, and verified by test | |
| `ContactsImportSheet.show` returns the count; caller shows the toast | ✅ | Code read; toast seen | |
| Lazy `ListView.builder` keyed by phone; title and button stay put | ✅ | Code read, and the long-book test; on device only one row was available | |
| Docs: `APP_FLOW.md` | ✅ | Both rows describe the entry point | |
| Docs: `IMPLEMENTATION_PLAN.md` | ✅ | Ticked line dated 2026-12-28 under M7 | |
| Docs: remaining-UI plan, B4 | ✅ | Marked done | |
| Design: Clients tab button | ✅ | Outlined, 48 dp, 8 dp under the primary button | `r1-clients-empty.png` |
| Design: import sheet | ✅ | See below | `r1-ticked.png`, `r1-in-book-after-tap.png` |
| Design: hairline between rows; 92% maximum height | ⏭️ | Needs more than one contact | |

## Design detail (issue text; no Figma)

Matches: paper sheet with rounded top; 16 dp sides; 14 dp between hint, list and button; underlined "Anuluj"; white group with line border; row 60 dp; 24 dp box (empty with ink border, ticked ink with light tick, in-book lineLight with line border); name ink, number muted mono; in-book name muted with a lineLight/text2 tag on the right; primary button full width, 54 dp; refused and empty texts left aligned, no illustration. Sampled colours (hint, name, number, box, tag) equal the `DESIGN_BRIEF.md` tokens.

Not measured, judged by eye only: font sizes and the title style, corner radii, border widths.

Not in the description, not counted as defects: the sheet has a drag handle with generous space above the title, and the "Anuluj" text sits about 12 dp inside the list's right edge (button padding).

## Cleanup

The contact was deleted (contact and raw-contact queries return nothing), display settings are at defaults, and `bash tool/qa_stop.sh` exited 0.

## Follow-up by the coordinator (same build)

Made-up contacts added with `adb shell content insert`, all deleted afterwards. These close the items marked "not tried" or ⏭️ above, except Maestro, which is below.

| Check | Result | Screenshot |
|---|---|---|
| Two contacts with numbers and one without: only the two are listed, in Polish order (Ł before Z), with a hairline between rows | ✅ | `r1-two-rows.png` |
| 15 contacts: the sheet stops at about 92% of the screen, the list scrolls, title and button stay in place | ✅ | `r1-long-list.png` |
| S13 with a book holding only a number-less contact | ✅ | `r1-empty-number-less.png` |
| Refused permission again: the message was there on the first screenshot, so the slow spinner did not reproduce | ✅ | `r1-refused.png` (from the first pass) |
| `maestro test apps/mobile/.maestro/clients.yaml` | ✅ exit 0 | |
