# QA, issue 117

Android emulator, debug build against the local Supabase stack, seeded account (S296, S297, history
rows); debug build without a backend (`clients.yaml`).

| Check | Result |
|---|---|
| S296: `clientExport` on the seeded client opens the share sheet; the ZIP has 12 files and `clients.json` holds that client only | ✅ |
| S297: offline, `clientExport` is disabled with `errorOffline`; online again it works | ✅ |
| History reminder rows without `clientSms`, font scale 1.0 and 2.0 | ✅ |
| `apps/mobile/.maestro/clients.yaml` | ✅ |

The reminder rows were inserted into the local database by hand; the seed has none.

![client card](client-card-export.png)
![share sheet](share-sheet.png)
![offline](export-offline.png)
![history](client-history-reminders.png)
![history, large font](client-history-reminders-large-font.png)
