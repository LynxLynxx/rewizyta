# QA report, issue #77 (round 1)

**Verdict:** every acceptance criterion passed; a few were checked with stubs or by reading the script, as marked below.

Branch `issue/77-project-facts-qa-scripts`, commit `d07545c`.

## Failures

None.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| `## Project facts` between `## Commands` and `## Hard rules`, exactly the listed fields | ✅ | The non-empty lines of the section are identical to the issue's list (diff). | |
| `tool/` row of "Repo map" names `qa_start.sh` and `qa_stop.sh` | ✅ | | |
| Script header: bash, `set -euo pipefail`, no arguments, bash 3.2 | ✅ | All runs used bash 3.2.57. Neither script reads arguments (by inspection). | |
| `qa_start.sh` exits 0, last stdout line `emulator-5580` | ✅ | Exit 0; stdout is that one line. | |
| App left open on Dziś with the empty state "Wolne." | ✅ | "Wolne." / "Zadzwoń do kogoś z listy terminów i umów wizytę na ten dzień." / "Otwórz terminy". | `r1-dzis.png`, `r1-dzis-after-restart.png` |
| Empty database on a repeat start | ✅ | After `clients.yaml` had added a client, the next start uninstalled and reinstalled the app; Dziś showed "Wolne." and Klienci "Nie masz jeszcze klientów.". | `r1-klienci-empty.png` |
| SDK tools from `ANDROID_HOME`, not `PATH`; a missing one is named | ✅ | Each of the three removed in turn: exit 1 with its path. With failing `adb` / `emulator` / `avdmanager` shims first on `PATH` the start succeeded; the only shim call was one `adb version`, which the script does not make (the script's trace shows full SDK paths). | |
| Own AVD `rewizyta_qa`, created if missing with `pixel_6` and the API 33 image | ✅ | Run with an empty temporary `ANDROID_AVD_HOME`: the AVD was created; its config shows `pixel_6` and `android-33/google_apis/arm64-v8a`. A second, full start on that new AVD exited 0 and showed "Wolne.". No other AVD was started or changed. | |
| Image not installed: non-zero exit, prints the `sdkmanager` command | ✅ | Checked with a stub SDK without `system-images`: exit 1, full `sdkmanager 'system-images;android-33;google_apis;arm64-v8a'` command. | |
| Order: build, boot with the flags, wait for boot, settings, 60 s, uninstall, install, launch, 30 s | ✅ | Seen in a `bash -x` trace in that order (60 s and 30 s waits included); no `--dart-define-from-file`. On the new AVD, with the app absent, no uninstall ran and the install succeeded. The running process had all five flags; all four global settings read back as specified (`1`, `0`, `0`, `0`). PID file and log present. | |
| Boot limit 300 s, then non-zero exit with the end of the log | ✅ | A stub emulator that never boots: exit 1 after 312 s total (build included), "no boot within 300 s". The stub wrote nothing, so the log tail was empty. An emulator that dies during boot also exits 1 and prints the log tail. | |
| Every `adb` call names `-s emulator-5580` | ✅ | By inspection of both scripts, and confirmed in the trace and stub logs. No phone or second emulator was connected. | |
| Comment about flags and waits not being isolated | ✅ | By inspection (`tool/qa_start.sh`). | |
| Second start while up: non-zero, says to run `qa_stop.sh`, leaves the emulator alone | ✅ | Exit 1, "the QA emulator (emulator-5580) is already up; run bash tool/qa_stop.sh first". Same PID, device still listed, app still running. | |
| `qa_stop.sh` exits 0, `emulator-5580` gone; kills the PID if adb was never reached | ✅ | Real emulator: exit 0, gone from `adb devices`, process gone (also when stopped mid-boot, while adb listed it as offline). Stub emulator that never reached adb: the PID-file process was killed, exit 0. | |
| Nothing running: exit 0; never stops another emulator | ✅ | Exit 0 twice with nothing running. "Another emulator" was simulated (stub adb reporting another AVD name on the port, PID file pointing at an unrelated process): no kill sent, process left alive, exit 0. | |
| `maestro ... test apps/mobile/.maestro/clients.yaml` exits 0 after `qa_start.sh` | ✅ | Exit 0, first try. No `flutter` warnings or `AndroidRuntime` errors in logcat afterwards. | |
| `Verify` exits 0 | ✅ | Exit 0; the working tree stayed clean (format changed nothing). | |
| `melos run secrets` exits 0 | ✅ | Exit 0, "no leaks found". | |
| Design | ⏭️ | No design linked (`Design: none`). | |

The QA emulator was stopped at the end; `adb devices` lists nothing.
