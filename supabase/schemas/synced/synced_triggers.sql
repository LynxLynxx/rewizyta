create trigger set_server_updated_at before insert or update on public.profiles
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.clients
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.trades
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.service_types
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.equipment
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.appointments
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.visits
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.visit_items
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.devices
  for each row execute function public.set_server_updated_at();
create trigger set_server_updated_at before insert or update on public.reminders
  for each row execute function public.set_server_updated_at();

create trigger reminders_check_phone_write before insert or update on public.reminders
  for each row execute function public.reminders_check_phone_write();

-- A tombstone for every row purge_deleted() removes, cascaded children
-- included (a foreign-key action is an ordinary delete on the child table).
-- Only purge_deleted() sets the flag, so account deletion's cascade queues
-- nothing and leaves no tombstone. profiles is never purged.
create trigger tombstone_purged_row after delete on public.clients
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();
create trigger tombstone_purged_row after delete on public.trades
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();
create trigger tombstone_purged_row after delete on public.service_types
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();
create trigger tombstone_purged_row after delete on public.equipment
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();
create trigger tombstone_purged_row after delete on public.appointments
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();
create trigger tombstone_purged_row after delete on public.visits
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();
create trigger tombstone_purged_row after delete on public.visit_items
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();
create trigger tombstone_purged_row after delete on public.devices
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();
create trigger tombstone_purged_row after delete on public.reminders
  for each row when (current_setting('rewizyta.purging', true) = 'on')
  execute function public.tombstone_purged_row();

-- How many rows of each table one account stores, soft-deleted ones included:
-- the one place of the limits (docs/BACKEND_SCHEMA.md, "row_counts"). A synced
-- table without one fails row_counts.test.sql. profiles has none: one row per
-- account, made at sign-up.
create trigger count_rows after insert on public.clients
  for each row execute function public.count_rows('5000');
create trigger count_rows after insert on public.equipment
  for each row execute function public.count_rows('20000');
create trigger count_rows after insert on public.visits
  for each row execute function public.count_rows('50000');
create trigger count_rows after insert on public.appointments
  for each row execute function public.count_rows('50000');
create trigger count_rows after insert on public.visit_items
  for each row execute function public.count_rows('100000');
create trigger count_rows after insert on public.service_types
  for each row execute function public.count_rows('500');
create trigger count_rows after insert on public.trades
  for each row execute function public.count_rows('50');
create trigger count_rows after insert on public.devices
  for each row execute function public.count_rows('100');
create trigger count_rows after insert on public.reminders
  for each row execute function public.count_rows('100000');
