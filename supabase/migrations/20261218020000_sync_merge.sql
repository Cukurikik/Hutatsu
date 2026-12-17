-- Cloudflare C3: sync merge schema + RPCs (Postgres is the authority).
--
-- The C2 Worker (hutatsu-sync) verifies the caller's Supabase JWT and
-- forwards that same JWT to these RPCs, so identity here is auth.uid()
-- and nothing inside the batch is trusted for identity. There is no
-- service-role path: anon/public are revoked, only `authenticated`
-- may execute, and the tables have RLS on with no policies and no
-- direct grants, so the RPCs below are the only doors.
--
-- Collections (the 8 degraded CloudPostgrest remotes, inventoried
-- from the client code; notify_sync owns two tables, hence 9 names):
--   mylist            (my_list.dart; profile_mylist folds in here,
--                      profile scope lives inside the payload/item id)
--   history           (watch_history.dart; profile_history likewise)
--   reading_history   (read_history.dart; profile variant likewise)
--   viewer_profiles   (viewer_profile.dart)
--   categories        (category_store.dart; list/mylist category
--                      tables and profile variants fold in here)
--   series_groups     (series_groups.dart)
--   subscriptions     (notify_sync.dart)
--   notifications     (notify_sync.dart)
--   backups           (backup_cloud.dart)
-- Unknown collections are rejected: the allowlist is fail-closed and
-- a new collection needs a deliberate migration, not a client guess.
--
-- Merge rule (conservative, fail-closed): per-collection merge
-- semantics (progress=max, history=union, settings=LWW, ...) are an
-- owner decision that has NOT been made yet, so this migration
-- invents none of them. Every collection uses optimistic concurrency:
-- a mutation applies only when its base_version equals the stored
-- version (0 / absent means "must not exist yet"). Otherwise the
-- mutation is answered with an explicit per-item `conflict` carrying
-- the server version/seq/payload/tombstone so the client can
-- reconcile. Nothing is ever silently overwritten, and no client
-- clock is consulted for ordering.
--
-- Idempotency: every client_mutation_id is recorded with a hash of
-- the mutation and its result. Replaying the same id with the same
-- content returns the stored result (flagged replayed) and changes
-- nothing; reusing the id with different content is an explicit
-- conflict, never an apply. The ledger is never pruned by this
-- migration; even if it were pruned later, a stale replay would hit
-- the base_version check and conflict instead of double-applying.
--
-- Ordering: server_seq is allocated from a per-user counter row
-- locked FOR UPDATE inside the push transaction, so seq values for
-- one user are strictly monotonic with no gaps from applied
-- mutations and pull cursors never depend on client clocks.
--
-- Tombstones: a delete keeps the row with deleted_at set and payload
-- cleared, and it is pulled like any other change so other devices
-- learn of the deletion. There is deliberately NO purge here:
-- tombstones must outlive the longest offline device (grace of at
-- least 90 days, and only once every active device has pulled past
-- the seq). Purging early resurrects deleted items, so retention is
-- the safe default until a reviewed compaction exists.
--
-- Limits mirror the C2 Worker exactly (defense in depth, the RPC
-- does not trust the Worker to have checked): 1..50 mutations per
-- batch, each mutation <= 32 KB serialized, client_mutation_id
-- 1..128 chars, item_id 1..256 chars, no padded ids, duplicate
-- mutation ids or duplicate (collection, item_id) in one batch
-- reject the whole batch before anything applies. Pull limit is
-- 1..100. The backups collection inherits the 32 KB cap: an
-- oversized backup payload is rejected explicitly, never truncated
-- (chunking / separate backup transport is a C5 decision).

create table if not exists public.sync_items (
  user_id uuid not null references auth.users(id) on delete cascade,
  collection text not null check (collection in (
    'mylist', 'history', 'reading_history', 'viewer_profiles',
    'categories', 'series_groups', 'subscriptions', 'notifications',
    'backups')),
  item_id text not null check (length(item_id) between 1 and 256),
  payload jsonb,
  version bigint not null check (version >= 1),
  server_seq bigint not null check (server_seq >= 1),
  deleted_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key (user_id, collection, item_id),
  check ((deleted_at is null) = (payload is not null))
);

create index if not exists sync_items_user_seq_idx
  on public.sync_items (user_id, server_seq);

create table if not exists public.sync_user_state (
  user_id uuid primary key references auth.users(id) on delete cascade,
  next_seq bigint not null default 1 check (next_seq >= 1)
);

create table if not exists public.sync_mutations (
  user_id uuid not null references auth.users(id) on delete cascade,
  client_mutation_id text not null
    check (length(client_mutation_id) between 1 and 128),
  mutation_hash text not null,
  result jsonb not null,
  created_at timestamptz not null default now(),
  primary key (user_id, client_mutation_id)
);

alter table public.sync_items enable row level security;
alter table public.sync_user_state enable row level security;
alter table public.sync_mutations enable row level security;
-- Deliberately no policies: direct table access is denied for every
-- API role; only the security-definer RPCs below may touch the rows.
revoke all on public.sync_items from public, anon, authenticated;
revoke all on public.sync_user_state from public, anon, authenticated;
revoke all on public.sync_mutations from public, anon, authenticated;

create or replace function public.sync_push(p_batch jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_mutations jsonb;
  v_mutation jsonb;
  v_results jsonb := '[]'::jsonb;
  v_result jsonb;
  v_seen_ids text[] := '{}';
  v_seen_items text[] := '{}';
  v_id text;
  v_collection text;
  v_item_id text;
  v_base_version bigint;
  v_deleted boolean;
  v_payload jsonb;
  v_hash text;
  v_ledger record;
  v_item record;
  v_next_seq bigint;
  v_seq bigint;
  v_version bigint;
begin
  if v_user_id is null then
    return jsonb_build_object('ok', false, 'error', 'sign_in_required');
  end if;

  if p_batch is null or jsonb_typeof(p_batch) <> 'object'
     or jsonb_typeof(p_batch -> 'mutations') is distinct from 'array' then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;
  v_mutations := p_batch -> 'mutations';
  if jsonb_array_length(v_mutations) not between 1 and 50 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request',
                              'max_mutations', 50);
  end if;

  -- Validate the whole batch before applying anything: a malformed
  -- batch applies nothing at all.
  for v_mutation in select value from jsonb_array_elements(v_mutations) loop
    if jsonb_typeof(v_mutation) <> 'object'
       or octet_length(v_mutation::text) > 32768 then
      return jsonb_build_object('ok', false, 'error', 'invalid_request');
    end if;
    v_id := v_mutation ->> 'client_mutation_id';
    v_collection := v_mutation ->> 'collection';
    v_item_id := v_mutation ->> 'item_id';
    if v_id is null or length(v_id) not between 1 and 128
       or btrim(v_id) <> v_id
       or v_collection is null or v_collection not in (
         'mylist', 'history', 'reading_history', 'viewer_profiles',
         'categories', 'series_groups', 'subscriptions',
         'notifications', 'backups')
       or v_item_id is null or length(v_item_id) not between 1 and 256
       or btrim(v_item_id) <> v_item_id then
      return jsonb_build_object('ok', false, 'error', 'invalid_request');
    end if;
    if v_mutation ? 'base_version'
       and (jsonb_typeof(v_mutation -> 'base_version') <> 'number'
            or (v_mutation ->> 'base_version') !~ '^[0-9]{1,18}$') then
      return jsonb_build_object('ok', false, 'error', 'invalid_request');
    end if;
    if v_mutation ? 'deleted'
       and jsonb_typeof(v_mutation -> 'deleted') <> 'boolean' then
      return jsonb_build_object('ok', false, 'error', 'invalid_request');
    end if;
    if coalesce((v_mutation ->> 'deleted')::boolean, false) = false
       and (not (v_mutation ? 'payload')
            or jsonb_typeof(v_mutation -> 'payload') = 'null') then
      return jsonb_build_object('ok', false, 'error', 'invalid_request');
    end if;
    if v_id = any (v_seen_ids)
       or (v_collection || '/' || v_item_id) = any (v_seen_items) then
      return jsonb_build_object('ok', false, 'error', 'invalid_request');
    end if;
    v_seen_ids := v_seen_ids || v_id;
    v_seen_items := v_seen_items || (v_collection || '/' || v_item_id);
  end loop;

  -- Serialize seq allocation per user for the whole batch.
  insert into public.sync_user_state (user_id) values (v_user_id)
  on conflict (user_id) do nothing;
  select next_seq into v_next_seq
  from public.sync_user_state
  where user_id = v_user_id
  for update;

  for v_mutation in select value from jsonb_array_elements(v_mutations) loop
    v_id := v_mutation ->> 'client_mutation_id';
    v_collection := v_mutation ->> 'collection';
    v_item_id := v_mutation ->> 'item_id';
    v_base_version := coalesce((v_mutation ->> 'base_version')::bigint, 0);
    v_deleted := coalesce((v_mutation ->> 'deleted')::boolean, false);
    v_payload := case when v_deleted then null
                      else v_mutation -> 'payload' end;
    -- jsonb text output is canonical (key order normalized), so the
    -- hash is stable for a byte-different but equal replay.
    v_hash := md5(v_mutation::text);

    select mutation_hash, result into v_ledger
    from public.sync_mutations
    where user_id = v_user_id and client_mutation_id = v_id;

    if found then
      if v_ledger.mutation_hash = v_hash then
        v_result := v_ledger.result || jsonb_build_object('replayed', true);
      else
        v_result := jsonb_build_object(
          'client_mutation_id', v_id,
          'collection', v_collection,
          'item_id', v_item_id,
          'status', 'conflict',
          'error', 'mutation_id_reused');
      end if;
      v_results := v_results || jsonb_build_array(v_result);
      continue;
    end if;

    select version, server_seq, payload, deleted_at into v_item
    from public.sync_items
    where user_id = v_user_id
      and collection = v_collection
      and item_id = v_item_id
    for update;

    if not found and v_base_version = 0 then
      -- Create (or a tombstone for an item the server never saw, so
      -- a stale device creating it later conflicts instead of
      -- resurrecting it silently).
      v_seq := v_next_seq;
      v_next_seq := v_next_seq + 1;
      insert into public.sync_items (
        user_id, collection, item_id, payload, version, server_seq,
        deleted_at, updated_at)
      values (
        v_user_id, v_collection, v_item_id, v_payload, 1, v_seq,
        case when v_deleted then clock_timestamp() end,
        clock_timestamp());
      v_result := jsonb_build_object(
        'client_mutation_id', v_id,
        'collection', v_collection,
        'item_id', v_item_id,
        'status', 'applied',
        'version', 1,
        'server_seq', v_seq,
        'deleted', v_deleted);
    elsif found and v_base_version = v_item.version then
      v_seq := v_next_seq;
      v_next_seq := v_next_seq + 1;
      v_version := v_item.version + 1;
      update public.sync_items
      set payload = v_payload,
          version = v_version,
          server_seq = v_seq,
          deleted_at = case when v_deleted then clock_timestamp() end,
          updated_at = clock_timestamp()
      where user_id = v_user_id
        and collection = v_collection
        and item_id = v_item_id;
      v_result := jsonb_build_object(
        'client_mutation_id', v_id,
        'collection', v_collection,
        'item_id', v_item_id,
        'status', 'applied',
        'version', v_version,
        'server_seq', v_seq,
        'deleted', v_deleted);
    else
      -- Explicit conflict: report the server truth, change nothing.
      v_result := jsonb_build_object(
        'client_mutation_id', v_id,
        'collection', v_collection,
        'item_id', v_item_id,
        'status', 'conflict',
        'error', 'base_version_conflict',
        'server_version', case when v_item.version is null
                               then 0 else v_item.version end,
        'server_seq', v_item.server_seq,
        'server_deleted', v_item.deleted_at is not null,
        'server_payload', v_item.payload);
    end if;

    insert into public.sync_mutations (
      user_id, client_mutation_id, mutation_hash, result)
    values (v_user_id, v_id, v_hash, v_result);
    v_results := v_results || jsonb_build_array(v_result);
  end loop;

  update public.sync_user_state
  set next_seq = v_next_seq
  where user_id = v_user_id;

  return jsonb_build_object(
    'ok', true,
    'results', v_results,
    'latest_seq', v_next_seq - 1);
end;
$$;

create or replace function public.sync_pull(
  p_since_seq bigint,
  p_limit integer,
  p_collection text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_limit integer := coalesce(p_limit, 50);
  v_items jsonb;
  v_cursor bigint;
  v_has_more boolean;
begin
  if v_user_id is null then
    return jsonb_build_object('ok', false, 'error', 'sign_in_required');
  end if;
  if p_since_seq is null or p_since_seq < 0
     or v_limit not between 1 and 100
     or (p_collection is not null and p_collection not in (
       'mylist', 'history', 'reading_history', 'viewer_profiles',
       'categories', 'series_groups', 'subscriptions',
       'notifications', 'backups')) then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  select coalesce(jsonb_agg(item order by seq), '[]'::jsonb),
         max(seq),
         count(*) > v_limit
  into v_items, v_cursor, v_has_more
  from (
    select server_seq as seq,
           jsonb_build_object(
             'collection', collection,
             'item_id', item_id,
             'payload', payload,
             'version', version,
             'server_seq', server_seq,
             'deleted', deleted_at is not null,
             'deleted_at', deleted_at,
             'updated_at', updated_at) as item
    from public.sync_items
    where user_id = v_user_id
      and server_seq > p_since_seq
      and (p_collection is null or collection = p_collection)
    order by server_seq asc
    limit v_limit + 1
  ) page;

  if v_has_more then
    -- The extra row only proves another page exists; it is not
    -- returned and the cursor stops at the last returned row.
    select coalesce(jsonb_agg(elem order by (elem ->> 'server_seq')::bigint),
                    '[]'::jsonb),
           max((elem ->> 'server_seq')::bigint)
    into v_items, v_cursor
    from (
      select elem
      from jsonb_array_elements(v_items) with ordinality as t(elem, ord)
      where ord <= v_limit
    ) trimmed;
  end if;

  return jsonb_build_object(
    'ok', true,
    'items', v_items,
    'next_cursor', coalesce(v_cursor, p_since_seq),
    'has_more', coalesce(v_has_more, false));
end;
$$;

revoke all on function public.sync_push(jsonb) from public, anon;
revoke all on function public.sync_pull(bigint, integer, text)
  from public, anon;
grant execute on function public.sync_push(jsonb) to authenticated;
grant execute on function public.sync_pull(bigint, integer, text)
  to authenticated;
