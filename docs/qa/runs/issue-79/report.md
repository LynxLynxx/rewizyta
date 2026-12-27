# QA report: issue #79, business details on the first-run screen

**Verdict:** every criterion that can be checked passed; the business fields themselves were **not seen on a device** (the QA build has no profile), only by widget and cubit tests.

Branch `issue/79-first-run-details`, commit `89088c1`, round 1. Android emulator `emulator-5580`, debug build without `.env`.

## Failures

None.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S11: no fields or hint on the screen opened from "Więcej" | ✅ | "Firma", "Imię i nazwisko", "Telefon do klientów" and "Te dane trafią do podpisu w SMS-ach do klientów." are not in the element tree | r1-onboarding.png |
| S11: pick a trade, tap "Zaczynamy", "Dziś" opens | ✅ | Picked "Kominiarz"; "Zaczynamy" became enabled and opened "Dziś" | r1-onboarding-picked.png, r1-dzis-after-start.png |
| With a profile: hint, three fields with their hints, above the trades, start with the profile's values, phone formatted | ✅ | By test only: page test "with a profile the hint and fields sit above the trades", cubit test "init fills the fields from the profile, with the phone formatted". Not seen on a device | |
| S9: `submit()` saves the three typed values, the rest from the profile read again | ✅ | Cubit test "submit saves the typed values over the profile as it is now, then copies" | |
| Profile saved before trades are copied; all three fields may be blank | ✅ | Same test (`verifyInOrder`) and "all three fields may stay blank" (mocked service) | |
| S10: invalid phone shown on the field, nothing copied or signalled, next edit clears it | ✅ | Cubit test "an invalid phone stays on the field until the next edit", page test "an invalid phone is said under its field" | |
| Without a profile `submit()` never saves it; `skip()` never saves it | ✅ | Cubit tests "without a profile submit never saves it", "skip never saves the profile" | |
| Owner requirement: a failed owned-trades read disables picking and start, skip works | ✅ | By test only: cubit test "after a failed trades read nothing can be picked or started, but skip works", page test "after a failed trades read only skip works" | |
| `flutter test test/onboarding_cubit_test.dart` (in `packages/rewizyta_blocs`) | ✅ | exit 0, 21 tests | |
| `flutter test test/pages/onboarding` (in `apps/mobile`) | ✅ | exit 0, 11 tests | |
| `Verify` command from Project facts | ✅ | exit 0; no tracked file changed afterwards | |
| Interface: constructor, `update`, new state fields | ✅ | Declarations match the issue; both test files use them and pass (exit 0) | |
| `docs/APP_FLOW.md`: `/onboarding` row | ✅ | Lists the three fields and says they are left out without a profile | |
| Design: without a profile, trades follow the heading as in #78; bottom button area unchanged | ✅ | Matches `../issue-78/r1-onboarding-unselected.png` by eye; only the clock differs | r1-onboarding.png |
| Design: with a profile (hint style, field fill, border, radius, height, mono phone font, spacing) | ⏭️ | Not seen on a device. The page test covers order, texts and a 50 px minimum height only | |
| Design: Figma | ⏭️ | No design linked | |

App logs: no `flutter` warnings after the first screen, the first-run screen or "Zaczynamy"; no `E/flutter` or `FATAL EXCEPTION` lines.

## Environment note

The QA emulator started with font scale 2.0 and a 1080x1600 size override, probably left from an earlier run (`tool/qa_start.sh` does not reset them). The first look was taken that way (`r1-onboarding-large-text.png`: heading and buttons intact, chips continue below the fold; not scrolled). Both settings were then reset to the defaults, and the S11 checks above were done at the defaults. The AVD was left at the defaults. The app was stopped with `tool/qa_stop.sh` (exit 0).
