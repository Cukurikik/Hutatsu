-- Cloudflare C4 profile sync lease: synthetic users only, rolled back.
-- Run against the owner Supabase project (auth.users + auth.uid()).
-- The PIN profile_lock RPC is a different surface and is not touched.
--
-- Honest limit: this script is one session / one transaction (the
-- Management API query endpoint), so it cannot prove the two-session
-- behaviour of profile_lease_assert's SELECT ... FOR SHARE blocking
-- a competing acquire/heartbeat/release until the asserting
-- transaction ends, nor the lock_not_available -> lease_held answer
-- after lock_timeout. That shape is pinned textually by
-- test/core/profiles/profile_sync_lease_migration_test.dart
-- (for share + clock_timestamp() in assert, lock_not_available
-- handling in every writer); proving it live needs two concurrent
-- database sessions, which the Management API does not offer.
begin;

insert into auth.users (id)
values ('00000000-0000-4000-8000-0000000000c4'),
       ('00000000-0000-4000-8000-0000000000c5');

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
  token_long bigint;
  expires_before timestamptz;
  expires_after timestamptz;
begin
  -- Direct table access is denied; only the RPCs may touch leases.
  begin
    perform 1 from public.profile_sync_leases;
    raise exception 'authenticated could read leases directly';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.profile_sync_leases (
      user_id, profile_id, owner_device, fencing_token, expires_at)
    values (
      '00000000-0000-4000-8000-0000000000c4', 'direct', 'device-a', 1,
      clock_timestamp() + interval '90 seconds');
    raise exception 'authenticated could insert leases directly';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.profile_sync_leases
       set expires_at = clock_timestamp() + interval '90 seconds';
    raise exception 'authenticated could update leases directly';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.profile_sync_leases;
    raise exception 'authenticated could delete leases directly';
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
  -- Whitespace-padded ids are rejected, never trimmed silently.
  result := public.profile_lease_acquire(' private', 'device-a', 90);
  if result->>'error' <> 'invalid_request' then
    raise exception 'padded profile accepted: %', result;
  end if;
  result := public.profile_lease_acquire('private', 'device-a ', 90);
  if result->>'error' <> 'invalid_request' then
    raise exception 'padded device accepted: %', result;
  end if;
  result := public.profile_lease_heartbeat(' private', 'device-a', 1, 90);
  if result->>'error' <> 'invalid_request' then
    raise exception 'padded heartbeat profile accepted: %', result;
  end if;
  result := public.profile_lease_release('private', ' device-a', 1);
  if result->>'error' <> 'invalid_request' then
    raise exception 'padded release device accepted: %', result;
  end if;
  result := public.profile_lease_assert('private ', 'device-a', 1);
  if result->>'error' <> 'invalid_request' then
    raise exception 'padded assert profile accepted: %', result;
  end if;

  result := public.profile_lease_acquire('private', 'device-a', 90);
  if not (result->>'ok')::boolean then
    raise exception 'first acquire failed: %', result;
  end if;
  token_a := (result->>'fencing_token')::bigint;
  if token_a <> 1 then
    raise exception 'first fencing token not 1: %', token_a;
  end if;
  -- Success answers carry server_now; remaining lifetime on the
  -- server clock is in (0, 300] so a skewed client clock is moot.
  if not (result ? 'server_now')
     or extract(epoch from (
          (result->>'expires_at')::timestamptz
          - (result->>'server_now')::timestamptz)) <= 0
     or extract(epoch from (
          (result->>'expires_at')::timestamptz
          - (result->>'server_now')::timestamptz)) > 300 then
    raise exception 'acquire server_now/remaining wrong: %', result;
  end if;

  -- Another device is told to retry, never who holds the lease.
  result := public.profile_lease_acquire('private', 'device-b', 90);
  if result->>'error' <> 'lease_held'
     or (result->>'retry_after')::integer < 1
     or (result->>'retry_after')::integer > 300
     or not (result ? 'server_now')
     or result ? 'owner_device' then
    raise exception 'held lease leaked or misreported: %', result;
  end if;

  result := public.profile_lease_heartbeat('private', 'device-a', token_a, 90);
  if not (result->>'ok')::boolean or not (result ? 'server_now') then
    raise exception 'heartbeat failed: %', result;
  end if;
  result := public.profile_lease_heartbeat('private', 'device-a', token_a + 9, 90);
  if result->>'error' <> 'lease_lost' then
    raise exception 'heartbeat with stale token accepted: %', result;
  end if;
  result := public.profile_lease_assert('private', 'device-a', token_a);
  if not (result->>'ok')::boolean or not (result ? 'server_now') then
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
  if not (result->>'ok')::boolean
     or not (result ? 'server_now')
     or (result->>'expires_at')::timestamptz
        > (result->>'server_now')::timestamptz then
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

  -- Heartbeat never shortens: acquire with TTL 300, heartbeat with
  -- TTL 90, expiry must not move backwards.
  result := public.profile_lease_acquire('long', 'device-a', 300);
  if not (result->>'ok')::boolean then
    raise exception 'long acquire failed: %', result;
  end if;
  token_long := (result->>'fencing_token')::bigint;
  expires_before := (result->>'expires_at')::timestamptz;
  result := public.profile_lease_heartbeat('long', 'device-a', token_long, 90);
  if not (result->>'ok')::boolean then
    raise exception 'long heartbeat failed: %', result;
  end if;
  expires_after := (result->>'expires_at')::timestamptz;
  if expires_after < expires_before then
    raise exception 'heartbeat shortened lease: % -> %',
      expires_before, expires_after;
  end if;

  -- Same-device re-acquire raises the fencing token and invalidates
  -- the previous token from that same device (serialize per device).
  result := public.profile_lease_acquire('long', 'device-a', 90);
  if not (result->>'ok')::boolean
     or (result->>'fencing_token')::bigint <> token_long + 1 then
    raise exception 'same-device re-acquire did not raise fencing: %', result;
  end if;
  result := public.profile_lease_assert('long', 'device-a', token_long);
  if result->>'error' <> 'lease_lost' then
    raise exception 'pre-re-acquire token still asserts: %', result;
  end if;
  result := public.profile_lease_assert('long', 'device-a', token_long + 1);
  if not (result->>'ok')::boolean then
    raise exception 're-acquired token does not assert: %', result;
  end if;
  result := public.profile_lease_release('long', 'device-a', token_long + 1);
  if not (result->>'ok')::boolean then
    raise exception 'long release failed: %', result;
  end if;
end;
$$;

-- Expire device-b's lease out of band (test owner only).
reset role;
update public.profile_sync_leases
   set expires_at = clock_timestamp() - interval '1 second'
 where profile_id = 'private'
   and user_id = '00000000-0000-4000-8000-0000000000c4';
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

  -- Cross-user isolation: the same profile_id under another user is
  -- a different lease row; acquiring it neither blocks on nor
  -- disturbs the first user's lease.
  perform set_config(
    'request.jwt.claims',
    '{"sub":"00000000-0000-4000-8000-0000000000c5","role":"authenticated"}',
    true);
  result := public.profile_lease_acquire('private', 'device-a', 90);
  if not (result->>'ok')::boolean
     or (result->>'fencing_token')::bigint <> 1 then
    raise exception 'cross-user same profile not isolated: %', result;
  end if;
  result := public.profile_lease_assert('private', 'device-a', 1);
  if not (result->>'ok')::boolean then
    raise exception 'cross-user assert failed: %', result;
  end if;
  result := public.profile_lease_heartbeat('private', 'device-a', 1, 90);
  if not (result->>'ok')::boolean then
    raise exception 'cross-user heartbeat failed: %', result;
  end if;
  perform set_config(
    'request.jwt.claims',
    '{"sub":"00000000-0000-4000-8000-0000000000c4","role":"authenticated"}',
    true);
  result := public.profile_lease_assert('private', 'device-a', 3);
  if not (result->>'ok')::boolean then
    raise exception 'first user lease disturbed by second user: %', result;
  end if;

  -- Signed-out claims are refused.
  perform set_config('request.jwt.claims', '{}', true);
  result := public.profile_lease_acquire('private', 'device-a', 90);
  if result->>'error' <> 'sign_in_required' then
    raise exception 'signed-out acquire not refused: %', result;
  end if;
end;
$$;

-- Anon cannot execute any of the four RPCs at all.
set local role anon;
do $$
begin
  begin
    perform public.profile_lease_acquire('private', 'device-a', 90);
    raise exception 'anon could execute profile_lease_acquire';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.profile_lease_heartbeat('private', 'device-a', 1, 90);
    raise exception 'anon could execute profile_lease_heartbeat';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.profile_lease_release('private', 'device-a', 1);
    raise exception 'anon could execute profile_lease_release';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.profile_lease_assert('private', 'device-a', 1);
    raise exception 'anon could execute profile_lease_assert';
  exception when insufficient_privilege then null;
  end;
end;
$$;

rollback;
