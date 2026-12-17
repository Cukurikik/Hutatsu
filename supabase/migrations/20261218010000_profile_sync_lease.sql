-- Cloudflare C4: profile sync lease with fencing token.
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
begin
  if v_user_id is null then
    return jsonb_build_object('ok', false, 'error', 'sign_in_required');
  end if;
  if p_profile_id is null or length(p_profile_id) not between 1 and 128
     or length(btrim(p_profile_id)) = 0
     or p_device_id is null or length(p_device_id) not between 1 and 128
     or length(btrim(p_device_id)) = 0
     or v_ttl not between 15 and 300 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  insert into public.profile_sync_leases as lease (
    user_id, profile_id, owner_device, fencing_token,
    expires_at, acquired_at, updated_at
  ) values (
    v_user_id, p_profile_id, p_device_id, 1,
    now() + make_interval(secs => v_ttl), now(), now()
  )
  on conflict (user_id, profile_id) do update
    set owner_device = excluded.owner_device,
        fencing_token = lease.fencing_token + 1,
        expires_at = excluded.expires_at,
        acquired_at = now(),
        updated_at = now()
    where lease.expires_at <= now()
       or lease.owner_device = excluded.owner_device
  returning lease.fencing_token, lease.expires_at
    into v_token, v_expires;

  if v_token is not null then
    return jsonb_build_object(
      'ok', true, 'fencing_token', v_token, 'expires_at', v_expires);
  end if;

  -- Held by another device. Report only when to retry, never who holds it.
  select lease.expires_at into v_expires
    from public.profile_sync_leases as lease
   where lease.user_id = v_user_id
     and lease.profile_id = p_profile_id;
  return jsonb_build_object(
    'ok', false,
    'error', 'lease_held',
    'retry_after', greatest(
      1, ceil(extract(epoch from (v_expires - now())))::integer),
    'expires_at', v_expires);
end;
$$;

-- Extend a live lease. A heartbeat after expiry must fail with
-- lease_lost: the holder has to acquire again so the fencing token
-- rises and any takeover in between stays authoritative.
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
     or p_device_id is null or length(p_device_id) not between 1 and 128
     or length(btrim(p_device_id)) = 0
     or p_fencing_token is null or p_fencing_token <= 0
     or v_ttl not between 15 and 300 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  update public.profile_sync_leases as lease
     set expires_at = now() + make_interval(secs => v_ttl),
         updated_at = now()
   where lease.user_id = v_user_id
     and lease.profile_id = p_profile_id
     and lease.owner_device = p_device_id
     and lease.fencing_token = p_fencing_token
     and lease.expires_at > now()
  returning lease.expires_at into v_expires;

  if v_expires is null then
    return jsonb_build_object('ok', false, 'error', 'lease_lost');
  end if;
  return jsonb_build_object(
    'ok', true, 'fencing_token', p_fencing_token, 'expires_at', v_expires);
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
     or p_device_id is null or length(p_device_id) not between 1 and 128
     or length(btrim(p_device_id)) = 0
     or p_fencing_token is null or p_fencing_token <= 0 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  update public.profile_sync_leases as lease
     set expires_at = least(lease.expires_at, now()),
         updated_at = now()
   where lease.user_id = v_user_id
     and lease.profile_id = p_profile_id
     and lease.owner_device = p_device_id
     and lease.fencing_token = p_fencing_token
  returning lease.expires_at into v_expires;

  if v_expires is null then
    return jsonb_build_object('ok', false, 'error', 'lease_lost');
  end if;
  return jsonb_build_object(
    'ok', true, 'fencing_token', p_fencing_token, 'expires_at', v_expires);
end;
$$;

-- Check that a lease is still the current, unexpired one.
-- IMPORTANT: this assert is only meaningful inside the SAME database
-- transaction as the protected write (C3/C5 server-side RPCs). A
-- standalone assert call proves nothing about the moment a later,
-- separate write lands: the lease can expire or be taken over in
-- between. Client-side assert is an advisory pre-check only.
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
     or p_device_id is null or length(p_device_id) not between 1 and 128
     or length(btrim(p_device_id)) = 0
     or p_fencing_token is null or p_fencing_token <= 0 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  select lease.expires_at into v_expires
    from public.profile_sync_leases as lease
   where lease.user_id = v_user_id
     and lease.profile_id = p_profile_id
     and lease.owner_device = p_device_id
     and lease.fencing_token = p_fencing_token
     and lease.expires_at > now();

  if v_expires is null then
    return jsonb_build_object('ok', false, 'error', 'lease_lost');
  end if;
  return jsonb_build_object(
    'ok', true, 'fencing_token', p_fencing_token, 'expires_at', v_expires);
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
