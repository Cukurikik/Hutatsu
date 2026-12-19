-- S1 database hygiene: pg_cron cleanup, advisor indexes, Vault access
-- for Edge Function secrets. Idempotent: safe to re-run.
--
-- Scope and honest limits:
-- * Target is the owner's Supabase project (profiles / tv_pairings /
--   watch_rooms / avatars / keepalive / sync leases / sync merge).
--   Do NOT apply this on the VPS sync database: the orphan-row
--   cleanup keys off this project's auth.users, and a different
--   auth population would make live rows look orphaned.
--   The legacy cloud-data tables (mylist, history, ...) do not exist
--   there; every statement touching them is guarded by to_regclass
--   so this file also applies cleanly where they do exist and where
--   they do not. Nothing here creates those tables.
-- * No secret values in this file. Vault values are set out of band
--   by the owner (see supabase/SUPABASE-S1.md); until then
--   public.edge_secret returns null and callers must fail closed.
-- * Extension creation is guarded: if pg_cron / supabase_vault are
--   unavailable in the environment, this migration still applies,
--   raises a WARNING, and the cleanup function can be called by
--   hand. After applying on the live project, verify the cron job
--   exists (query in supabase/SUPABASE-S1.md) -- a warning in the
--   apply log means the schedule is NOT installed.
-- * Deliberately NOT pruned: sync_mutations (idempotency ledger,
--   see 20261218020000) and profile_sync_leases rows (fencing token
--   must stay monotonic, see 20261218010000). Storage objects are
--   not deleted by SQL: removing a storage.objects row does not
--   remove the underlying object, so avatar cleanup stays an
--   API-side job, not a cron SQL job.

-- ── extensions (guarded, loud on failure) ─────────────────────────────
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron')
     and not exists (select 1 from pg_extension where extname = 'pg_cron') then
    begin
      execute 'create extension if not exists pg_cron';
    exception when others then
      raise warning 'S1: pg_cron could not be created (%); '
        'verify the cleanup schedule after applying', sqlerrm;
    end;
  elsif not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'S1: pg_cron extension is not available here; '
      'verify the cleanup schedule after applying';
  end if;

  if exists (select 1 from pg_available_extensions
             where name = 'supabase_vault')
     and not exists (select 1 from pg_extension
                     where extname = 'supabase_vault') then
    begin
      execute 'create extension if not exists supabase_vault';
    exception when others then
      raise warning 'S1: supabase_vault could not be created (%); '
        'edge_secret returns null until Vault exists', sqlerrm;
    end;
  elsif not exists (select 1 from pg_extension
                    where extname = 'supabase_vault') then
    raise warning 'S1: supabase_vault extension is not available '
      'here; edge_secret returns null until Vault exists';
  end if;
end $$;

-- ── advisor indexes (guarded per table) ───────────────────────────────
-- Findings behind each index:
-- * tv_pairings(code, status): pair-tv looks rows up by code with a
--   pending-status filter (drop / info / approve); the old code-only
--   index still scans every historical row sharing a code.
-- * tv_pairings(expires_at) + partial consumed index: the cleanup
--   predicates below.
-- * watch_rooms(host_key): RLS update policy filters on host_key;
--   the primary key is code, so host checks were unindexed.
-- * watch_rooms(updated_at): stale-room cleanup predicate.
-- * profile_mylist_categories(user_key, profile_id, category_id):
--   foreign key to profile_list_categories whose columns are not a
--   prefix of this table's primary key (unindexed FK; category
--   deletes seq-scanned the join table). Every other FK in the repo
--   schema is a primary-key prefix and needs no extra index.
-- Owner-surface RLS policies already wrap auth.uid() in (select ...)
-- (20261215000000), so no policy rewrite is needed here. The legacy
-- policies in 0002/0004/0005/0007/series_groups/notifications still
-- call auth.uid() unwrapped; those tables are not on the owner
-- project and their policies are left untouched on purpose (see
-- supabase/SUPABASE-S1.md).
do $$
declare
  spec record;
begin
  for spec in
    select * from (values
      ('public.tv_pairings', 'idx_tv_pairings_code_status',
       'create index if not exists idx_tv_pairings_code_status '
       'on public.tv_pairings (code, status)'),
      ('public.tv_pairings', 'idx_tv_pairings_expires_at',
       'create index if not exists idx_tv_pairings_expires_at '
       'on public.tv_pairings (expires_at)'),
      ('public.tv_pairings', 'idx_tv_pairings_consumed_created',
       'create index if not exists idx_tv_pairings_consumed_created '
       'on public.tv_pairings (created_at) where status = ''consumed'''),
      ('public.watch_rooms', 'idx_watch_rooms_host_key',
       'create index if not exists idx_watch_rooms_host_key '
       'on public.watch_rooms (host_key)'),
      ('public.watch_rooms', 'idx_watch_rooms_updated_at',
       'create index if not exists idx_watch_rooms_updated_at '
       'on public.watch_rooms (updated_at)'),
      ('public.profile_mylist_categories',
       'idx_profile_mylist_categories_category',
       'create index if not exists '
       'idx_profile_mylist_categories_category '
       'on public.profile_mylist_categories '
       '(user_key, profile_id, category_id)')
    ) as t(table_name, index_name, ddl)
  loop
    if to_regclass(spec.table_name) is not null then
      execute spec.ddl;
    end if;
  end loop;
  -- The composite (code, status) index covers code-only lookups by
  -- prefix; the original code-only index is now redundant write cost.
  if to_regclass('public.tv_pairings') is not null then
    execute 'drop index if exists public.idx_tv_pairings_code';
  end if;
end $$;

-- The client never writes watch_rooms.updated_at (insert default
-- only; the 4 s host beat is broadcast with zero database writes),
-- so without this trigger "stale" would mean "created long ago"
-- instead of "inactive". Maintain it on every real row update
-- (episode change, pause/stop anchor, host transfer, end).
create or replace function public.touch_watch_rooms_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := clock_timestamp();
  return new;
end;
$$;

revoke all on function public.touch_watch_rooms_updated_at()
  from public, anon, authenticated;

do $$
begin
  if to_regclass('public.watch_rooms') is not null then
    execute 'drop trigger if exists watch_rooms_touch_updated_at '
            'on public.watch_rooms';
    execute 'create trigger watch_rooms_touch_updated_at '
            'before update on public.watch_rooms '
            'for each row '
            'execute function public.touch_watch_rooms_updated_at()';
  end if;
end $$;

-- ── cleanup function ──────────────────────────────────────────────────
-- One bounded pass, safe to call by hand or from pg_cron:
-- * tv_pairings: expired more than 1 hour ago (client TTL is
--   5 minutes; the hour absorbs TV clock skew), plus consumed rows
--   older than 15 minutes so a collected app_secret / tracker_blob
--   does not linger in the table until expiry.
-- * watch_rooms: host account gone, or no row update for 7 days
--   (updated_at is maintained by the touch trigger above; the 4 s
--   host beat is broadcast-only and does not count as activity, so
--   a room with no episode/anchor/host change for a week is dead,
--   and clients have no delete policy, so without this rooms
--   accumulate forever).
-- * Orphan user_key rows (legacy tables, when present): user_key is
--   a UUID with no matching auth.users row. Non-UUID keys are
--   pre-migration legacy ids awaiting claim and are NEVER touched.
--   A row can only be written by a signed-in user, so a UUID key
--   with no auth row means the account was deleted; the data is
--   orphaned and removed for privacy, not just tidiness.
-- * Orphan auth accounts: never confirmed (email and phone), never
--   signed in, no profile row, older than 30 days. Anything
--   confirmed, ever signed in, or holding a profile is untouched;
--   a deleted never-confirmed account loses nothing and can simply
--   register again.
-- Every delete is batch-limited so one run cannot hold a huge
-- transaction; the daily schedule drains any backlog over time.
create or replace function public.hutatsu_db_cleanup()
returns jsonb
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
set statement_timeout = '120s'
as $$
declare
  uuid_re constant text :=
    '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    '[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  batch constant integer := 5000;
  now_ms bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  has_auth boolean := to_regclass('auth.users') is not null;
  counts jsonb := '{}'::jsonb;
  n integer;
  total integer;
  tbl text;
  predicate text;
begin
  if not pg_try_advisory_xact_lock(hashtext('hutatsu_db_cleanup'), 1) then
    return jsonb_build_object('skipped', 'already_running');
  end if;

  -- tv_pairings -------------------------------------------------------
  n := 0;
  if to_regclass('public.tv_pairings') is not null then
    delete from public.tv_pairings
     where ctid in (
       select ctid from public.tv_pairings
        where expires_at < now_ms - 3600000
           or (status = 'consumed'
               and created_at < clock_timestamp() - interval '15 minutes')
        limit batch);
    get diagnostics n = row_count;
  end if;
  counts := counts || jsonb_build_object('tv_pairings', n);

  -- watch_rooms -------------------------------------------------------
  n := 0;
  if to_regclass('public.watch_rooms') is not null then
    if has_auth then
      delete from public.watch_rooms
       where ctid in (
         select ctid from public.watch_rooms w
          where w.updated_at < clock_timestamp() - interval '7 days'
             or (w.host_key ~ uuid_re and not exists (
                   select 1 from auth.users u
                    where u.id::text = w.host_key))
          limit batch);
    else
      delete from public.watch_rooms
       where ctid in (
         select ctid from public.watch_rooms
          where updated_at < clock_timestamp() - interval '7 days'
          limit batch);
    end if;
    get diagnostics n = row_count;
  end if;
  counts := counts || jsonb_build_object('watch_rooms', n);

  -- orphan user_key rows in legacy tables (children before parents
  -- so cascade deletes do not double-count) ---------------------------
  total := 0;
  if has_auth then
    foreach tbl in array array[
      'profile_mylist_categories', 'profile_list_categories',
      'profile_mylist', 'profile_history', 'profile_reading_history',
      'mylist', 'history', 'reading_history', 'backups',
      'series_groups', 'subscriptions', 'notifications',
      'mylist_sync_tombstones', 'mylist_sync_clock',
      'viewer_profiles'
    ] loop
      if to_regclass('public.' || tbl) is not null then
        execute format(
          'delete from public.%I where ctid in ('
          '  select ctid from public.%I t'
          '   where t.user_key ~ $1 and not exists ('
          '     select 1 from auth.users u where u.id::text = t.user_key)'
          '   limit $2)', tbl, tbl)
          using uuid_re, batch;
        get diagnostics n = row_count;
        total := total + n;
        if n > 0 then
          counts := counts || jsonb_build_object('orphan_' || tbl, n);
        end if;
      end if;
    end loop;
  end if;
  counts := counts || jsonb_build_object('orphan_user_rows', total);

  -- orphan auth accounts ----------------------------------------------
  n := 0;
  if has_auth then
    predicate :=
      'email_confirmed_at is null and last_sign_in_at is null '
      'and created_at < clock_timestamp() - interval ''30 days''';
    if exists (select 1 from information_schema.columns
                where table_schema = 'auth' and table_name = 'users'
                  and column_name = 'phone_confirmed_at') then
      predicate := predicate || ' and phone_confirmed_at is null';
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'auth' and table_name = 'users'
                  and column_name = 'is_anonymous') then
      predicate := predicate
        || ' and coalesce(is_anonymous, false) = false';
    end if;
    if to_regclass('public.profiles') is not null then
      predicate := predicate
        || ' and not exists (select 1 from public.profiles p'
        || ' where p.id = auth.users.id)';
    end if;
    execute format(
      'delete from auth.users where id in ('
      '  select id from auth.users where %s limit $1)', predicate)
      using 500;
    get diagnostics n = row_count;
  end if;
  counts := counts || jsonb_build_object('orphan_auth_accounts', n);

  return counts || jsonb_build_object(
    'ran_at', clock_timestamp());
end;
$$;

comment on function public.hutatsu_db_cleanup() is
  'S1 daily hygiene: expired tv_pairings, dead watch_rooms, orphan '
  'user_key rows, never-confirmed orphan auth accounts. Batch-limited, '
  'advisory-locked, service_role/postgres only.';

revoke all on function public.hutatsu_db_cleanup()
  from public, anon, authenticated;
grant execute on function public.hutatsu_db_cleanup() to service_role;

-- ── Vault access for Edge Functions ───────────────────────────────────
-- The only door from an Edge Function (service role) to Vault
-- secrets: an allowlist of names, everything else returns null.
-- Anon/authenticated cannot execute it at all. Values are created
-- out of band by the owner; this migration creates none, so until
-- the owner sets them the function returns null and the caller must
-- fail closed (no fallback secret is invented here).
create or replace function public.edge_secret(p_name text)
returns text
language plpgsql
security definer
set search_path = ''
set lock_timeout = '2s'
as $$
declare
  result text;
begin
  if p_name is null or p_name not in (
       'pair_tv_anilist_client_secret',
       'pair_tv_simkl_client_secret') then
    return null;
  end if;
  if to_regclass('vault.decrypted_secrets') is null then
    raise warning 'S1: vault.decrypted_secrets missing; '
      'edge_secret(%) returns null', p_name;
    return null;
  end if;
  execute 'select decrypted_secret from vault.decrypted_secrets '
          'where name = $1 limit 1'
    into result using p_name;
  return result;
end;
$$;

comment on function public.edge_secret(text) is
  'S1: allowlisted Vault secret lookup for Edge Functions '
  '(service_role only). Returns null when unset; fail closed.';

revoke all on function public.edge_secret(text)
  from public, anon, authenticated;
grant execute on function public.edge_secret(text) to service_role;

-- ── daily schedule (idempotent) ───────────────────────────────────────
do $$
begin
  if to_regclass('cron.job') is not null then
    execute 'select cron.unschedule(jobid) from cron.job '
            'where jobname = $1' using 'hutatsu-db-cleanup';
    execute 'select cron.schedule($1, $2, $3)'
      using 'hutatsu-db-cleanup', '17 3 * * *',
            'select public.hutatsu_db_cleanup()';
  else
    raise warning 'S1: cron schema missing; hutatsu-db-cleanup '
      'schedule NOT installed (call hutatsu_db_cleanup() by hand)';
  end if;
end $$;

notify pgrst, 'reload schema';
