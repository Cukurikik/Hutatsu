-- Cloudflare C4: profile sync lease with fencing token.
--
-- Endpoint decision (explicit): these RPCs live on the owner's own
-- Supabase project and are called directly against that project,
-- where auth.uid() is the signed-in user. They are NOT served by the
-- VPS sync endpoint, which does not host them and does not trust this
-- project's tokens. Client wiring (C5) must therefore use a client
-- for the owner's Supabase project, the same project that issued the
-- access token.
--
-- A short-lived lease per (user, profile) for operations that are
-- genuinely exclusive. This is NOT a global sync mutex: ordinary push
-- sync (C3) runs without any lock, and only an exclusive operation
-- takes a lease. No sync client uses this yet; wiring is C5.
--
-- This is also NOT the profile PIN lock: the existing profile_lock RPC
-- (PIN set/unlock) keeps its semantics untouched. Lease RPCs use the
-- new profile_lease_* names.
--
-- Safety shape mirrors keepalive_ping: RLS on, no policies, no direct
-- grants, so anon/authenticated cannot read or write the table
-- directly. The only doors are the security-definer functions below,
-- each scoped to auth.uid() and granted to authenticated only.
--
-- Fencing: fencing_token rises on every acquisition and the lease row
-- is never deleted (release only expires it), so the token is
-- monotonic for the life of the profile. A protected write must carry
-- the current token; a previous holder that wakes up late with a
-- stale token is rejected instead of overwriting the new holder.
--
-- Per-device serialization: re-acquiring from the same device also
-- raises the fencing token, which invalidates every other in-flight
-- operation from that same device. Callers must serialize lease
-- operations per (profile, device); two concurrent operations from
-- one device are not independent holders.
--
-- Clock: expiry is judged with clock_timestamp() (the real time when
-- the row is examined, including after waiting for a row lock), never
-- the transaction-start now(). Every success and lease_held answer
-- carries server_now next to expires_at so the client can compute the
-- remaining lifetime as expires_at - server_now and anchor it to its
-- own clock; a skewed client clock must not extend or kill a lease.
--
-- Locking: profile_lease_assert takes SELECT ... FOR SHARE, so while
-- a protected-write transaction holds the assert, a competing
-- acquire/heartbeat/release waits for that transaction to finish
-- (lock_timeout 2s, then a lease_held jsonb answer with retry_after
-- 2 instead of a raw lock error). The share lock only lasts until
-- the asserting transaction ends, which is exactly why the assert
-- protects only a write in the SAME transaction (see below).

create table if not exists public.profile_sync_leases (
  user_id uuid not null references auth.users(id) on delete cascade,
  profile_id text not null check (length(profile_id) between 1 and 128),
  owner_device text not null check (length(owner_device) between 1 and 128),
  fencing_token bigint not null default 0 check (fencing_token >= 0),
  expires_at timestamptz not null,
  acquired_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, profile_id)
);

alter table public.profile_sync_leases enable row level security;
-- Deliberately no policies: direct table access is denied for every
-- API role; only the security-definer RPCs below may touch the rows.
revoke all on public.profile_sync_leases from public, anon, authenticated;

-- Acquire (or re-acquire from the same device, or take over an
-- expired lease) atomically. A lease held by another device answers
-- lease_held with retry_after seconds and never reveals owner_device.
-- If a protected-write transaction currently holds the assert share
-- lock, this waits up to lock_timeout and then answers lease_held
-- with retry_after 2 rather than raising lock_not_available.
create or replace function public.profile_lease_acquire(
  p_profile_id text,
  p_device_id text,
  p_ttl_seconds integer default 90
)
returns jsonb
language plpgsql
security definer
set search_path = ''
set lock_timeout = '2s'
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_ttl integer := coalesce(p_ttl_seconds, 90);
  v_token bigint;
  v_expires timestamptz;
  v_now timestamptz;
begin
  if v_user_id is null then
    return jsonb_build_object('ok', false, 'error', 'sign_in_required');
  end if;
  if p_profile_id is null or length(p_profile_id) not between 1 and 128
     or length(btrim(p_profile_id)) = 0
     or btrim(p_profile_id) <> p_profile_id
     or p_device_id is null or length(p_device_id) not between 1 and 128
     or length(btrim(p_device_id)) = 0
     or btrim(p_device_id) <> p_device_id
     or v_ttl not between 15 and 300 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  begin
    insert into public.profile_sync_leases as lease (
      user_id, profile_id, owner_device, fencing_token,
      expires_at, acquired_at, updated_at
    ) values (
      v_user_id, p_profile_id, p_device_id, 1,
      clock_timestamp() + make_interval(secs => v_ttl),
      clock_timestamp(), clock_timestamp()
    )
    on conflict (user_id, profile_id) do update
      set owner_device = excluded.owner_device,
          fencing_token = lease.fencing_token + 1,
          expires_at = excluded.expires_at,
          acquired_at = clock_timestamp(),
          updated_at = clock_timestamp()
      where lease.expires_at <= clock_timestamp()
         or lease.owner_device = excluded.owner_device
    returning lease.fencing_token, lease.expires_at
      into v_token, v_expires;
  exception when lock_not_available then
    -- A protected write (assert FOR SHARE) or another lease writer is
    -- mid-transaction on this row. That is contention, not loss:
    -- answer lease_held and let the caller retry shortly.
    return jsonb_build_object(
      'ok', false,
      'error', 'lease_held',
      'retry_after', 2,
      'server_now', clock_timestamp());
  end;

  if v_token is not null then
    return jsonb_build_object(
      'ok', true,
      'fencing_token', v_token,
      'expires_at', v_expires,
      'server_now', clock_timestamp());
  end if;

  -- Held by another device. Report only when to retry, never who holds it.
  select lease.expires_at, clock_timestamp() into v_expires, v_now
    from public.profile_sync_leases as lease
   where lease.user_id = v_user_id
     and lease.profile_id = p_profile_id;
  return jsonb_build_object(
    'ok', false,
    'error', 'lease_held',
    'retry_after', least(300, greatest(
      1, ceil(extract(epoch from (v_expires - v_now)))::integer)),
    'expires_at', v_expires,
    'server_now', v_now);
end;
$$;

-- Extend a live lease. A heartbeat after expiry must fail with
-- lease_lost: the holder has to acquire again so the fencing token
-- rises and any takeover in between stays authoritative. A heartbeat
-- never shortens the lease: expires_at only moves forward, so a
-- heartbeat with a smaller TTL than the remaining lifetime keeps the
-- later expiry.
create or replace function public.profile_lease_heartbeat(
  p_profile_id text,
  p_device_id text,
  p_fencing_token bigint,
  p_ttl_seconds integer default 90
)
returns jsonb
language plpgsql
security definer
set search_path = ''
set lock_timeout = '2s'
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_ttl integer := coalesce(p_ttl_seconds, 90);
  v_expires timestamptz;
begin
  if v_user_id is null then
    return jsonb_build_object('ok', false, 'error', 'sign_in_required');
  end if;
  if p_profile_id is null or length(p_profile_id) not between 1 and 128
     or length(btrim(p_profile_id)) = 0
     or btrim(p_profile_id) <> p_profile_id
     or p_device_id is null or length(p_device_id) not between 1 and 128
     or length(btrim(p_device_id)) = 0
     or btrim(p_device_id) <> p_device_id
     or p_fencing_token is null or p_fencing_token <= 0
     or v_ttl not between 15 and 300 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  begin
    update public.profile_sync_leases as lease
       set expires_at = greatest(
             lease.expires_at,
             clock_timestamp() + make_interval(secs => v_ttl)),
           updated_at = clock_timestamp()
     where lease.user_id = v_user_id
       and lease.profile_id = p_profile_id
       and lease.owner_device = p_device_id
       and lease.fencing_token = p_fencing_token
       and lease.expires_at > clock_timestamp()
    returning lease.expires_at into v_expires;
  exception when lock_not_available then
    -- Blocked by an asserting protected-write transaction: the lease
    -- is contended, not proven lost. Retry the heartbeat shortly;
    -- do not re-acquire (that would raise the fencing token and
    -- invalidate the write that is still running).
    return jsonb_build_object(
      'ok', false,
      'error', 'lease_held',
      'retry_after', 2,
      'server_now', clock_timestamp());
  end;

  if v_expires is null then
    return jsonb_build_object('ok', false, 'error', 'lease_lost');
  end if;
  return jsonb_build_object(
    'ok', true,
    'fencing_token', p_fencing_token,
    'expires_at', v_expires,
    'server_now', clock_timestamp());
end;
$$;

-- Release by expiring the row in place. The row and its fencing token
-- stay, so the next acquisition still rises above every past token.
create or replace function public.profile_lease_release(
  p_profile_id text,
  p_device_id text,
  p_fencing_token bigint
)
returns jsonb
language plpgsql
security definer
set search_path = ''
set lock_timeout = '2s'
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_expires timestamptz;
begin
  if v_user_id is null then
    return jsonb_build_object('ok', false, 'error', 'sign_in_required');
  end if;
  if p_profile_id is null or length(p_profile_id) not between 1 and 128
     or length(btrim(p_profile_id)) = 0
     or btrim(p_profile_id) <> p_profile_id
     or p_device_id is null or length(p_device_id) not between 1 and 128
     or length(btrim(p_device_id)) = 0
     or btrim(p_device_id) <> p_device_id
     or p_fencing_token is null or p_fencing_token <= 0 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  begin
    update public.profile_sync_leases as lease
       set expires_at = least(lease.expires_at, clock_timestamp()),
           updated_at = clock_timestamp()
     where lease.user_id = v_user_id
       and lease.profile_id = p_profile_id
       and lease.owner_device = p_device_id
       and lease.fencing_token = p_fencing_token
    returning lease.expires_at into v_expires;
  exception when lock_not_available then
    -- An asserting protected-write transaction still holds the row:
    -- the release did not happen and the lease is not proven lost.
    -- Answer lease_held so the caller retries the release shortly
    -- instead of assuming the profile is free.
    return jsonb_build_object(
      'ok', false,
      'error', 'lease_held',
      'retry_after', 2,
      'server_now', clock_timestamp());
  end;

  if v_expires is null then
    return jsonb_build_object('ok', false, 'error', 'lease_lost');
  end if;
  return jsonb_build_object(
    'ok', true,
    'fencing_token', p_fencing_token,
    'expires_at', v_expires,
    'server_now', clock_timestamp());
end;
$$;

-- Check that a lease is still the current, unexpired one, and lock
-- the lease row FOR SHARE until the calling transaction ends. While
-- that share lock is held, a competing acquire/heartbeat/release
-- waits for the transaction to finish (then answers lease_held with
-- retry_after 2 after lock_timeout), so a takeover cannot interleave
-- with the protected write.
--
-- IMPORTANT: this only protects a write in the SAME database
-- transaction as the assert (the C5 server-side protected-write RPC
-- must call this assert inside its own transaction). Called as a
-- standalone RPC (one PostgREST request = one transaction that ends
-- with the response), the share lock is released immediately and the
-- result is advisory only: it proves nothing about the moment a
-- later, separate write lands, because the lease can expire or be
-- taken over in between.
--
-- Expiry is judged with clock_timestamp() so a transaction that
-- waited for a competing writer re-checks against real time, not its
-- own start time. If a competing writer holds the row past
-- lock_timeout, this raises lock_not_available (55P03) on purpose:
-- inside a protected-write transaction that aborts the write
-- fail-closed instead of letting it proceed unasserted.
create or replace function public.profile_lease_assert(
  p_profile_id text,
  p_device_id text,
  p_fencing_token bigint
)
returns jsonb
language plpgsql
security definer
set search_path = ''
set lock_timeout = '2s'
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_expires timestamptz;
begin
  if v_user_id is null then
    return jsonb_build_object('ok', false, 'error', 'sign_in_required');
  end if;
  if p_profile_id is null or length(p_profile_id) not between 1 and 128
     or length(btrim(p_profile_id)) = 0
     or btrim(p_profile_id) <> p_profile_id
     or p_device_id is null or length(p_device_id) not between 1 and 128
     or length(btrim(p_device_id)) = 0
     or btrim(p_device_id) <> p_device_id
     or p_fencing_token is null or p_fencing_token <= 0 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  select lease.expires_at into v_expires
    from public.profile_sync_leases as lease
   where lease.user_id = v_user_id
     and lease.profile_id = p_profile_id
     and lease.owner_device = p_device_id
     and lease.fencing_token = p_fencing_token
     and lease.expires_at > clock_timestamp()
   for share;

  if v_expires is null then
    return jsonb_build_object('ok', false, 'error', 'lease_lost');
  end if;
  return jsonb_build_object(
    'ok', true,
    'fencing_token', p_fencing_token,
    'expires_at', v_expires,
    'server_now', clock_timestamp());
end;
$$;

revoke all on function public.profile_lease_acquire(text, text, integer)
  from public, anon;
revoke all on function
  public.profile_lease_heartbeat(text, text, bigint, integer)
  from public, anon;
revoke all on function public.profile_lease_release(text, text, bigint)
  from public, anon;
revoke all on function public.profile_lease_assert(text, text, bigint)
  from public, anon;

grant execute on function public.profile_lease_acquire(text, text, integer)
  to authenticated;
grant execute on function
  public.profile_lease_heartbeat(text, text, bigint, integer)
  to authenticated;
grant execute on function public.profile_lease_release(text, text, bigint)
  to authenticated;
grant execute on function public.profile_lease_assert(text, text, bigint)
  to authenticated;
