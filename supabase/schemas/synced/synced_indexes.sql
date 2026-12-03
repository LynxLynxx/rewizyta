-- The server's indexes (docs/BACKEND_SCHEMA.md). The phone indexes its own
-- copy for its own queries.

-- The RLS policy's column first, for every query, and sync_pull's
-- "changed since" scan. profiles is keyed by user_id already.
create index clients_user_id_server_updated_at_idx on public.clients (user_id, server_updated_at);
create index trades_user_id_server_updated_at_idx on public.trades (user_id, server_updated_at);
create index service_types_user_id_server_updated_at_idx on public.service_types (user_id, server_updated_at);
create index equipment_user_id_server_updated_at_idx on public.equipment (user_id, server_updated_at);
create index appointments_user_id_server_updated_at_idx on public.appointments (user_id, server_updated_at);
create index visits_user_id_server_updated_at_idx on public.visits (user_id, server_updated_at);
create index visit_items_user_id_server_updated_at_idx on public.visit_items (user_id, server_updated_at);
create index devices_user_id_server_updated_at_idx on public.devices (user_id, server_updated_at);
create index reminders_user_id_server_updated_at_idx on public.reminders (user_id, server_updated_at);

-- A default is copied at most once per user (NULLs, the user's own rows, never collide).
create unique index trades_user_id_template_key_idx on public.trades (user_id, template_key)
  where template_key is not null;
create unique index service_types_user_id_template_key_idx on public.service_types (user_id, template_key)
  where template_key is not null;

-- The due list and the daily reminder job.
create index equipment_user_id_next_due_at_idx on public.equipment (user_id, next_due_at);
create index equipment_client_id_idx on public.equipment (client_id);

create index visits_client_id_done_at_idx on public.visits (client_id, done_at desc);

-- Day and week views.
create index appointments_user_id_starts_at_idx on public.appointments (user_id, starts_at);

-- Makes the daily job idempotent.
create unique index reminders_due_idx on public.reminders (equipment_id, due_on, offset_days)
  where kind = 'due';
-- The sender's queue.
create index reminders_user_id_status_send_at_idx on public.reminders (user_id, status, send_at);
