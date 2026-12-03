---
name: maestro-flows
description: Write, extend or debug the Maestro end-to-end flows of the Rewizyta Flutter app (apps/mobile/.maestro). Use when a journey from docs/APP_FLOW.md needs a flow, when a flow fails or is flaky locally or in the e2e workflow, when a selector does not match, or when a widget change breaks a flow.
---

# Maestro flows in this repo

Flows live in `apps/mobile/.maestro/`, one YAML file per journey of
`docs/APP_FLOW.md`. Read `clients.yaml` before writing a new one: it shows every
convention below in use.

## Run

```bash
melos run e2e                                   # build the debug APK, install, run every flow
cd apps/mobile && maestro test .maestro/clients.yaml   # one flow, app already installed
maestro hierarchy                               # what Maestro can see on the current screen
maestro studio                                  # try selectors interactively
```

Android only (emulator or phone over ADB; `ANDROID_SERIAL` picks one). CI is
`.github/workflows/e2e.yml`, which pins the Maestro version and its checksum;
when a command here needs a newer Maestro, bump both there.

## Rules of this repo

1. **Start from an empty database**: `launchApp` with `clearState: true`, then
   `extendedWaitUntil` on the first screen's text with a 30 s timeout (a cold
   debug build on a CI emulator is slower than `assertVisible` waits). The app
   is offline-first, so a flow needs no backend, mock server or login.
2. **Select by what a screen reader hears, never by id.** Maestro reads
   Flutter's merged semantics tree. The app has no test ids and gets none: a
   selector that does not match means a label is missing, which is an
   accessibility bug to fix in the widget.
   - A form field is `label\nplaceholder`: `tapOn: "(?s)Telefon.*"`.
   - A list tile is its lines merged: `"(?s)Jan Kowalski.*"`.
   - A tab or segment merges its label with state text: `"(?s)Klienci.*"`.
   - Selectors are regular expressions matched against the whole text: escape
     dots in dates (`14\\.10\\.2026`) and wrap with `(?s).*text.*` to match inside
     a merged node.
3. **Type ASCII only.** Maestro's Android driver cannot type Polish letters.
   Assert Polish text freely; type `Lesna`, not `Leśna`.
4. **The strings are the Polish ones from `app_pl.arb`.** A copy change breaks
   the flow that asserts it; update both in the same change.
5. **Header comment** on every flow: the journey it covers, that it starts from
   an empty database, and anything deliberately left to widget tests.
6. **Fixture data**: the phone number is `601234567`, the client is invented.
   Nothing real (hard rule 5).

## Patterns that help

- **Scroll before you tap** anything below the fold: `scrollUntilVisible` with
  `element:`, then `tapOn`. `hideKeyboard` first if the keyboard covers it.
- **Tap a part of a merged row** when its centre is another control:
  `tapOn: {text: "...", point: "20%,20%"}`.
- **Two similar elements**: prefer a relative selector (`below:`, `above:`,
  `rightOf:`, `childOf:`, `containsChild:`) over `index:`; an index breaks when
  the order changes.
- **State**: `enabled`, `checked`, `selected` and `focused` can be part of a
  selector (`tapOn: {text: "Zapisz", enabled: true}`).
- **Time-dependent screens**: do not assert today's date or hour. Match around
  it (`"\\d\\d:00"`, `"(?s).*, 1 wizyt.*"`) and say why in a comment.
- **Optimistic UI**: the write is local, so the result must be visible at once.
  A plain `assertVisible` is right; a long timeout would hide a regression.
- **Shared steps** used by three or more flows go in a sub-flow
  (`runFlow: flows/<name>.yaml`); until then, repeat them.
- **`optional: true`** only for something that truly may not appear (a system
  permission dialog). On anything else it turns a failure into a silent pass.
- **Scripts** (`runScript`) run on GraalJS: `var` only, no `async`/`await`, no
  `fetch()`; use `http.get()` / `http.post()`, `json(response.body)` and
  `output.NAME`. No flow needs one today.

## When a flow fails

| Symptom | Usual cause | Fix |
|---|---|---|
| Element not found, but it is on screen | The text is merged with a neighbour, or the widget has no label | `maestro hierarchy`; widen the regex or add the semantics label |
| Element not found after typing | The keyboard covers it | `hideKeyboard`, then `scrollUntilVisible` |
| Tap lands on the wrong control | The centre of a merged row is a button | `point:` or a narrower selector |
| Passes locally, fails in CI on the first assert | Cold start is slower there | `extendedWaitUntil` with the 30 s timeout |
| Text typed with missing letters | Non-ASCII input | Type ASCII |
| Passes but did nothing | `optional: true` on a required step | Remove it |
| Second run fails where the first passed | State left over | `clearState: true` is missing |

In CI, the `maestro-debug` artifact of the failed run has the screenshots and
the hierarchy at the point of failure.

## Not used here

Maestro Cloud, the Maestro MCP server and test-id selectors. iOS flows wait
until the iOS build exists (note for then: `clearState` does not clear the
Keychain).

---

Selector, GraalJS and troubleshooting notes adapted from
`tovimx/maestro-mobile-testing-skill` (MIT), rewritten for a Flutter app.
