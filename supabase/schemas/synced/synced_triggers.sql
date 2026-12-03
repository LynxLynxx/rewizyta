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
