-- Cloudflare C4 profile sync lease: synthetic user only, rolled back.
-- Run against the owner Supabase project (auth.users + auth.uid()).
-- The PIN profile_lock RPC is a different surface and is not touched.
begin;

insert into auth.users (id)
values ('00000000-0000-4000-8000-0000000000c4');

set local role authenticated;
select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000000c4","role":"authenticated"}',
  true);

do $$
declare
  result jsonb;
  token_a bigint;
  token_b bigint;
begin
  -- Direct table access is denied; only the RPCs may touch leases.
  begin
    perform 1 from public.profile_sync_leases;
    raise exception 'authenticated could read leases directly';
  exception when insufficient_privilege then null;
  end;

  result := public.profile_lease_acquire('private', 'device-a', 10);
  if result->>'error' <> 'invalid_request' then
    raise exception 'ttl below 15 accepted: %', result;
  end if;
  result := public.profile_lease_acquire('private', 'device-a', 301);
  if result->>'error' <> 'invalid_request' then
    raise exception 'ttl above 300 accepted: %', result;
  end if;
  result := public.profile_lease_acquire('', 'device-a', 90);
  if result->>'error' <> 'invalid_request' then
    raise exception 'empty profile accepted: %', result;
  end if;

  result := public.profile_lease_acquire('private', 'device-a', 90);
  if not (result->>'ok')::boolean then
    raise exception 'first acquire failed: %', result;
  end if;
  token_a := (result->>'fencing_token')::bigint;
  if token_a <> 1 then
    raise exception 'first fencing token not 1: %', token_a;
  end if;

  -- Another device is told to retry, never who holds the lease.
  result := public.profile_lease_acquire('private', 'device-b', 90);
  if result->>'error' <> 'lease_held'
     or (result->>'retry_after')::integer < 1
     or result ? 'owner_device' then
    raise exception 'held lease leaked or misreported: %', result;
  end if;

  result := public.profile_lease_heartbeat('private', 'device-a', token_a, 90);
  if not (result->>'ok')::boolean then
    raise exception 'heartbeat failed: %', result;
  end if;
  result := public.profile_lease_heartbeat('private', 'device-a', token_a + 9, 90);
  if result->>'error' <> 'lease_lost' then
    raise exception 'heartbeat with stale token accepted: %', result;
  end if;
  result := public.profile_lease_assert('private', 'device-a', token_a);
  if not (result->>'ok')::boolean then
    raise exception 'assert failed for holder: %', result;
  end if;
  result := public.profile_lease_assert('private', 'device-b', token_a);
  if result->>'error' <> 'lease_lost' then
    raise exception 'assert passed for non-holder: %', result;
  end if;

  result := public.profile_lease_release('private', 'device-b', token_a);
  if result->>'error' <> 'lease_lost' then
    raise exception 'non-holder released the lease: %', result;
  end if;
  result := public.profile_lease_release('private', 'device-a', token_a);
  if not (result->>'ok')::boolean then
    raise exception 'release failed: %', result;
  end if;

  -- Takeover after release: same row, fencing token rises.
  result := public.profile_lease_acquire('private', 'device-b', 90);
  if not (result->>'ok')::boolean then
    raise exception 'acquire after release failed: %', result;
  end if;
  token_b := (result->>'fencing_token')::bigint;
  if token_b <> token_a + 1 then
    raise exception 'fencing token did not rise: % -> %', token_a, token_b;
  end if;
  result := public.profile_lease_assert('private', 'device-a', token_a);
  if result->>'error' <> 'lease_lost' then
    raise exception 'stale holder still asserts: %', result;
  end if;
end;
$$;

-- Expire device-b's lease out of band (test owner only).
reset role;
update public.profile_sync_leases
   set expires_at = now() - interval '1 second'
 where profile_id = 'private';
set local role authenticated;
select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000000c4","role":"authenticated"}',
  true);

do $$
declare
  result jsonb;
begin
  -- Heartbeat must not resurrect an expired lease.
  result := public.profile_lease_heartbeat('private', 'device-b', 2, 90);
  if result->>'error' <> 'lease_lost' then
    raise exception 'expired lease resurrected by heartbeat: %', result;
  end if;
  -- Expired lease may be taken over, fencing rises again.
  result := public.profile_lease_acquire('private', 'device-a', 90);
  if not (result->>'ok')::boolean
     or (result->>'fencing_token')::bigint <> 3 then
    raise exception 'takeover after expiry failed: %', result;
  end if;
  -- Signed-out claims are refused.
  perform set_config('request.jwt.claims', '{}', true);
  result := public.profile_lease_acquire('private', 'device-a', 90);
  if result->>'error' <> 'sign_in_required' then
    raise exception 'signed-out acquire not refused: %', result;
  end if;
end;
$$;

-- Anon cannot execute the RPCs at all.
set local role anon;
do $$
begin
  begin
    perform public.profile_lease_acquire('private', 'device-a', 90);
    raise exception 'anon could execute profile_lease_acquire';
  exception when insufficient_privilege then null;
  end;
end;
$$;

rollback;
