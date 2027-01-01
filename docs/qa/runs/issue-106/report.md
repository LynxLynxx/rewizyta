# Issue #106: background sync on the emulator

2026-12-31, `emulator-5580` (API 33), debug build of `6cafde2` against the local stack
(`supabase db reset`, the seed account). `main` was merged once more after this run.

| Scenario | Result | Evidence |
|---|---|---|
| S183 | passed | Signed in: `dumpsys jobscheduler` lists one `SystemJobService` job for the app. After the sign-out the registered jobs list none; only its history sections still name the old runs. |
| S184 | passed | Below. |
| S185 | passed | The app stayed open for more than 20 minutes and answered taps. Runs at 23:09 and 23:24 ended with `SUCCESS`; the log has no `database is locked`. |
| Extra: a call during a run | passed | Below. |

## S184

1. `adb reverse --remove tcp:54321`, then a client added in the app.
2. Home, `am kill` at 23:31:25; `pidof` printed nothing; the server had 8 clients.
3. `adb reverse tcp:54321 tcp:54321` at once. The app was not opened.
4. The periodic run started a new process at 23:41:42, `sync_push` answered 200 at 23:41:45, and the server
   had 9 clients.
5. Opened afterwards: the client is there and the account is still signed in.

![The client list after opening the app](s184-opened.png)

## A call during a run

The app was killed, and a call from `+48 601 234 567` was placed as the periodic run started (23:58:24). The
call was screened at 23:58:25, the card showed the clients with that number, and the run ended with `SUCCESS`
at 23:58:27. No lock or error lines in the log.

![The caller card during a background run](call-during-run.png)

## S183 after the sign-out

![The sign-in screen](s183-signed-out.png)

## How the runs were triggered

Every run is one WorkManager started by itself: at the registration and then every 15 minutes. No job was forced
from `adb`.

## Not checked

- A real phone: battery saving, the savers some makers add, standby and a restart.
- A release build.
- A starting app stopping a run that is under way (the order is covered by tests only).
