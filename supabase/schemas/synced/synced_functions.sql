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
