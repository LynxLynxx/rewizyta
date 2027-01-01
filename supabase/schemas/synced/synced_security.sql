-- Row Level Security for the synced tables (docs/BACKEND_SCHEMA.md, "Row Level
-- Security"): enabled and forced, one policy, own rows only. `(select
-- auth.uid())` is evaluated once per statement, not once per row.
--
-- Grants: anon gets nothing; authenticated reads and writes its own rows but
-- never deletes (deletes are soft, a deleted_at update; the purge and account
-- deletion run as the server). Columns only the server writes are left out of
-- authenticated's grants: profiles' entitlement and sender name (the row itself
-- comes from the sign-up trigger, so no insert either) and reminders' delivery
-- columns. sync_push runs as the caller, so it is held to the same grants.

alter table public.profiles enable row level security;
alter table public.profiles force row level security;
create policy "profiles: own rows" on public.profiles
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.profiles from anon, authenticated;
grant select on table public.profiles to authenticated;
grant update (
  business_name, owner_name, phone, sms_template, reminder_offsets_days, reminders_enabled,
  timezone, home_lat, home_lng, work_start, work_end, slots_per_day, slot_minutes,
  travel_speed_kmh, route_mode, updated_at
) on table public.profiles to authenticated;

alter table public.clients enable row level security;
alter table public.clients force row level security;
create policy "clients: own rows" on public.clients
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.clients from anon, authenticated;
grant select, insert, update on table public.clients to authenticated;

alter table public.trades enable row level security;
alter table public.trades force row level security;
create policy "trades: own rows" on public.trades
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.trades from anon, authenticated;
grant select, insert, update on table public.trades to authenticated;

alter table public.service_types enable row level security;
alter table public.service_types force row level security;
create policy "service_types: own rows" on public.service_types
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.service_types from anon, authenticated;
grant select, insert, update on table public.service_types to authenticated;

alter table public.equipment enable row level security;
alter table public.equipment force row level security;
create policy "equipment: own rows" on public.equipment
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.equipment from anon, authenticated;
grant select, insert, update on table public.equipment to authenticated;

alter table public.appointments enable row level security;
alter table public.appointments force row level security;
create policy "appointments: own rows" on public.appointments
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.appointments from anon, authenticated;
grant select, insert, update on table public.appointments to authenticated;

alter table public.visits enable row level security;
alter table public.visits force row level security;
create policy "visits: own rows" on public.visits
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.visits from anon, authenticated;
grant select, insert, update on table public.visits to authenticated;

alter table public.visit_items enable row level security;
alter table public.visit_items force row level security;
create policy "visit_items: own rows" on public.visit_items
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.visit_items from anon, authenticated;
grant select, insert, update on table public.visit_items to authenticated;

alter table public.devices enable row level security;
alter table public.devices force row level security;
create policy "devices: own rows" on public.devices
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.devices from anon, authenticated;
grant select, insert, update on table public.devices to authenticated;

alter table public.reminders enable row level security;
alter table public.reminders force row level security;
create policy "reminders: own rows" on public.reminders
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.reminders from anon, authenticated;
grant select on table public.reminders to authenticated;
grant insert (
  id, user_id, client_id, kind, equipment_id, appointment_id, due_on, offset_days, send_at,
  phone, body, status, created_at, updated_at, deleted_at
) on table public.reminders to authenticated;
grant update (
  id, user_id, client_id, kind, equipment_id, appointment_id, due_on, offset_days, send_at,
  phone, body, status, created_at, updated_at, deleted_at
) on table public.reminders to authenticated;

-- The sync RPCs: a signed-in user only. The helpers run inside them as the
-- caller, so authenticated needs them too; neither reaches another account's
-- rows (sync_decrypt uses the caller's key, sync_watermark reads no user data).
revoke all on function public.sync_push(jsonb) from public, anon, service_role;
revoke all on function public.sync_pull(timestamptz) from public, anon, service_role;
revoke all on function public.sync_decrypt(text, jsonb) from public, anon, service_role;
revoke all on function public.sync_watermark() from public, anon, service_role;
grant execute on function public.sync_push(jsonb) to authenticated;
grant execute on function public.sync_pull(timestamptz) to authenticated;
grant execute on function public.sync_decrypt(text, jsonb) to authenticated;
grant execute on function public.sync_watermark() to authenticated;

-- tombstones: the phone reads its own (sync_pull and sync_push do, as the
-- caller); only purge_deleted() writes them, as postgres.
alter table public.tombstones enable row level security;
alter table public.tombstones force row level security;
create policy "tombstones: own rows" on public.tombstones
  for select to authenticated
  using (user_id = (select auth.uid()));
revoke all on table public.tombstones from anon, authenticated;
grant select on table public.tombstones to authenticated;

-- row_counts: count_rows() writes it as the owner; no API role reads or writes
-- it. The trigger fires whatever the writer may execute.
alter table public.row_counts enable row level security;
alter table public.row_counts force row level security;
revoke all on table public.row_counts from anon, authenticated, service_role;
revoke all on function public.count_rows() from public, anon, authenticated, service_role;

-- The purge runs only from cron (as postgres), so not even the service role
-- may call it.
revoke all on function public.purge_deleted() from public, anon, authenticated, service_role;

-- Starting and checking the reminder jobs: cron only, as postgres. One reads the
-- jobs' secret from Vault and sends requests with it.
revoke all on function public.call_reminder_job(text) from public, anon, authenticated, service_role;
revoke all on function public.check_reminder_jobs() from public, anon, authenticated, service_role;

-- The check's stored result, as fixed text: anon, so the workflow that reads it
-- needs no secret of its own.
revoke all on function public.reminder_jobs_status() from public, anon, authenticated, service_role;
grant execute on function public.reminder_jobs_status() to anon;

-- The daily reminder job's functions: they name any account and hand back
-- decrypted data, so the service role only.
revoke all on function public.due_reminder_accounts() from public, anon, authenticated;
revoke all on function public.due_reminders_to_create(uuid, timestamptz) from public, anon, authenticated;
revoke all on function public.create_due_reminders(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.due_reminder_accounts() to service_role;
grant execute on function public.due_reminders_to_create(uuid, timestamptz) to service_role;
grant execute on function public.create_due_reminders(uuid, jsonb) to service_role;

-- The sending job's functions, for the same reason.
revoke all on function public.settle_due_sms() from public, anon, authenticated;
revoke all on function public.claim_due_sms(boolean) from public, anon, authenticated;
revoke all on function public.finish_due_sms(uuid, text, text) from public, anon, authenticated;
revoke all on function public.release_due_sms(uuid) from public, anon, authenticated;
grant execute on function public.settle_due_sms() to service_role;
grant execute on function public.claim_due_sms(boolean) to service_role;
grant execute on function public.finish_due_sms(uuid, text, text) to service_role;
grant execute on function public.release_due_sms(uuid) to service_role;

-- The delivery webhook's function: it moves any account's reminder.
revoke all on function public.record_sms_delivery(uuid, text, text) from public, anon, authenticated;
grant execute on function public.record_sms_delivery(uuid, text, text) to service_role;
