# QA: issue #269, S461

Local stack (`supabase db reset`), `curl` against the local edge functions, site from `jaspr build`.
Addresses are `example.com` fixtures, the account is the one from `supabase/seed.sql`.

| Step | Call | Answer |
|---|---|---|
| Sign up | `POST waitlist-signup` | 200, `created`, a code |
| Redeem before the confirmation | `POST redeem-promo` | 409 `{"error":"unconfirmed"}`; the row stays unconfirmed and unredeemed, `promo_redemptions` stays empty |
| Confirm | `POST waitlist-confirm` | 200 `confirmed` |
| Redeem after it | `POST redeem-promo` | 200 `redeemed`, `paid_until` 2027-04-01 |
| Redeem again | `POST redeem-promo` | 200, the same answer |

Website card after the sign-up, 400 px wide (the form filled in a browser):

![Sign-up result card](signup-card-400.png)
