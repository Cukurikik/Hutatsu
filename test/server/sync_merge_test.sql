-- Cloudflare C3 sync merge: synthetic users only, rolled back.
-- Run against the owner Supabase project (auth.users + auth.uid()).
-- Honest limit: one session / one transaction (Management API), so
-- concurrent-push serialization (per-user state row FOR UPDATE) is
-- pinned by code inspection, not proven with two live sessions.
begin;

insert into auth.users (id)
values ('00000000-0000-4000-8000-0000000000c3'),
       ('00000000-0000-4000-8000-0000000000c6');

set local role authenticated;
select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000000c3","role":"authenticated"}',
  true);

do $$
declare
  r jsonb;
  r2 jsonb;
begin
  -- Direct table access denied; only RPCs may touch sync rows.
  begin
    perform 1 from public.sync_items;
    raise exception 'authenticated could read sync_items directly';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.sync_items
      (user_id, collection, item_id, payload, version, server_seq)
    values ('00000000-0000-4000-8000-0000000000c3',
            'mylist', 'x', '{}'::jsonb, 1, 1);
    raise exception 'authenticated could insert sync_items directly';
  exception when insufficient_privilege then null;
  end;

  -- Create applies, version 1, seq 1.
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":"m1","collection":"mylist","item_id":"a",
    "base_version":0,"payload":{"title":"A"}}]}'::jsonb);
  if not (r ->> 'ok')::boolean
     or r -> 'results' -> 0 ->> 'status' <> 'applied'
     or (r -> 'results' -> 0 ->> 'version')::bigint <> 1
     or (r -> 'results' -> 0 ->> 'server_seq')::bigint <> 1 then
    raise exception 'create failed: %', r;
  end if;

  -- Idempotent replay: same id + same content, no version/seq move.
  r2 := public.sync_push('{"mutations":[{
    "client_mutation_id":"m1","collection":"mylist","item_id":"a",
    "base_version":0,"payload":{"title":"A"}}]}'::jsonb);
  if r2 -> 'results' -> 0 ->> 'status' <> 'applied'
     or not (r2 -> 'results' -> 0 ->> 'replayed')::boolean
     or (r2 ->> 'latest_seq')::bigint <> 1 then
    raise exception 'replay not idempotent: %', r2;
  end if;

  -- Reused id with different content: explicit conflict, no apply.
  r2 := public.sync_push('{"mutations":[{
    "client_mutation_id":"m1","collection":"mylist","item_id":"a",
    "base_version":1,"payload":{"title":"EVIL"}}]}'::jsonb);
  if r2 -> 'results' -> 0 ->> 'status' <> 'conflict'
     or r2 -> 'results' -> 0 ->> 'error' <> 'mutation_id_reused' then
    raise exception 'mutation id reuse not rejected: %', r2;
  end if;

  -- Stale base_version: explicit conflict with server truth.
  r2 := public.sync_push('{"mutations":[{
    "client_mutation_id":"m2","collection":"mylist","item_id":"a",
    "base_version":0,"payload":{"title":"B"}}]}'::jsonb);
  if r2 -> 'results' -> 0 ->> 'status' <> 'conflict'
     or r2 -> 'results' -> 0 ->> 'error' <> 'base_version_conflict'
     or (r2 -> 'results' -> 0 ->> 'server_version')::bigint <> 1
     or r2 -> 'results' -> 0 -> 'server_payload' ->> 'title' <> 'A' then
    raise exception 'stale base_version not conflict: %', r2;
  end if;

  -- base_version for an item the server never saw: conflict, not
  -- a silent create at a made-up version.
  r2 := public.sync_push('{"mutations":[{
    "client_mutation_id":"m2b","collection":"mylist","item_id":"ghost",
    "base_version":5,"payload":{"title":"G"}}]}'::jsonb);
  if r2 -> 'results' -> 0 ->> 'status' <> 'conflict'
     or (r2 -> 'results' -> 0 ->> 'server_version')::bigint <> 0 then
    raise exception 'ghost base_version not conflict: %', r2;
  end if;

  -- Correct base_version updates to version 2, seq 2.
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":"m3","collection":"history","item_id":"h1",
    "payload":{"pos":10}},
    {"client_mutation_id":"m4","collection":"mylist","item_id":"a",
    "base_version":1,"payload":{"title":"A2"}}]}'::jsonb);
  if r -> 'results' -> 0 ->> 'status' <> 'applied'
     or r -> 'results' -> 1 ->> 'status' <> 'applied'
     or (r -> 'results' -> 1 ->> 'version')::bigint <> 2
     or (r ->> 'latest_seq')::bigint <> 3 then
    raise exception 'batch update failed: %', r;
  end if;

  -- Delete creates a tombstone that pull returns.
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":"m5","collection":"mylist","item_id":"a",
    "base_version":2,"deleted":true}]}'::jsonb);
  if r -> 'results' -> 0 ->> 'status' <> 'applied'
     or not (r -> 'results' -> 0 ->> 'deleted')::boolean then
    raise exception 'delete failed: %', r;
  end if;
  r := public.sync_pull(3, 50, null);
  if jsonb_array_length(r -> 'items') <> 1
     or not (r -> 'items' -> 0 ->> 'deleted')::boolean
     or r -> 'items' -> 0 -> 'payload' <> 'null'::jsonb
     or (r ->> 'next_cursor')::bigint <> 4 then
    raise exception 'tombstone pull failed: %', r;
  end if;

  -- Stale create over tombstone conflicts (no silent resurrection);
  -- resurrect with correct base_version applies.
  r2 := public.sync_push('{"mutations":[{
    "client_mutation_id":"m6","collection":"mylist","item_id":"a",
    "base_version":0,"payload":{"title":"zombie"}}]}'::jsonb);
  if r2 -> 'results' -> 0 ->> 'status' <> 'conflict'
     or not (r2 -> 'results' -> 0 ->> 'server_deleted')::boolean then
    raise exception 'zombie create not conflict: %', r2;
  end if;
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":"m7","collection":"mylist","item_id":"a",
    "base_version":3,"payload":{"title":"back"}}]}'::jsonb);
  if r -> 'results' -> 0 ->> 'status' <> 'applied'
     or (r -> 'results' -> 0 ->> 'version')::bigint <> 4 then
    raise exception 'resurrect failed: %', r;
  end if;

  -- Delete of never-seen item leaves a tombstone.
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":"m8","collection":"categories","item_id":"gone",
    "deleted":true}]}'::jsonb);
  if r -> 'results' -> 0 ->> 'status' <> 'applied' then
    raise exception 'unseen delete failed: %', r;
  end if;

  -- Pull pagination: live rows are history@2, mylist/a@5,
  -- categories/gone@6 (updated rows carry only their latest seq).
  r := public.sync_pull(0, 2, null);
  if jsonb_array_length(r -> 'items') <> 2
     or not (r ->> 'has_more')::boolean
     or (r ->> 'next_cursor')::bigint <> 5 then
    raise exception 'pull page 1 wrong: %', r;
  end if;
  -- Collection filter.
  r := public.sync_pull(0, 50, 'history');
  if jsonb_array_length(r -> 'items') <> 1
     or r -> 'items' -> 0 ->> 'collection' <> 'history' then
    raise exception 'pull filter wrong: %', r;
  end if;

  -- Validation: unknown collection, oversized batch, duplicate ids,
  -- duplicate item, padded id, missing payload, bad pull args.
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":"x1","collection":"evil","item_id":"a",
    "payload":{}}]}'::jsonb);
  if (r ->> 'ok')::boolean then
    raise exception 'unknown collection accepted';
  end if;
  r := public.sync_push(jsonb_build_object('mutations',
    (select jsonb_agg(jsonb_build_object(
       'client_mutation_id', 'bulk' || g, 'collection', 'mylist',
       'item_id', 'i' || g, 'payload', '{}'::jsonb))
     from generate_series(1, 51) g)));
  if (r ->> 'ok')::boolean then
    raise exception '51-mutation batch accepted';
  end if;
  r := public.sync_push('{"mutations":[
    {"client_mutation_id":"d1","collection":"mylist","item_id":"p",
     "payload":{}},
    {"client_mutation_id":"d1","collection":"mylist","item_id":"q",
     "payload":{}}]}'::jsonb);
  if (r ->> 'ok')::boolean then
    raise exception 'duplicate mutation id accepted';
  end if;
  r := public.sync_push('{"mutations":[
    {"client_mutation_id":"d2","collection":"mylist","item_id":"p",
     "payload":{}},
    {"client_mutation_id":"d3","collection":"mylist","item_id":"p",
     "payload":{}}]}'::jsonb);
  if (r ->> 'ok')::boolean then
    raise exception 'duplicate item in batch accepted';
  end if;
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":" d4","collection":"mylist","item_id":"p",
    "payload":{}}]}'::jsonb);
  if (r ->> 'ok')::boolean then
    raise exception 'padded mutation id accepted';
  end if;
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":"d5","collection":"mylist","item_id":"p"}]}'::jsonb);
  if (r ->> 'ok')::boolean then
    raise exception 'missing payload accepted';
  end if;
  r := public.sync_pull(-1, 50, null);
  if (r ->> 'ok')::boolean then raise exception 'negative cursor accepted'; end if;
  r := public.sync_pull(0, 101, null);
  if (r ->> 'ok')::boolean then raise exception 'limit 101 accepted'; end if;
  r := public.sync_pull(0, 50, 'evil');
  if (r ->> 'ok')::boolean then raise exception 'evil pull collection accepted'; end if;
end $$;

-- Cross-user: second user sees nothing and cannot touch user 1 rows.
select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000000c6","role":"authenticated"}',
  true);
do $$
declare r jsonb;
begin
  r := public.sync_pull(0, 50, null);
  if jsonb_array_length(r -> 'items') <> 0 then
    raise exception 'cross-user pull leaked: %', r;
  end if;
  -- Same collection/item/mutation id is a different user's own row.
  r := public.sync_push('{"mutations":[{
    "client_mutation_id":"m1","collection":"mylist","item_id":"a",
    "base_version":0,"payload":{"title":"other"}}]}'::jsonb);
  if r -> 'results' -> 0 ->> 'status' <> 'applied'
     or (r -> 'results' -> 0 ->> 'server_seq')::bigint <> 1 then
    raise exception 'cross-user independent push failed: %', r;
  end if;
end $$;

-- Anon: execute denied on both RPCs.
reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$
begin
  begin
    perform public.sync_pull(0, 50, null);
    raise exception 'anon could execute sync_pull';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.sync_push('{"mutations":[]}'::jsonb);
    raise exception 'anon could execute sync_push';
  exception when insufficient_privilege then null;
  end;
end $$;

rollback;

-- Residue check (outside the rolled-back transaction).
select
  (select count(*) from public.sync_items
    where user_id in ('00000000-0000-4000-8000-0000000000c3',
                      '00000000-0000-4000-8000-0000000000c6')) as items_left,
  (select count(*) from auth.users
    where id in ('00000000-0000-4000-8000-0000000000c3',
                 '00000000-0000-4000-8000-0000000000c6')) as users_left;
