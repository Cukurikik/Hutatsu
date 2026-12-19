-- S1 database hygiene: synthetic rows only, rolled back.
-- Run against the owner Supabase project AFTER applying
-- 20261219000000_db_hygiene_cron_vault.sql, or against the local
-- stub harness (vanilla Postgres + auth/cron/vault stubs).
--
-- Honest limits: cleanup also matches real eligible rows inside this
-- transaction, so seeded-row assertions check presence/absence by id,
-- not exact counts; rollback restores everything. If the live
-- backlog of expired pairings exceeds one 5000-row batch, seeded
-- rows may survive the first pass -- that failure means the daily
-- cron is not draining, which is itself the signal. Vault values
-- are owner-set out of band, so the allowlisted name is not asserted
-- to be null here (it legitimately holds a value after S3); only
-- the non-allowlist and role-denial behaviour is pinned.
begin;

-- Synthetic accounts:
--   e1 old, never confirmed, no profile      -> deleted
--   e2 old, never confirmed, has profile     -> kept
--   e3 old, confirmed                        -> kept
--   e4 young, never confirmed                -> kept
--   e5 old, never confirmed, signed in once  -> kept
--   e6 confirmed host/owner for kept rows    -> kept
insert into auth.users (id) values
  ('00000000-0000-4000-8000-0000000000e1'),
  ('00000000-0000-4000-8000-0000000000e2'),
  ('00000000-0000-4000-8000-0000000000e3'),
  ('00000000-0000-4000-8000-0000000000e4'),
  ('00000000-0000-4000-8000-0000000000e5'),
  ('00000000-0000-4000-8000-0000000000e6');
update auth.users
   set created_at = clock_timestamp() - interval '31 days'
 where id::text like '%0000000000e%'
   and id <> '00000000-0000-4000-8000-0000000000e4';
update auth.users set email_confirmed_at = clock_timestamp()
 where id in ('00000000-0000-4000-8000-0000000000e3',
              '00000000-0000-4000-8000-0000000000e6');
update auth.users set last_sign_in_at = clock_timestamp()
 where id = '00000000-0000-4000-8000-0000000000e5';
insert into public.profiles (id)
values ('00000000-0000-4000-8000-0000000000e2'),
       ('00000000-0000-4000-8000-0000000000e6');

-- Pairings: expired, fresh pending, old consumed, fresh consumed.
insert into public.tv_pairings
  (id, code, tv_secret, status, expires_at, created_at) values
  ('00000000-0000-4000-8000-0000000000f1', 'S1TEST01',
   's1-test-secret-0001', 'pending',
   (extract(epoch from clock_timestamp()) * 1000)::bigint - 7200000,
   clock_timestamp() - interval '2 hours'),
  ('00000000-0000-4000-8000-0000000000f2', 'S1TEST02',
   's1-test-secret-0002', 'pending',
   (extract(epoch from clock_timestamp()) * 1000)::bigint + 300000,
   clock_timestamp()),
  ('00000000-0000-4000-8000-0000000000f3', 'S1TEST03',
   's1-test-secret-0003', 'consumed',
   (extract(epoch from clock_timestamp()) * 1000)::bigint + 300000,
   clock_timestamp() - interval '1 hour'),
  ('00000000-0000-4000-8000-0000000000f4', 'S1TEST04',
   's1-test-secret-0004', 'consumed',
   (extract(epoch from clock_timestamp()) * 1000)::bigint + 300000,
   clock_timestamp());

-- Rooms: stale, fresh, fresh but host account gone, and stale-then-
-- updated (the touch trigger must refresh updated_at so an active
-- old room is kept).
insert into public.watch_rooms (code, host_key, updated_at) values
  ('S1ROOM01', '00000000-0000-4000-8000-0000000000e6',
   clock_timestamp() - interval '8 days'),
  ('S1ROOM02', '00000000-0000-4000-8000-0000000000e6',
   clock_timestamp()),
  ('S1ROOM03', '00000000-0000-4000-8000-0000000000e9',
   clock_timestamp()),
  ('S1ROOM04', '00000000-0000-4000-8000-0000000000e6',
   clock_timestamp() - interval '8 days');
update public.watch_rooms set status = 'live' where code = 'S1ROOM04';

-- Orphan user_key rows, only where the legacy table exists:
-- UUID orphan deleted, legacy non-UUID key kept, real user kept.
do $$
begin
  if to_regclass('public.mylist') is not null then
    insert into public.mylist (user_key, source_id, item_id) values
      ('00000000-0000-4000-8000-0000000000e9', 's1', 'orphan'),
      ('legacy-appwrite-id-s1', 's1', 'legacy'),
      ('00000000-0000-4000-8000-0000000000e6', 's1', 'real');
  end if;
end $$;

do $$
declare
  result jsonb;
  second jsonb;
begin
  result := public.hutatsu_db_cleanup();
  raise notice 'S1 cleanup first pass: %', result;

  -- Pairings.
  if exists (select 1 from public.tv_pairings
              where id = '00000000-0000-4000-8000-0000000000f1') then
    raise exception 'expired pairing survived cleanup';
  end if;
  if exists (select 1 from public.tv_pairings
              where id = '00000000-0000-4000-8000-0000000000f3') then
    raise exception 'old consumed pairing survived cleanup';
  end if;
  if not exists (select 1 from public.tv_pairings
                  where id = '00000000-0000-4000-8000-0000000000f2') then
    raise exception 'fresh pending pairing was deleted';
  end if;
  if not exists (select 1 from public.tv_pairings
                  where id = '00000000-0000-4000-8000-0000000000f4') then
    raise exception 'fresh consumed pairing was deleted';
  end if;

  -- Rooms.
  if exists (select 1 from public.watch_rooms where code = 'S1ROOM01') then
    raise exception 'stale room survived cleanup';
  end if;
  if exists (select 1 from public.watch_rooms where code = 'S1ROOM03') then
    raise exception 'orphan-host room survived cleanup';
  end if;
  if not exists (select 1 from public.watch_rooms
                  where code = 'S1ROOM02') then
    raise exception 'fresh room was deleted';
  end if;
  if not exists (select 1 from public.watch_rooms
                  where code = 'S1ROOM04') then
    raise exception 'recently updated old room was deleted '
      '(touch trigger missing?)';
  end if;

  -- Accounts.
  if exists (select 1 from auth.users
              where id = '00000000-0000-4000-8000-0000000000e1') then
    raise exception 'orphan auth account survived cleanup';
  end if;
  if (select count(*) from auth.users
       where id in ('00000000-0000-4000-8000-0000000000e2',
                    '00000000-0000-4000-8000-0000000000e3',
                    '00000000-0000-4000-8000-0000000000e4',
                    '00000000-0000-4000-8000-0000000000e5',
                    '00000000-0000-4000-8000-0000000000e6')) <> 5 then
    raise exception 'a protected auth account was deleted';
  end if;

  -- Legacy orphan rows.
  if to_regclass('public.mylist') is not null then
    if exists (select 1 from public.mylist
                where user_key = '00000000-0000-4000-8000-0000000000e9'
                  and item_id = 'orphan') then
      raise exception 'orphan user_key row survived cleanup';
    end if;
    if not exists (select 1 from public.mylist
                    where user_key = 'legacy-appwrite-id-s1') then
      raise exception 'legacy non-UUID row was deleted';
    end if;
    if not exists (select 1 from public.mylist
                    where user_key =
                      '00000000-0000-4000-8000-0000000000e6'
                      and item_id = 'real') then
      raise exception 'real user row was deleted';
    end if;
  end if;

  -- Second pass in the same transaction: nothing left to delete.
  second := public.hutatsu_db_cleanup();
  raise notice 'S1 cleanup second pass: %', second;
  if (second ->> 'tv_pairings')::integer <> 0
     or (second ->> 'watch_rooms')::integer <> 0
     or (second ->> 'orphan_user_rows')::integer <> 0
     or (second ->> 'orphan_auth_accounts')::integer <> 0 then
    raise exception 'second cleanup pass still deleted rows: %', second;
  end if;

  -- Vault door: non-allowlisted names never resolve.
  if public.edge_secret('not_allowlisted_s1') is not null then
    raise exception 'edge_secret resolved a non-allowlisted name';
  end if;
  if public.edge_secret(null) is not null then
    raise exception 'edge_secret resolved a null name';
  end if;

  -- Cron schedule present exactly once, where pg_cron exists.
  if to_regclass('cron.job') is not null then
    if (select count(*) from cron.job
         where jobname = 'hutatsu-db-cleanup') <> 1 then
      raise exception 'hutatsu-db-cleanup cron job missing or duplicated';
    end if;
  end if;
end $$;

-- API roles cannot call either function.
set local role authenticated;
do $$
begin
  begin
    perform public.hutatsu_db_cleanup();
    raise exception 'authenticated could run hutatsu_db_cleanup';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.edge_secret('pair_tv_simkl_client_secret');
    raise exception 'authenticated could run edge_secret';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

set local role anon;
do $$
begin
  begin
    perform public.hutatsu_db_cleanup();
    raise exception 'anon could run hutatsu_db_cleanup';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.edge_secret('pair_tv_simkl_client_secret');
    raise exception 'anon could run edge_secret';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

rollback;
