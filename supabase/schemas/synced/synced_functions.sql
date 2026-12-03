-- Stamps the server's clock on every write, whatever the payload says, so
-- sync_pull can hand out the rows changed since a client's last pull.
-- now() is the transaction's start time.
create function public.set_server_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.server_updated_at := now();
  return new;
end;
$$;

-- The phone's limits on reminders (docs/BACKEND_SCHEMA.md, "reminders"): it
-- creates only manual, pending ones and changes a reminder only while it is
-- pending, to edit it or cancel it. The server owns delivery. Enforced here
-- rather than in sync_push alone, because sync_push runs as the caller and the
-- caller holds the same grants through the Data API. The server's own roles
-- (service_role, postgres) pass.
create function public.reminders_check_phone_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user <> 'authenticated' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.kind <> 'manual' or new.status <> 'pending' then
      raise exception 'reminders: the phone creates only manual, pending reminders'
        using errcode = '42501';
    end if;
  elsif old.status <> 'pending'
    or new.status not in ('pending', 'cancelled')
    or new.kind <> old.kind then
    raise exception 'reminders: the phone changes only a pending reminder, and only to pending or cancelled'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
