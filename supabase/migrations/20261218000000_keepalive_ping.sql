-- Cloudflare C1: keep-alive ping for the free-tier project.
-- A cron Worker calls public.keepalive_ping(p_token) a few times a day so
-- the project sees real database activity in quiet weeks. Honest limit:
-- this reduces the inactivity-pause risk, it does not guarantee against it.
--
-- Safety shape: the state table has RLS on, no policies and no direct
-- grants, so anon/authenticated cannot read or write it directly. The only
-- door is this security-definer function. It requires a secret token whose
-- SHA-256 hash is stored in the state row (set out of band, never in this
-- repo; the token itself lives only as a Worker secret), because the
-- publishable key is public by design and an unauthenticated RPC could be
-- hammered to drain the free-tier quota. With the right token it writes at
-- most once an hour (the WHERE guard) and returns nothing but the
-- last-ping timestamp. Wrong or missing token returns null and writes
-- nothing. If the state row is ever deleted the ping returns null and the
-- Worker fails visibly instead of pretending to work.

create table if not exists public.keepalive_state (
  id integer primary key check (id = 1),
  last_ping_at timestamptz not null default now(),
  token_hash text
);

alter table public.keepalive_state
  add column if not exists token_hash text;

insert into public.keepalive_state (id) values (1)
on conflict (id) do nothing;

alter table public.keepalive_state enable row level security;
revoke all on public.keepalive_state from anon, authenticated;

create or replace function public.keepalive_ping(p_token text)
returns timestamptz
language plpgsql
security definer
set search_path = ''
set lock_timeout = '2s'
as $$
declare
  stored_hash text;
  result timestamptz;
begin
  select token_hash into stored_hash
    from public.keepalive_state
   where id = 1;

  if stored_hash is null
     or p_token is null
     or encode(sha256(convert_to(p_token, 'UTF8')), 'hex') <> stored_hash then
    return null;
  end if;

  update public.keepalive_state
     set last_ping_at = now()
   where id = 1
     and last_ping_at < now() - interval '1 hour'
  returning last_ping_at into result;

  if result is null then
    select last_ping_at into result
      from public.keepalive_state
     where id = 1;
  end if;

  return result;
end;
$$;

revoke all on function public.keepalive_ping(text) from public;
revoke all on function public.keepalive_ping(text) from authenticated;
grant execute on function public.keepalive_ping(text) to anon;

-- An earlier draft of this migration created a token-less overload; make
-- sure no environment keeps it as an unauthenticated bypass.
drop function if exists public.keepalive_ping();

-- Set the token hash out of band after applying (never commit the token):
--   update public.keepalive_state
--      set token_hash = encode(sha256(convert_to('<token>', 'UTF8')), 'hex')
--    where id = 1;
-- and store the same token as the Worker secret:
--   wrangler secret put KEEPALIVE_TOKEN
