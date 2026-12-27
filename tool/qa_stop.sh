#!/usr/bin/env bash
# Stops the emulator tool/qa_start.sh started, and no other. Exits 0 when there
# is nothing to stop.
set -euo pipefail
cd "$(dirname "$0")/.."

adb="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
avd=rewizyta_qa
device=emulator-5580
pid_file=build/qa/emulator.pid
pid=$(cat "$pid_file" 2>/dev/null || true)

# Whatever sits on the port is ours only if it says it runs the QA AVD.
on_adb() {
  [ "$("$adb" -s "$device" emu avd name 2>/dev/null | tr -d '\r' | head -n 1)" = "$avd" ]
}
# The command line check guards against a stale pid file whose pid was reused.
alive() {
  [ -n "$pid" ] && [[ "$(ps -p "$pid" -o command= 2>/dev/null || true)" == *"$avd"* ]]
}
wait_gone() {
  local _
  for _ in $(seq 30); do
    alive || on_adb || return 0
    sleep 1
  done
}

# adb keeps listing a killed emulator as offline for a moment; get-state says
# "not found" only once it has left `adb devices`.
listed() {
  [[ "$("$adb" -s "$device" get-state 2>&1)" != *"not found"* ]]
}

stopped=
if on_adb; then
  stopped=1
  "$adb" -s "$device" emu kill >&2 || true
  wait_gone
fi
# Still booting (not on adb yet), or `emu kill` did not take.
if alive; then
  stopped=1
  kill "$pid" || true
  wait_gone
fi
if alive; then
  kill -9 "$pid" || true
  wait_gone
fi
if alive || on_adb; then
  echo "qa_stop: the QA emulator ($device) is still running" >&2
  exit 1
fi
if [ -n "$stopped" ]; then
  for _ in $(seq 30); do
    listed || break
    sleep 1
  done
  if listed; then
    echo "qa_stop: $device is still listed by adb" >&2
    exit 1
  fi
fi
rm -f "$pid_file"
