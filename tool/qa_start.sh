#!/usr/bin/env bash
# Starts the app for QA on a dedicated Android emulator: debug build without .env
# (so offline, no-op adapters), empty database, left open on the first screen.
# The last stdout line is the device id; everything else goes to stderr.
# Needs the generated code (melos run gen / l10n). Stop with tool/qa_stop.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
emulator="$sdk/emulator/emulator"
adb="$sdk/platform-tools/adb"
avdmanager="$sdk/cmdline-tools/latest/bin/avdmanager"
avd=rewizyta_qa
port=5580
device="emulator-$port"
image='system-images;android-33;google_apis;arm64-v8a'
app=org.rsapps.rewizyta
apk=apps/mobile/build/app/outputs/flutter-apk/app-debug.apk
log=build/qa/emulator.log
pid_file=build/qa/emulator.pid

fail() { echo "qa_start: $*" >&2; exit 1; }
fail_boot() { tail -n 30 "$log" >&2; fail "$1; see $log, then run bash tool/qa_stop.sh"; }
# Never call adb without this: a phone or another emulator may be connected.
adb_qa() { "$adb" -s "$device" "$@"; }

main() {
  local tool pid i running packages
  for tool in "$emulator" "$adb" "$avdmanager"; do
    [ -x "$tool" ] || fail "missing Android SDK tool: $tool"
  done

  # Empty when nothing on the port answers.
  running=$(adb_qa emu avd name 2>/dev/null | tr -d '\r' | head -n 1 || true)
  if [ -n "$running" ] && [ "$running" != "$avd" ]; then
    fail "$device is taken by another AVD, $running; close that emulator first"
  fi
  pid=$(cat "$pid_file" 2>/dev/null || true)
  if adb_qa get-state >/dev/null 2>&1 ||
    { [ -n "$pid" ] && [[ "$(ps -p "$pid" -o command= 2>/dev/null || true)" == *"$avd"* ]]; }; then
    fail "the QA emulator ($device) is already up; run bash tool/qa_stop.sh first"
  fi

  [ -d "$sdk/${image//;//}" ] ||
    fail "system image not installed; run: $sdk/cmdline-tools/latest/bin/sdkmanager '$image'"
  if ! "$avdmanager" list avd -c | grep -x "$avd" >/dev/null; then
    echo no | "$avdmanager" create avd -n "$avd" -d pixel_6 -k "$image"
  fi

  (cd apps/mobile && flutter build apk --debug)

  # These emulator flags and the waits below passed together on a loaded machine;
  # which of them mattered was not isolated.
  mkdir -p build/qa
  nohup "$emulator" -avd "$avd" -port "$port" -no-snapshot -gpu swiftshader_indirect \
    -memory 4096 -cores 4 </dev/null >"$log" 2>&1 &
  pid=$!
  echo "$pid" >"$pid_file"

  SECONDS=0
  until [ "$(adb_qa shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
    kill -0 "$pid" 2>/dev/null || fail_boot "the emulator exited during boot"
    [ "$SECONDS" -lt 300 ] || fail_boot "no boot within 300 s"
    sleep 2
  done

  adb_qa shell settings put global hide_error_dialogs 1
  for i in window_animation_scale transition_animation_scale animator_duration_scale; do
    adb_qa shell settings put global "$i" 0
  done
  sleep 60

  # An update would keep the database; a new AVD has nothing to uninstall.
  packages=$(adb_qa shell pm list packages | tr -d '\r')
  if [[ $'\n'"$packages"$'\n' == *$'\n'"package:$app"$'\n'* ]]; then
    adb_qa uninstall "$app"
  fi
  adb_qa install "$apk"
  adb_qa shell am start -W -n "$app/.MainActivity"
  sleep 30
  adb_qa shell pidof "$app" >/dev/null || fail "$app is not running 30 s after launch"
}

main >&2
echo "$device"
