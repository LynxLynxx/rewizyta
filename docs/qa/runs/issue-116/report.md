# QA report, issue #116, round 1

Verdict: S98, S99 and S100 pass on emulator-5580, and no defect was seen on the Account screen.

Branch `LynxLynxx/issue-116-account-export`, commit `faa36d1`. Android emulator, debug build. S98 to S100 ran against
the local Supabase stack with the public seed account.

## Failures

None.

## Warnings

- ⚠️ Signing in (Part B setup, outside the criteria of #116) worked only on the third attempt. 1) A Maestro flow that typed both fields, called `hideKeyboard` and tapped the button failed at the last step, and the emulator then showed the launcher. 2) A second flow (type both fields, `pressKey: Enter`) reported every step as completed, but the e-mail field was filled, the password field was empty and the sign-in button disabled. 3) Tapping the password field and typing with `adb shell input`, then the keyboard's confirm key, signed in. Expected: signed in on the first attempt. Cause not established; it may be the test driver, but no log was read at that point, so an app fault or crash is not ruled out. No screenshot kept.

`adb -s emulator-5580 logcat -d -s flutter:V AndroidRuntime:E` was empty after the export and offline steps; other log tags were not read.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S98: export opens the share sheet with a ZIP of 20 files | ✅ | `unzip -Z1 /tmp/export.zip`: `.json` and `.csv` for each of `appointments`, `clients`, `devices`, `equipment`, `profiles`, `reminders`, `service_types`, `trades`, `visit_items`, `visits`. `unzip -tq` reports no errors. `run-as ... ls -R cache` gives the name `rewizyta-2026-12-31.zip`, matching `shell date +%F`; the sheet shows it shortened to `rewizyta-20…-12-31.zip`. After Back: no error, button enabled. `/tmp/export.zip` deleted; file contents never printed. | [sheet](r1-share-sheet.png), [closed](r1-share-closed.png) |
| S99: restart removes the export folders | ✅ | Before `am force-stop` and `am start`: one ZIP in each of `cache/export` and `cache/share_plus`. After: `ls -R cache` shows an empty folder. | - |
| S100: offline disables, online enables, without leaving the screen | ✅ | `svc wifi disable` and `svc data disable`: `accountExport` has `enabled=false` in `maestro hierarchy`, `errorOffline` under it, a tap opens nothing. After `enable`: enabled, text gone, tap opens the share sheet (`ChooserActivity`). Wi-Fi and data were re-enabled. | [offline](r1-s100-offline.png), [back online](r1-s100-back-online.png), [sheet](r1-s100-share-after-online.png) |
| Account layout: button and lead sentence above sign out | ✅ | Order: intro, `accountExport`, lead sentence, `accountSignOut`. Offline, `errorOffline` sits between the button and the lead sentence. Command: `maestro --device emulator-5580 hierarchy`, `adb -s emulator-5580 exec-out screencap -p`. | [online](r1-account-online.png) |
| Leaving the screen during an export | ⏭️ | Not required for this round. | - |
| Progress state, unsent-changes dialog, other failure snackbars, Settings text, Verify, docs | ⏭️ | Outside the scope of this round (S98 to S100). | - |
| Design: Account | ⏭️ | No design linked. | - |

Teardown: `bash tool/qa_stop.sh` ran once per start; `adb devices` then listed no `emulator-5580`. Before the second stop, `settings get global wifi_on` and `mobile_data` both read 1.

# Separate: S197 of issue #201

Plain build (`bash tool/qa_start.sh`, no backend, no PostHog key), same commit.

| Scenario | Result | Notes | Screenshot |
|---|---|---|---|
| S197: no analytics switch, sign-out still there | ✅ | The whole Account screen fits without scrolling: no `accountAnalytics` row or hint, `accountSignOut` present. Command: `maestro --device emulator-5580 hierarchy`, `adb -s emulator-5580 exec-out screencap -p`. | [account](r1-s197-account-no-backend.png) |
| Observed: export without a backend | ✅ | The button is enabled; a tap shows the snackbar `errorOffline`. | [snackbar](r1-s197-export-tap.png) |

# App in the background (second round, commit 7cc935d)

Run by the worker on emulator-5580 against the local Supabase stack, not by an independent QA agent. The export was
held by pausing the local edge runtime container around the tap, then released while the app was behind the launcher.

| Check | Result | Notes |
|---|---|---|
| Plain export | ✅ | The share sheet opens with `rewizyta-2026-12-31.zip`. |
| Home during the export | ✅ | 12 s after the release the launcher is on top, no sheet, and `ls -R cache` is empty. |
| Return to the app | ✅ | The sheet opens. After closing it no second sheet appears, there is no error and the button is enabled. |
| Second export | ✅ | The sheet opens again. |

`adb -s emulator-5580 logcat -d -s flutter:V AndroidRuntime:E` showed no lines.
