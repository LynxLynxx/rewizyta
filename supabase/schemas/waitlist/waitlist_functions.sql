-- The waitlist's SQL functions (grants in waitlist_security.sql). The waitlist-*
-- edge functions call the operations as the service role; only pg_cron, as
-- postgres, calls the purge.

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- 32 random bytes as unpadded base64url (43 characters).
create or replace function public.waitlist_random_token()
returns text
language sql
volatile
security invoker
set search_path = ''
as $$
  select rtrim(translate(encode(extensions.gen_random_bytes(32), 'base64'), '+/', '-_'), '=');
$$;

-- REWI-XXXX-XXXX from Crockford base32 minus the vowels A and E (30 symbols,
-- 30^8 codes), so a code is easy to read aloud and never spells a word.
-- Rejection sampling keeps every symbol equally likely.
create or replace function public.waitlist_promo_code()
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  alphabet constant text := '0123456789BCDFGHJKMNPQRSTVWXYZ';
  code text := '';
  b integer;
begin
  while length(code) < 8 loop
    b := get_byte(extensions.gen_random_bytes(1), 0);
    if b < 240 then
      code := code || substr(alphabet, b % 30 + 1, 1);
    end if;
  end loop;
  return 'REWI-' || substr(code, 1, 4) || '-' || substr(code, 5, 4);
end;
$$;

-- HMAC-SHA256 of a stored (trimmed, lower-cased) address.
create or replace function public.waitlist_email_hash(p_email text)
returns bytea
language sql
stable
security invoker
set search_path = ''
as $$
  select extensions.hmac(convert_to(p_email, 'UTF8'), key, 'sha256')
  from public.waitlist_opt_out_key;
$$;

-- ---------------------------------------------------------------------------
-- Operations called by the edge functions
-- ---------------------------------------------------------------------------

-- Adds an address to the list, or finds it again.
--
-- Returns {status, mail, promo_code, confirm_token, unsubscribe_token}:
--   status  created       new row
--           pending       known, not confirmed yet
--           confirmed     known and confirmed
--           resubscribed  had unsubscribed (its row may be purged since);
--                         needs a fresh confirmation
--           closed        the sign-up closed: the date in waitlist_launch has
--                         come. The same for every address; nothing is
--                         written and the other four are null
--   mail    confirm       send the double-opt-in mail (confirm_token is set)
--           code          send a reminder with the promo code
--           null          throttled: a mail went out less than 15 minutes ago
--
-- The caller shows the promo code only for 'created'; for a known address it
-- goes by mail, so typing someone else's address never reveals their code.
-- For the same reason a repeat changes none of the stored data (answers,
-- phone, consent, trade, source): anyone can type any address. It only decides
-- which mail to send, and a re-subscription stays opted out until its new link
-- is confirmed (waitlist_confirm lifts the opt-out).
--
-- A purged address comes back as a new row that is already unsubscribed, so it
-- behaves as it did before the purge; its 30 days start again, so an
-- unconfirmed comeback is purged again.
--
-- The last three parameters have defaults, so a caller that sends only
-- {email, trade, source} (the previous edge function) still resolves here.
create or replace function public.waitlist_signup(
  p_email text,
  p_trade text default null,
  p_source text default null,
  p_answers jsonb default null,
  p_phone text default null,
  p_consent boolean default false
)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_email constant text := lower(trim(p_email));
  v_consented_at constant timestamptz := case when p_consent then now() end;
  v_opted_out boolean;
  v_row public.waitlist_signups;
  v_status text;
  v_mail text;
begin
  -- Today is the date in Europe/Warsaw, as in waitlist_purge().
  if exists (
    select 1 from public.waitlist_launch
    where (now() at time zone 'Europe/Warsaw')::date >= launched_on
  ) then
    return jsonb_build_object(
      'status', 'closed',
      'mail', null,
      'promo_code', null,
      'confirm_token', null,
      'unsubscribe_token', null
    );
  end if;

  v_opted_out := exists (
    select 1 from public.waitlist_opt_outs where email_hash = public.waitlist_email_hash(v_email)
  );

  for attempt in 1..5 loop
    begin
      insert into public.waitlist_signups (
        email, trade, source, answers, phone, consented_at,
        confirm_token, signup_mailed_at, unsubscribe_token, promo_code, unsubscribed_at
      )
      values (
        v_email, p_trade, p_source, p_answers, case when p_consent then p_phone end, v_consented_at,
        public.waitlist_random_token(), now(), public.waitlist_random_token(), public.waitlist_promo_code(),
        case when v_opted_out then now() end
      )
      on conflict (email) do nothing
      returning * into v_row;
      exit;
    exception when unique_violation then
      -- The e-mail conflict is handled above, so this is a promo code
      -- collision (about 1 in 10^11 per row). Draw again.
      if attempt = 5 then
        raise;
      end if;
    end;
  end loop;

  if v_row.id is not null then
    return jsonb_build_object(
      'status', case when v_opted_out then 'resubscribed' else 'created' end,
      'mail', 'confirm',
      'promo_code', v_row.promo_code,
      'confirm_token', v_row.confirm_token,
      'unsubscribe_token', v_row.unsubscribe_token
    );
  end if;

  select * into strict v_row from public.waitlist_signups where email = v_email for update;

  if v_row.unsubscribed_at is not null then
    v_status := 'resubscribed';
  elsif v_row.confirmed_at is not null then
    v_status := 'confirmed';
  else
    v_status := 'pending';
  end if;

  if v_row.signup_mailed_at is null or v_row.signup_mailed_at <= now() - interval '15 minutes' then
    v_mail := case when v_status = 'confirmed' then 'code' else 'confirm' end;
  end if;

  update public.waitlist_signups
  set
    confirm_token = case
      when v_mail = 'confirm' then coalesce(confirm_token, public.waitlist_random_token())
      else confirm_token
    end,
    signup_mailed_at = case when v_mail is not null then now() else signup_mailed_at end
  where id = v_row.id
  returning * into v_row;

  return jsonb_build_object(
    'status', v_status,
    'mail', v_mail,
    'promo_code', v_row.promo_code,
    'confirm_token', case when v_mail = 'confirm' then v_row.confirm_token end,
    'unsubscribe_token', v_row.unsubscribe_token
  );
end;
$$;

-- Double opt-in. True when the token matched; a used or unknown token returns
-- false. Unsubscribing clears the token, so a token on an unsubscribed row was
-- issued by a re-subscription, and using it opts the address in again, which
-- also ends the opt-out record of a purged row.
create or replace function public.waitlist_confirm(p_token text)
returns boolean
language sql
volatile
security invoker
set search_path = ''
as $$
  with confirmed as (
    update public.waitlist_signups
    set confirmed_at = now(), confirm_token = null, unsubscribed_at = null
    where confirm_token = p_token
    returning email
  ), forgotten as (
    delete from public.waitlist_opt_outs
    where email_hash in (select public.waitlist_email_hash(email) from confirmed)
  )
  select exists (select 1 from confirmed);
$$;

-- Opt-out. Idempotent: an already unsubscribed row still returns true. The
-- row stays as the record of the opt-out; the phone number does not, because
-- unsubscribing withdraws the consent it was given under.
create or replace function public.waitlist_unsubscribe(p_token text)
returns boolean
language sql
volatile
security invoker
set search_path = ''
as $$
  with unsubscribed as (
    update public.waitlist_signups
    set unsubscribed_at = coalesce(unsubscribed_at, now()), confirm_token = null, phone = null
    where unsubscribe_token = p_token
    returning 1
  )
  select exists (select 1 from unsubscribed);
$$;

-- Takes the next address for the launch mail and stamps last_mailed_at, in one
-- statement. No row when none is left. Each address is handed out once:
-- last_mailed_at null means "has not had the launch mail". skip locked keeps
-- two runs at the same time from getting the same address.
create or replace function public.waitlist_claim_launch_mail()
returns table (id uuid, email text, promo_code text, unsubscribe_token text)
language sql
volatile
security invoker
set search_path = ''
as $$
  update public.waitlist_signups as s
  set last_mailed_at = now()
  -- A scalar subquery, not "in": no plan can update more than one row.
  where s.id = (
    select w.id
    from public.waitlist_signups as w
    where w.confirmed_at is not null and w.unsubscribed_at is null and w.last_mailed_at is null
    order by w.created_at, w.id
    limit 1
    for update skip locked
  )
  returning s.id, s.email, s.promo_code, s.unsubscribe_token;
$$;

-- Puts an address back whose mail was not sent.
create or replace function public.waitlist_release_launch_mail(p_id uuid)
returns void
language sql
volatile
security invoker
set search_path = ''
as $$
  update public.waitlist_signups as s
  set last_mailed_at = null
  where s.id = p_id;
$$;

-- Counts one hit for p_key in the current fixed window and says whether the
-- caller is still within p_max hits. Prunes day-old windows as it goes.
create or replace function public.rate_limit_hit(p_key text, p_max integer, p_window interval)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_hits integer;
begin
  delete from public.rate_limits where window_start < now() - interval '1 day';

  insert into public.rate_limits as r (key, window_start)
  values (p_key, date_bin(p_window, now(), timestamptz '2000-01-01 00:00:00+00'))
  on conflict (key, window_start) do update set hits = r.hits + 1
  returning r.hits into v_hits;

  return v_hits <= p_max;
end;
$$;

-- Pays out a promo code to an account, for redeem-promo (which takes p_user_id
-- from the caller's token; p_code is the stored form, REWI-XXXX-XXXX). Returns
-- {status, paid_until}; status is redeemed, unknown_code, code_used,
-- unconfirmed, account_redeemed or rate_limited, and paid_until is set only
-- with redeemed. A code pays out once its address is confirmed (confirmed_at);
-- a repeat of a payout answers redeemed whatever confirmed_at says.
--
-- Lock order: the profile, so one account cannot use two codes at once, then
-- the code's row, so two accounts cannot use one code. Each check after a lock
-- reads what the call it waited for committed.
create or replace function public.redeem_promo(p_user_id uuid, p_code text)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_paid_until date;
  v_code public.waitlist_signups;
begin
  if not public.rate_limit_hit('redeem_promo:' || p_user_id, 10, interval '1 hour') then
    return jsonb_build_object('status', 'rate_limited', 'paid_until', null);
  end if;

  -- Raises P0002 when there is no profile.
  select paid_until into strict v_paid_until
  from public.profiles where user_id = p_user_id for update;

  select * into v_code from public.waitlist_signups where promo_code = p_code for update;

  if not found then
    return jsonb_build_object('status', 'unknown_code', 'paid_until', null);
  end if;
  -- A repeat after a lost answer: same result, nothing written.
  if v_code.redeemed_by = p_user_id then
    return jsonb_build_object('status', 'redeemed', 'paid_until', v_paid_until);
  end if;
  -- redeemed_by is null once that account is deleted; the code stays used.
  if v_code.redeemed_at is not null then
    return jsonb_build_object('status', 'code_used', 'paid_until', null);
  end if;
  -- Nothing is written, so the code and the account can try again.
  if v_code.confirmed_at is null then
    return jsonb_build_object('status', 'unconfirmed', 'paid_until', null);
  end if;
  -- The primary key refuses a second code. A later raise takes the row back.
  insert into public.promo_redemptions (user_id) values (p_user_id) on conflict (user_id) do nothing;
  if not found then
    return jsonb_build_object('status', 'account_redeemed', 'paid_until', null);
  end if;
  if v_code.promo_reward is distinct from 'trial_90d' then
    raise exception 'redeem_promo: unsupported reward' using errcode = '0A000';
  end if;

  update public.waitlist_signups
  set redeemed_at = now(), redeemed_by = p_user_id
  where id = v_code.id;

  -- updated_at moves one step past the row's own value, not to now(): the
  -- phone takes a pulled row only when it is newer than its own, and an edit
  -- still waiting there (the business name typed a minute ago) must stay the
  -- newer one, or it is lost. least() keeps an absurd client value in range.
  -- Today is the date in Europe/Warsaw for every account.
  update public.profiles
  set
    paid_until = greatest(paid_until, (now() at time zone 'Europe/Warsaw')::date + 90),
    updated_at = least(updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond'
  where user_id = p_user_id
  returning paid_until into v_paid_until;

  return jsonb_build_object('status', 'redeemed', 'paid_until', v_paid_until);
end;
$$;

-- ---------------------------------------------------------------------------
-- The daily purge (scheduled in waitlist_cron.sql)
-- ---------------------------------------------------------------------------

-- Keeps the retention promise of /wypisz/ and /prywatnosc/ (docs/BACKEND_SCHEMA.md,
-- "Retention and purge"): deletes a row 30 days after its opt-out, and every row
-- from the day 12 months after waitlist_launch.launched_on (today being the date
-- in Europe/Warsaw; no launch date, no such deletion). A deleted unsubscribed
-- row leaves the keyed hash of its address. Also drops rate_limits windows older
-- than a day. One effect: a promo code not used by then is gone with its row,
-- and redeem_promo() answers unknown_code.
create or replace function public.waitlist_purge()
returns void
language sql
volatile
security invoker
set search_path = ''
as $$
  with purged as (
    delete from public.waitlist_signups
    where unsubscribed_at <= now() - interval '30 days'
      or exists (
        select 1 from public.waitlist_launch
        where (now() at time zone 'Europe/Warsaw')::date >= (launched_on + interval '12 months')::date
      )
    returning email, unsubscribed_at
  )
  insert into public.waitlist_opt_outs (email_hash)
  select public.waitlist_email_hash(email) from purged where unsubscribed_at is not null
  on conflict (email_hash) do nothing;

  delete from public.rate_limits where window_start < now() - interval '1 day';
$$;
