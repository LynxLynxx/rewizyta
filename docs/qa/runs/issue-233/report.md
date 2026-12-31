# QA: issue #233, the site once the waitlist is closed

2026-12-31, code of commit `188ff94`. A release build of the site in headless Chrome, 400 px and
1280 px wide, with a local stub in place of the functions: 410 `signup_closed` for the sign-up,
`confirmed` / `invalid` / `unsubscribed` for the mail links. No Supabase, no hosted calls.

| Check | Result |
|---|---|
| Closed card: title, text and link only; no progress bar or next button | pass, both widths |
| No sticky bar at the top, bottom or middle of the page | pass, both widths |
| The link loads `/` again at the top, on question 1, from `/` and from `/#ankieta` | pass |
| `/potwierdz/`: ready, done, invalid; no link after done or invalid | pass |
| `/wypisz/` done: no link | pass |
| Privacy notice: the retention section starts with the closing sentences | pass |
| Page errors in the console | none |

Screenshots are the PNG files beside this report.

Not checked: S340 (the closed form) and S341 (the mail links) on the local stack with a launch date. The table accepts no date
before 2027-01-01, so they run on 1 January 2027 or later. Screen reader output was not listened to;
the closed card sits in the same `role="status"` container as the other results.
