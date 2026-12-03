-- Account deletion (docs/TRD.md, "Account export and deletion"): the proof that
-- an account was deleted, without the account. The user id itself is gone; its
-- hash lets us answer "was this account deleted, and when" for an id we are
-- shown. Service role only (account_security.sql).

create table public.account_deletions (
  -- encode(sha256(user_id::text), 'hex')
  user_id_hash text primary key,
  requested_at timestamptz not null,
  -- When the data transaction ran. In the app's path the auth user is removed
  -- right after it, by the delete-account function.
  completed_at timestamptz not null,
  -- From the app's form. It should send a fixed choice: free text could carry
  -- personal data, which this table must not hold.
  reason text check (length(reason) <= 200)
);
