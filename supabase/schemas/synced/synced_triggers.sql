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
