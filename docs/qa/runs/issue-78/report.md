# QA report: issue #78, pick trades on the first-run screen (round 1)

**Verdict:** every acceptance criterion and design point checked passed; no failures found.

Branch `issue/78-first-run-trades`, commit `25788da`. Android emulator `emulator-5580` (1080x2400, 420 dpi), debug build without `.env`, driven with Maestro (hierarchy) and adb.

## Failures

None.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| More tab: last row "Pierwsze uruchomienie" after "Konto"; opens without tab bar; system back returns to More | ✅ | Seen on screen | `r1-wiecej.png`, `r1-wiecej-after-back.png` |
| S3: heading, label, three unselected chips, both buttons; "Zaczynamy" disabled until a selection; multi-select; second tap unselects | ✅ | Tapping the disabled button did nothing. Picked two, unpicked one | `r1-onboarding-unselected.png`, `r1-onboarding-two-picked.png`, `r1-onboarding-selected.png` |
| S4: chimney and boiler, "Zaczynamy" opens "Dziś"; catalogue has those two trades with services, no gas | ✅ | "KOMINIARZ" (3 services), "SERWISANT KOTŁÓW" (1) | `r1-s4-dzis.png`, `r1-s4-catalog.png` |
| S5: empty app, "Pomiń" opens "Dziś"; catalogue has all three trades | ✅ | After `pm clear` | `r1-s5-dzis.png`, `r1-s5-catalog.png`, `r1-s5-catalog-scrolled.png` |
| S6: owned trades shown selected, taps change nothing; adding gas keeps the others | ✅ | Owned chips reported disabled and selected. No duplicated trades or services afterwards | `r1-onboarding-owned.png`, `r1-onboarding-owned-after-tap.png`, `r1-onboarding-owned-plus-gas.png`, `r1-s6-catalog.png`, `r1-s6-catalog-scrolled.png` |
| S7: `submit()` copies only new picks; nothing new still finishes | ✅ | Cubit test, both cases pass | |
| S8: errors emitted, no `finished`, `isSaving` false; repeat calls while saving ignored | ✅ | Cubit test, cases pass | |
| `flutter test test/onboarding_cubit_test.dart` | ✅ | Exit 0, 11 tests | |
| `flutter test test/pages/onboarding test/pages/more` | ✅ | Exit 0 | |
| Project facts `Verify` | ✅ | Exit 0; tree clean afterwards | |
| Interface: cubit, state, signal | ✅ | Read in source. `toggleTrade` is also ignored while saving (an addition to the listed contract) | |
| `ownedTrades` holds non-null templates of `watchTrades().first` | ✅ | Read in source; matches S6 on screen | |
| On `finished` the page calls `TodayRoute().go` | ✅ | Read in source; "Dziś" opened after both buttons | |
| `OnboardingRoute` top-level, opened with `push` | ✅ | Read in source; no tab bar and back works | |
| `docs/APP_FLOW.md` rows for `/onboarding` and `/more` | ✅ | Both rows match what was seen | |
| Design: layout | ✅ | `paper` background, no app bar or tab bar, 16 dp side padding, buttons pinned at the bottom under a thin `line` border | `r1-onboarding-unselected.png` |
| Design: heading and label | ✅ | Large left-aligned heading wrapping to two lines, small label above the chips | `r1-onboarding-unselected.png` |
| Design: chips | ✅ | Wrapping row, 8 dp gaps, 50 dp high, no tick. Colours sampled: unselected white with `#DAD5CB`, selected `#FDF1E6` with `#1D1C1A`. Selected labels visibly bolder. Corner straight edges begin 22 to 25 px from the chip corner, consistent with a 10 dp (26 px) radius | `r1-onboarding-selected.png` |
| Design: heading style is exactly `headlineMedium` | ⏭️ | A style token cannot be settled from pixels | |
| Design: selected label weight is exactly 600 | ⏭️ | The exact weight cannot be settled from pixels | |
| Design: owned chip keeps the selected look | ✅ | Looks the same as a picked chip, not faded | `r1-onboarding-owned.png` |
| Design: buttons | ✅ | Full-width primary "Zaczynamy"; underlined full-width "Pomiń", 48 dp high | `r1-onboarding-selected.png` |
| Design: listed differences from the prototype | ✅ | Several selectable; no name or phone fields, progress bars or step counter | `r1-onboarding-selected.png` |
| Design: Figma comparison | ⏭️ | No design linked; compared with the issue text above | |

## Extra checks

- Font scale 2.0 on a shortened 1080x1600 display: the content scrolls and the buttons stay at the bottom (`r1-onboarding-large-text.png`, `r1-onboarding-large-text-scrolled.png`). Display settings were reset afterwards. In the scrolled shot the heading is cut off at the top, directly under the enlarged status-bar clock, with almost no space between them. This was seen only with the forced display size and font scale; the cause was not determined, and it is not counted as a failure.
- Reopening with all three trades owned shows all chips selected; "Pomiń" opens "Dziś" and the catalogue is unchanged (`r1-onboarding-all-owned.png`).
- App logs (`flutter` warnings and `AndroidRuntime` errors): nothing during the flows.
- Taps and system back were sent with `adb shell input`; Maestro was used to read the screen, not to run flows. Logs were read at warning level and above.
- The emulator was stopped with `bash tool/qa_stop.sh`.
