-- Records the ping. security definer, because nobody else may write the table.
create or replace function public.keepalive()
returns text
language sql
volatile
security definer
set search_path = ''
as $$
  -- `where id` because PostgREST's safeupdate rejects an UPDATE without WHERE.
  update public.keepalive set pinged_at = now() where id returning 'ok';
$$;
