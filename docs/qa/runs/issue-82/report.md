# QA report, issue #82, round 1

**Verdict:** every checked criterion passes on the QA emulator (emulator-5580, Android 13, debug build without an env file); no failures, no warnings.

Branch `issue/82-client-source`, commit `5ad4746`. UI texts are named by their `app_pl.arb` key.

## Failures

None.

## Warnings

None. Logcat was read at the end of the run only; the retained buffer held no Flutter warnings, errors or crashes. Earlier lines may have been rotated out.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| Both steps: two progress bars, `onboardingStep` with current step and total 2 | ✅ | Step 1: first bar in accent, second in line colour. Step 2: both in accent. | [step 1](r1-step1.png), [step 2](r1-step2.png) |
| Choice card styling | ✅ | Selected: selected background with a dark border. Unselected: white with a line border. No radio icon, label left aligned with the hint below. Measured at 420 dpi: cards 72 dp high, 14 dp apart, 1.5 dp border; size unchanged when the selection moves. | [contacts selected](r1-step2.png), [manual selected](r1-step2-manual.png) |
| Step 1 main button is `onboardingNext`, it saves and opens step 2 | ✅ | Disabled until a trade is picked. The picked trade was still selected after returning. | [step 1](r1-step1.png), [step 2](r1-step2.png) |
| `onboardingSkip` leaves for the Today tab | ✅ | Lands on `todayTitle`. | [after skip](r1-after-skip.png) |
| Step 2 texts: `onboardingSourceTitle`, `onboardingSourceHint`, `onboardingStart`, `back`, two choices with hints, contacts selected at first | ✅ | The accessibility tree also reports the selected choice as selected, and the other one as not selected. | [step 2](r1-step2.png) |
| S18: `back` and system back return to step 1, saved trades selected and locked | ✅ | Both ways checked. Tapping the saved trade did not deselect it. | [after system back](r1-step1-after-system-back.png) |
| S19: `onboardingStart` with contacts opens the import sheet, `cancel` leaves step 2 as it was | ✅ | With permission already granted the sheet opened directly. On cleared app data the system permission dialog appeared over the sheet and was allowed. | [permission](r1-permission.png), [after cancel](r1-step2-after-cancel.png) |
| Manual entry: `onboardingStart` opens the new-client form | ✅ | `clientFormNewTitle`. | [step 2, manual](r1-step2-manual.png), [form](r1-newclient.png) |
| Manual entry: saving lands on the Clients tab | ✅ | The saved client is listed on `clientsTitle`. | [after save](r1-after-save.png) |
| Manual entry: going back lands on the Clients tab | ✅ | Checked with system back and with the form's `back` control. | seen, screenshot not kept |
| Successful import from step 2 lands on the Clients tab with `contactsImportAdded` | ✅ | Run on the emulator with a temporary test contact holding the fixture number; the contact was deleted afterwards. | [sheet](r1-contacts-list.png), [after import](r1-after-import.png) |
| S1: `maestro --device emulator-5580 test apps/mobile/.maestro/onboarding.yaml` | ✅ | Exit code 0. The form offers `catalogServiceTypeGasInstallationCheck` and not `catalogServiceTypeChimneyInspection`. | [form](r1-newclient.png) |
| Design: first run, step 1 | ⏭️ | No design linked (no Figma file). Against the issue's description, bars, label and layout match by eye. | [step 1](r1-step1.png) |
| Design: first run, step 2 | ⏭️ | No design linked (no Figma file). Against the issue's description: cards (see the card row), bars, mono label, heading, hint, primary button and underlined `back` match by eye. | [step 2](r1-step2.png), [manual selected](r1-step2-manual.png) |

## Notes

- After `onboardingSkip` on an empty app, reopening the first run shows all three trades selected. `docs/APP_FLOW.md` describes this (skip seeds the whole catalogue). [Screenshot](r1-reentry-after-skip.png)
- The step 1 profile fields are not shown, as expected for a phone with no profile.
- Not part of this round: the other command criteria (cubit test, `test/pages/onboarding`, the semantics widget test, `Verify`).
