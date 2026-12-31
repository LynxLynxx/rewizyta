# QA: issue #125, product events

Commit under test: 8f931ac (branch with `main` merged in). Android emulator (API 33), local Supabase stack, build from
`bash tool/qa_start.sh --supabase --analytics` (fake key, a host where nothing listens), seeded account. No event reached
PostHog. Events were read from the SDK's queue on the device; `events.jsonl` is that queue at the end of the run.

| S358 step | Result | Seen |
|---|---|---|
| 1. A client added before any answer (+48 601 234 567) | passed | no queue directory, none of the three events |
| 2. `accountAnalytics` switched on | passed | one `app_opened`, `reminder_sent`: false |
| 3. A second client with a last visit | passed | one `client_added`, no `visit_recorded` |
| 4. A visit recorded on that card | passed | one `visit_recorded` |
| 5. No name, phone or address in the events | passed | a search of the queue for both clients' values: no hit |
| Return on the next day: app in the background, device date +1 day, back | passed | one new `app_opened` |
| Second return on that day | passed | no new event |
| 6. Switch off, a third client added | passed | no new event |

The device date was restored after the return check. `sync_round_trip_test.dart` against the local stack: 20 passed.
