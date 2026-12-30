# QA report, issue #91: the QA build against the local Supabase stack

2026-12-30, emulator `rewizyta_qa` (`emulator-5580`), by the implementing worker. Commit under test:
`chore(dev): run the QA build against the local Supabase stack (#91)`, before the merge of `main`.
No screenshots are committed: the change adds no screen, and the screens of the app are in Polish.

The local database held only the seed before `supabase db reset`, so no dump was taken.

| Scenario | Result | How |
|---|---|---|
| S24 | passed | `bash tool/qa_start.sh --supabase` exited 0 with `emulator-5580` on stdout; `adb reverse --list` showed `tcp:54321`. `signInTitle` opened. After signing in with the account from `supabase/seed.sql`, `restoreTitle` showed, then `todayTitle` with three visits. The client list showed a count of eight and eight rows. |
| S25 | passed | Added a client with `clientsAdd`, `clientFormName`, the phone field (`601234567`) and `clientFormSave`. `supabase db query --local "select count(*) from public.clients where deleted_at is null"` returned 9 at the first poll. |
| S26 | passed | With Docker already stopped: `bash tool/qa_stop.sh`, then `bash tool/qa_start.sh`. `todayTitle` opened with `todayEmpty` and no sign in. `maestro --device emulator-5580 test apps/mobile/.maestro/clients.yaml` exited 0. |

Where the app differs from the scenario text:

- S25 names only the name field. `clientFormSave` stays disabled until the phone field holds at
  least nine digits (`ClientFormState.canSave`), so the fixture number was entered too.
- S24 and S26 met no first-run screen or new-account gate.

## Checks without the emulator

| Check | Result |
|---|---|
| `bash -n tool/qa_start.sh` (bash 3.2) | exit 0 |
| `bash tool/qa_start.sh --nonsense`, and `--supabase x` | usage line, exit 2, no build |
| `--supabase` with the stack down | one line naming `supabase start` and `supabase db reset`, exit 1, no build |
| `--supabase` with a stub `supabase` on `PATH` giving a `https://` `API_URL`, or a loopback address followed by another host | refused, exit 1, no build |
