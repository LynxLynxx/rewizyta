-- pgTAP tests for redeem_promo (supabase/schemas/waitlist/). Run with `supabase test db`.
--
-- now() is the transaction's start throughout, so every call of one account
-- counts towards one hour's limit: each scenario has its own account.
begin;

select plan(48);

delete from public.waitlist_signups;

-- The trigger on auth.users creates each profile.
insert into auth.users (id, email)
select ('00000000-0000-4000-8000-0000000001' || lpad(n::text, 2, '0'))::uuid, 'redeem' || n || '@example.com'
from generate_series(1, 15) n;

create function pg_temp.account(n integer) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000000001' || lpad(n::text, 2, '0'))::uuid;
$$;

create function pg_temp.redeem(n integer, p_code text) returns jsonb language sql as $$
  select public.redeem_promo(pg_temp.account(n), p_code);
$$;

-- Today in Warsaw, plus p_days.
create function pg_temp.local_day(p_days integer) returns date language sql as $$
  select (now() at time zone 'Europe/Warsaw')::date + p_days;
$$;

create function pg_temp.paid_until(n integer) returns date language sql as $$
  select paid_until from public.profiles where user_id = pg_temp.account(n);
$$;

create function pg_temp.answer(p_status text, p_paid_until date default null) returns jsonb language sql as $$
  select jsonb_build_object('status', p_status, 'paid_until', p_paid_until);
$$;

insert into public.waitlist_signups (email, unsubscribe_token, promo_code, confirmed_at)
select lower('code' || c) || '@example.com', 'redeem-' || c, 'REWI-0000-000' || c, now()
from unnest(array['1', '2', '3', '4', '5', '6', '7', '8', '9', 'B', 'C', 'D']) c;

-- The date does not follow profiles.timezone.
update public.profiles set timezone = 'Pacific/Kiritimati' where user_id = pg_temp.account(1);
update public.profiles set timezone = 'Not/AZone' where user_id = pg_temp.account(2);

-- Without the sign-up trial, so the dates below come from the codes alone.
update public.profiles set paid_until = null
where user_id in (select pg_temp.account(n) from generate_series(1, 15) n);

-- S107: a first redeem, paid_until null.
set local role service_role;
select is(
  pg_temp.redeem(1, 'REWI-0000-0001'),
  pg_temp.answer('redeemed', pg_temp.local_day(90)),
  'a valid code gives today + 90'
);
select is(pg_temp.paid_until(1), pg_temp.local_day(90), 'the profile holds it');
select is(
  (select redeemed_by from public.waitlist_signups where promo_code = 'REWI-0000-0001'),
  pg_temp.account(1), 'the code names the account'
);
select is(
  (select redeemed_at from public.waitlist_signups where promo_code = 'REWI-0000-0001'),
  now(), 'and when it was used'
);
select is(
  pg_temp.redeem(2, 'REWI-0000-0002'),
  pg_temp.answer('redeemed', pg_temp.local_day(90)),
  'today is the date in Europe/Warsaw, whatever profiles.timezone says'
);
reset role;

-- S108: a paid_until already set.
update public.profiles set paid_until = pg_temp.local_day(30) where user_id = pg_temp.account(3);
update public.profiles set paid_until = pg_temp.local_day(200) where user_id = pg_temp.account(4);

set local role service_role;
select is(
  pg_temp.redeem(3, 'REWI-0000-0003'),
  pg_temp.answer('redeemed', pg_temp.local_day(90)),
  '30 days ahead becomes 90'
);
select is(
  pg_temp.redeem(4, 'REWI-0000-0004'),
  pg_temp.answer('redeemed', pg_temp.local_day(200)),
  '200 days ahead stays'
);

-- S109: codes this account cannot have.
select is(pg_temp.redeem(5, 'REWI-0000-0000'), pg_temp.answer('unknown_code'), 'an unknown code');
select is(pg_temp.redeem(5, 'REWI-0000-0001'), pg_temp.answer('code_used'), 'another account''s code');
reset role;

-- Account 2 is deleted: redeemed_by goes null, redeemed_at stays.
delete from auth.users where id = pg_temp.account(2);

set local role service_role;
select is(
  (select redeemed_by from public.waitlist_signups where promo_code = 'REWI-0000-0002'),
  null::uuid, 'a deleted account is no longer named'
);
select is_empty(
  $$ select 1 from public.promo_redemptions where user_id = '00000000-0000-4000-8000-000000000102' $$,
  'and its redemption row is gone'
);
select is(pg_temp.redeem(5, 'REWI-0000-0002'), pg_temp.answer('code_used'), 'its code stays used');
select is(pg_temp.paid_until(5), null::date, 'refusals pay nothing');

-- S110: repeats and second codes.
reset role;
select set_config('test.profile', (select to_jsonb(p)::text from public.profiles p where user_id = pg_temp.account(1)), true);
set local role service_role;
select is(
  pg_temp.redeem(1, 'REWI-0000-0001'),
  pg_temp.answer('redeemed', pg_temp.local_day(90)),
  'the same code again answers as before'
);
select is(
  (select to_jsonb(p) from public.profiles p where user_id = pg_temp.account(1)),
  current_setting('test.profile')::jsonb, 'and the profile row does not change'
);
select is(pg_temp.redeem(1, 'REWI-0000-0005'), pg_temp.answer('account_redeemed'), 'no second code');
select is(
  (select redeemed_at from public.waitlist_signups where promo_code = 'REWI-0000-0005'),
  null::timestamptz, 'the second code stays unused'
);

-- S111: ten tries an hour.
select is(
  (select count(*)::integer from (
    select pg_temp.redeem(6, 'REWI-0000-0000') ->> 'status' as status from generate_series(1, 10)
  ) tries where status = 'unknown_code'),
  10, 'ten tries are answered'
);
select is(pg_temp.redeem(6, 'REWI-0000-0006'), pg_temp.answer('rate_limited'), 'the 11th is not, even with a valid code');
select is(
  (select redeemed_at from public.waitlist_signups where promo_code = 'REWI-0000-0006'),
  null::timestamptz, 'and the code stays unused'
);
reset role;

-- S112: updated_at moves one step, so a phone's waiting edit still applies.
update public.profiles set updated_at = now() - interval '1 day' where user_id = pg_temp.account(7);

set local role service_role;
select is(pg_temp.redeem(7, 'REWI-0000-0007') ->> 'status', 'redeemed', 'account 7 redeems');
select is(
  (select updated_at from public.profiles where user_id = pg_temp.account(7)),
  now() - interval '1 day' + interval '1 microsecond', 'updated_at is one microsecond later'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.account(7), 'role', 'authenticated')::text, true);
select public.sync_push(jsonb_build_object('profiles', jsonb_build_array(jsonb_build_object(
  'business_name', 'Edited Offline', 'paid_until', null, 'updated_at', now() - interval '1 hour'
))));
reset role;

select is(
  (select business_name from public.profiles where user_id = pg_temp.account(7)),
  'Edited Offline', 'an edit made before the redeem is applied'
);
select is(pg_temp.paid_until(7), pg_temp.local_day(90), 'and paid_until stays extended');

update public.profiles set updated_at = '294276-12-31 23:59:59.999999+00' where user_id = pg_temp.account(8);

set local role service_role;
select lives_ok(
  $$ select pg_temp.redeem(8, 'REWI-0000-0008') $$,
  'an updated_at at the end of timestamptz does not make the redeem fail'
);
reset role;

-- One code per account, also once the first code's row is gone.
set local role service_role;
select is(pg_temp.redeem(11, 'REWI-0000-000C') ->> 'status', 'redeemed', 'account 11 redeems');
delete from public.waitlist_signups where promo_code = 'REWI-0000-000C';
select is(pg_temp.redeem(11, 'REWI-0000-000D'), pg_temp.answer('account_redeemed'), 'no second code after that');
select is(
  (select redeemed_at from public.waitlist_signups where promo_code = 'REWI-0000-000D'),
  null::timestamptz, 'and the second code stays unused'
);
reset role;

-- S113: service role only, and only the trial is paid out.
update public.waitlist_signups set promo_reward = 'sms_100' where promo_code = 'REWI-0000-0009';
update public.waitlist_signups set promo_reward = null where promo_code = 'REWI-0000-000B';

set local role authenticated;
select throws_ok($$ select public.redeem_promo('00000000-0000-4000-8000-000000000109', 'REWI-0000-0005') $$, '42501', null,
  'authenticated cannot call it');
select throws_ok($$ select * from public.promo_redemptions $$, '42501', null,
  'authenticated cannot read who redeemed');
reset role;

set local role anon;
select throws_ok($$ select public.redeem_promo('00000000-0000-4000-8000-000000000109', 'REWI-0000-0005') $$, '42501', null,
  'anon cannot call it');
select throws_ok($$ select * from public.promo_redemptions $$, '42501', null,
  'anon cannot read who redeemed');
reset role;

set local role service_role;
select throws_ok($$ select pg_temp.redeem(9, 'REWI-0000-0009') $$, '0A000', 'redeem_promo: unsupported reward',
  'sms_100 is an error');
select is(
  (select redeemed_at from public.waitlist_signups where promo_code = 'REWI-0000-0009'),
  null::timestamptz, 'and the code stays unused'
);
select is_empty(
  $$ select 1 from public.promo_redemptions where user_id = '00000000-0000-4000-8000-000000000109' $$,
  'and the account has used none'
);
select throws_ok($$ select pg_temp.redeem(10, 'REWI-0000-000B') $$, '0A000', 'redeem_promo: unsupported reward',
  'no reward is an error too');
select throws_ok($$ select public.redeem_promo('00000000-0000-4000-8000-0000000001ff', 'REWI-0000-0005') $$,
  'P0002', null, 'no profile is an error');
reset role;

-- S456: a code pays out once its address is confirmed.
insert into public.waitlist_signups (email, confirm_token, unsubscribe_token, promo_code)
select lower('code' || c) || '@example.com', 'confirm-' || c, 'redeem-' || c, 'REWI-0000-000' || c
from unnest(array['F', 'G']) c;
select set_config('test.profile', (select to_jsonb(p)::text from public.profiles p where user_id = pg_temp.account(12)), true);
select set_config('test.code', (select to_jsonb(w)::text from public.waitlist_signups w where promo_code = 'REWI-0000-000F'), true);

set local role service_role;
select is(pg_temp.redeem(12, 'REWI-0000-000F'), pg_temp.answer('unconfirmed'), 'an unconfirmed code is not paid out');
select is(
  (select to_jsonb(w) from public.waitlist_signups w where promo_code = 'REWI-0000-000F'),
  current_setting('test.code')::jsonb, 'the code row does not change'
);
select is_empty(
  $$ select 1 from public.promo_redemptions where user_id = '00000000-0000-4000-8000-000000000112' $$,
  'the account has used no code'
);
select is(
  (select to_jsonb(p) from public.profiles p where user_id = pg_temp.account(12)),
  current_setting('test.profile')::jsonb, 'and the profile row does not change'
);
select ok(public.waitlist_confirm('confirm-F'), 'the address is confirmed');
select is(
  pg_temp.redeem(12, 'REWI-0000-000F'),
  pg_temp.answer('redeemed', pg_temp.local_day(90)),
  'then the same code is paid out to the same account'
);

-- The account's earlier code comes second to the confirmation.
select is(
  pg_temp.redeem(12, 'REWI-0000-000G'), pg_temp.answer('unconfirmed'),
  'an account that used a code hears unconfirmed for an unconfirmed one'
);

-- Unconfirmed answers count in the hourly limit.
select is(
  (select count(*)::integer from (
    select pg_temp.redeem(13, 'REWI-0000-000G') ->> 'status' as status from generate_series(1, 10)
  ) tries where status = 'unconfirmed'),
  10, 'ten tries at an unconfirmed code are answered'
);
select is(pg_temp.redeem(13, 'REWI-0000-000G'), pg_temp.answer('rate_limited'), 'the 11th is not');
reset role;

-- A payout and a used code answer the same whatever confirmed_at says.
update public.waitlist_signups set confirmed_at = null where promo_code = 'REWI-0000-000F';

set local role service_role;
select is(
  pg_temp.redeem(12, 'REWI-0000-000F'),
  pg_temp.answer('redeemed', pg_temp.local_day(90)),
  'a repeat of a payout answers as before'
);
select is(pg_temp.redeem(14, 'REWI-0000-000F'), pg_temp.answer('code_used'), 'another account''s code stays used');
reset role;

select * from finish();
rollback;
