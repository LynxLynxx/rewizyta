# QA report: issue #81, contact import sheet (round 1)

**Verdict:** every on-screen criterion I ran passes, including the first real run of `ContactsService.listContacts`; one note (the state class has one field more than the issue lists) and one command not run here (Maestro `clients.yaml`).

Branch `issue/81-contact-import-sheet`, commit `3f8c077`. AVD `rewizyta_qa` (`emulator-5580`, API 33), debug build without `.env`, font scale 1.0, 1080x2400 at 420 dpi. Driven with `adb` taps and `uiautomator` dumps.

Round 1 screenshots that round 2 repeats were replaced by the round 2 ones (`r2-*`), so those links show commit `a8a0894`.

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
| Outlined "Import z kontaktów" under "Dodaj klienta", without and with clients | ✅ | 48 dp high, 8 dp gap, full width | `r1-clients-empty.png`, `r2-added.png` |
| Sheet "Kontakty z telefonu", "Anuluj" closes it | ✅ | "Anuluj" and Android back both close it; no client added, no toast seen | `r1-after-cancel.png` |
| S12 refused permission | ✅ | "Brak dostępu do kontaktów. Wpisz dane ręcznie albo zezwól na dostęp w ustawieniach telefonu."; no list, no main button; count stays 0 | `r2-refused.png` |
| S13 no contact with a number | ✅ | Hint, empty text, "Zaznacz kontakty" disabled. Checked with an empty book; a book holding only number-less contacts was not tried | `r2-empty.png` |
| S14 list, tick, add, reopen | ✅ | "Dodaj 1 kontakt"; sheet closes; "Dodano 1 klienta. Adresy uzupełnisz przy wizycie."; count 1; row "Jan Kowalski / Brak adresu" with no due tag; reopened row "już w bazie", disabled, a tap changes nothing | `r2-listed.png`, `r2-ticked.png`, `r2-added.png`, `r2-in-book-after-tap.png` |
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
| Design: import sheet | ✅ | See below | `r2-ticked.png`, `r2-in-book-after-tap.png` |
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
| 15 contacts: the sheet stops at about 92% of the screen, the list scrolls, title and button stay in place | ✅ | `r2-long-list.png` |
| S13 with a book holding only a number-less contact | ✅ | `r1-empty-number-less.png` |
| Refused permission again: the message was there on the first screenshot, so the slow spinner did not reproduce | ✅ | `r2-refused.png` (round 2 image) |
| `maestro test apps/mobile/.maestro/clients.yaml` | ✅ exit 0 | |

## Round 2

**Verdict:** S12, S13, S14 and the button/cancel criterion still pass after the sheet body rebuild, and the sheet is usable at 320x568 with font 2.0 and in landscape; one warning about "już w bazie" rows at large text.

Branch `issue/81-contact-import-sheet`, commit `a8a0894`. Same AVD and build type as round 1. Driven with `adb` taps and `uiautomator` dumps. Contacts were made up and added with `adb shell content insert` (S14 included, not through the contacts app this time).

### Failures and warnings

- ⚠️ **"już w bazie" rows at large text.** The tag keeps its width on the right and squeezes the name and number. At 320x568 with font 2.0, "Jan Kowalski" breaks into "Ja / n / Ko / wa / lsk / i" and one row is taller than the list area (fixed in round 3; the round 2 screenshot was replaced by `r3-small-scrolled.png`). On the normal 1080x2400 screen with font 2.0 the name stays in whole words, but the number wraps to "601 234 / 567" (fixed in round 3). Expected: name and number readable. Rows without the tag are fine. No log line. Round 1 did not test large text, so this is not shown to be new.

No ❌.

### Observations

- At 320x568 with font 2.0 the title wraps to "Kontakty / z / telefonu" beside "Anuluj".
- There, "Anuluj" scrolls away with the title; scrolling back down brings both back, and the sheet stays open.
- At defaults: with the list at its top, swiping down on the list does not close the sheet. Swiping down on the handle, title or hint does, and so does Android back. No accidental close while scrolling either way.
- At 320x568 with font 2.0: two further swipes (550 px, 600 ms) starting on the title, with the content already at its top, did not close the sheet; a handle drag was not tried there. Android back closed it.
- At 320x568 with font 2.0 "Import z kontaktów" on the Clients tab wraps to two left-aligned lines, while "Dodaj klienta" stays centred (`r2-small-added.png`).
- No `flutter` warnings or layout errors in logcat. One system error line named the app (`ClipboardService: Denying clipboard access`, about when the display was switched to 1280x720).

### Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| Button on Clients tab, sheet title, "Anuluj" closes | ✅ | | `r2-added.png`, `r2-listed.png` |
| S12 refused permission | ✅ | Text, no list, no main button, count 0 | `r2-refused.png` |
| S13 empty | ✅ | Empty book; button disabled | `r2-empty.png` |
| S14 list, tick, add, reopen | ✅ | Toast, count 1, "Brak adresu", no due tag; reopened row disabled | `r2-listed.png`, `r2-ticked.png`, `r2-added.png`, `r2-in-book-after-tap.png` |
| 15 contacts: title and button stay put, list scrolls, at most about 92% high | ✅ | Sheet top at 187 of 2400 px; tick kept after scrolling away and back | `r2-long-list.png`, `r2-long-list-scrolled.png` |
| Drag-to-dismiss and Android back, at defaults | ✅ | See observations | |
| 320x568, font 2.0: scroll to a row, tick, add | ✅ | Title and hint scroll away, button fixed; client added with toast | `r2-small-list.png`, `r2-small-ticked.png`, `r2-small-added.png` |
| 320x568, font 2.0: refused and empty texts readable in full | ✅ | Both reached by scrolling | `r2-small-refused.png`, `r2-small-refused-scrolled.png`, `r2-small-empty.png`, `r2-small-empty-scrolled.png` |
| 320x568, font 2.0: in-book rows | ⚠️ | See above; fixed in round 3 | `r3-small-scrolled.png` (round 3 build) |
| Landscape size 1280x720 @320, font 1.0: scroll, tick, add | ✅ | About one row visible before scrolling; header scrolls away, button fixed. Refused, empty and dismissal not tried in landscape | `r2-wide-list.png`, `r2-wide-ticked.png` |
| No toast when an import adds 0 | ✅ | By test only: `clients_page_test.dart` has the case for 0 (no toast). Not reachable by hand, since in-book rows cannot be ticked | |
| `flutter test test/pages/contacts_import test/pages/clients` | ✅ | exit 0, 82 tests | |
| Other command criteria (cubit test, Maestro, `Verify`) | ⏭️ | Not re-run in this round | |
| Loading spinner | ⏭️ | Not re-checked in this round | |
| Design: import sheet at defaults | ✅ | By eye, as in round 1; no Figma | `r2-long-list.png` |

### Cleanup

All contacts deleted (contact and raw-contact queries return nothing), `wm size`, `wm density` and font scale back to 1080x2400, 420 and 1.0, `bash tool/qa_stop.sh` exited 0.

## Round 3

**Verdict:** the round 2 warning is fixed: at large text "już w bazie" moves under the number and name and number stay whole; S14 and S12 still pass.

Branch `issue/81-contact-import-sheet`, on the code committed as `10d41b5`. Same AVD, build type and `adb` driving as round 2, with two made-up contacts. No ❌ and no ⚠️.

`r3-in-book.png` and `r3-small-scrolled.png` were retaken on 2026-12-29 on the same code, with `100 000 001` for the second contact.

| Check | Result | Notes | Screenshot |
|---|---|---|---|
| In-book row, 320x568, font 2.0 | ✅ | "Jan Kowalski" and "601 234 567" each on one line, tag below; the row fits in the list area | `r3-small-scrolled.png` |
| In-book row, 1080x2400 @420, font 2.0 | ✅ | Tag below; the plain row keeps name and number on one line each, no tag | screenshot not kept |
| In-book and plain rows at font 1.0 | ✅ | Tag on the right; matches the round 2 in-book row by eye | `r3-in-book.png` |
| S14 add Jan Kowalski, tick, add, reopen | ✅ | "Dodaj 1 kontakt", "Dodano 1 klienta. Adresy uzupełnisz przy wizycie.", count 1, "Brak adresu"; reopened row disabled, a tap changes nothing | `r3-in-book.png` |
| S12 refused permission (smoke) | ✅ | "Brak dostępu do kontaktów. Wpisz dane ręcznie albo zezwól na dostęp w ustawieniach telefonu."; no list, no main button, count 0 | |

Not re-run: other criteria, tests, Maestro, `Verify`, landscape. A name too long for one line was not tried.

Logs: no `flutter` lines at warning level or above (info level not read), no overflow stripes on the screenshots viewed; two system warnings about the app (lock contention, orientation change) around the display changes.

Cleanup: all contacts deleted (raw-contact and contact queries return nothing), size, density and font scale back to 1080x2400, 420 and 1.0, `bash tool/qa_stop.sh` exited 0.
