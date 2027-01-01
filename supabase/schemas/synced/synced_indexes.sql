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

-- Makes the daily job idempotent: one reminder per client, due date and offset,
-- cancelled and soft-deleted rows included.
create unique index reminders_due_idx on public.reminders (client_id, due_on, offset_days)
  where kind = 'due';
-- The sender's queue.
create index reminders_user_id_status_send_at_idx on public.reminders (user_id, status, send_at);
-- claim_due_sms: the pending automatic reminders of every account, oldest first.
create index reminders_due_pending_idx on public.reminders (updated_at, id)
  where kind = 'due' and status = 'pending';
-- claim_due_sms: how many messages an account has sent this month.
create index reminders_user_id_sent_at_idx on public.reminders (user_id, sent_at)
  where sent_at is not null;

-- sync_pull's "purged since" scan, the RLS policy's column first.
create index tombstones_user_id_purged_at_idx on public.tombstones (user_id, purged_at);
-- count_rows(): the purged rows of one table, not of every table.
create index tombstones_user_id_entity_purged_at_idx on public.tombstones (user_id, entity, purged_at);

-- The foreign-key columns without an index of their own, so the cascades and
-- set-nulls of purge_deleted() and delete_account find a parent's children
-- without a scan. (equipment.client_id, visits.client_id and
-- visit_items.visit_id are served above or by their unique key.)
create index appointments_client_id_idx on public.appointments (client_id);
create index visits_appointment_id_idx on public.visits (appointment_id);
create index visit_items_equipment_id_idx on public.visit_items (equipment_id);
create index reminders_client_id_idx on public.reminders (client_id);
create index reminders_equipment_id_idx on public.reminders (equipment_id);
create index reminders_appointment_id_idx on public.reminders (appointment_id);
