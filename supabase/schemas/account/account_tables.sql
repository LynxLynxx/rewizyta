-- Account deletion (docs/TRD.md, "Account export and deletion"): the proof that
-- an account was deleted, without the account. The user id itself is gone; its
-- hash lets us answer "was this account deleted, and when" for an id we are
-- shown. Service role only (account_security.sql).

create table public.account_deletions (
  -- encode(sha256(user_id::text), 'hex')
  user_id_hash text primary key,
  requested_at timestamptz not null,
  -- When the deletion ran, the auth user included.
  completed_at timestamptz not null,
  -- A code, never free text, which could carry personal data this table must
  -- not hold: the app's choices (deletionReasons in
  -- functions/delete-account/handler.ts) and the operator's email_request.
  reason text check (reason in (
    'no_longer_needed', 'missing_feature', 'too_expensive', 'switched_app', 'other', 'email_request'
  ))
);
