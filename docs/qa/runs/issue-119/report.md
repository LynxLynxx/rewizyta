# QA run for issue #119

Run on 2027-01-01 on the QA emulator (Android 13) against the local Supabase stack, app code at
`051b49f`. UI texts are named by their ARB keys.

| Scenario | Result | Evidence |
|---|---|---|
| S360 step 1: `accountExport` closes the sheet, the share sheet opens | passed | [share sheet](s360-1-share.png) |
| S360 step 2: right password, wrong word, the button stays disabled | passed | [wrong word](s360-2-wrongword.png) |
| S360 step 3: wrong password, the word in lower case without Polish letters | passed, `accountPasswordWrong` | [wrong password](s360-3-wrongpassword.png) |
| S360 step 4: right password | passed, sign-in screen with `accountDeleted` | [while deleting](s360-4-deleting.png) |
| S360 step 5: the user count on the server is 0 | passed | `supabase db query --local` |
| S360 step 6: the old sign-in is refused; after a restart the sign-in screen | passed, `errorAuthInvalidCredentials` | [refused](s360-6.png) |
| S361 step 1: functions stopped | passed, `errorDeletionUnconfirmed`, the sheet stays, the 8 clients are still there | [unconfirmed](s361-1-unconfirmed.png) |
| S361 steps 2 to 4: deleted on the server, the same password again | passed, sign-in screen with `accountDeleted` | [deleted](s361-3-deleted.png) |
| S362: the next account on the same phone | passed, first-run screen without `restoreOtherAccountTitle`, no clients | [first run](s362-1.png), [clients](s362-2.png) |

Also captured: [Account screen](account.png), [sheet](sheet.png), [sheet offline](sheet-offline.png)
and the [client card with its outlined export button](client-card-export.png).

Not checked: the state of the encrypted database on the emulator (#227) and analytics, because the
QA build has no PostHog key (#118). Swipe and drag while a deletion runs are covered by widget
tests only.
