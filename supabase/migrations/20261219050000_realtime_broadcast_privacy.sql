-- BE11: Realtime Broadcast privacy hardening (delta).
--
-- Apply AFTER 20261219010000_watch_party_privacy.sql (C2), which
-- created watch_room_members, the join/leave RPCs, member-scoped
-- room reads and the first private-channel realtime policies.
-- This delta closes three residual gaps in that migration:
--   1. The realtime policies did not restrict the message
--      extension, so any realtime extension on a party topic was
--      authorized. Now only broadcast + presence.
--   2. The topic check was `like 'party:%'`, accepting arbitrary
--      suffixes. Now the exact 6-char room-code alphabet.
--   3. is_watch_room_member_as(code, user) was executable by any
--      authenticated user for ANY user, letting anyone probe who
--      is in which room. Now it answers only about the caller
--      themself, or to the room host (host transfer check).
-- Client side (watch_broadcast_policy.dart) adds the payload
-- policy: event allowlist, size caps, forbidden keys, strict chat
-- schema, sender stamping, rate limit + dedupe, and a fail-closed
-- Kids/incognito/identity gate re-checked in the service layer.
-- Apply through the BE1 safe production path; this file alone
-- changes nothing in production.

create or replace function public.is_watch_room_member_as(
  p_code text, p_user_key text
) returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.watch_room_members
    where code = p_code and user_key = p_user_key
  ) and (
    p_user_key = (select auth.uid())::text
    or exists (
      select 1 from public.watch_rooms r
      where r.code = p_code
        and r.host_key = (select auth.uid())::text
    )
  );
$$;

drop policy if exists watch_party_realtime_select on realtime.messages;
create policy watch_party_realtime_select on realtime.messages
  for select to authenticated
  using (
    extension in ('broadcast', 'presence')
    and realtime.topic() ~ '^party:[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$'
    and (
      exists (
        select 1 from public.watch_rooms r
        where r.code = substring(realtime.topic() from 7)
          and r.host_key = (select auth.uid())::text
      )
      or public.is_watch_room_member(substring(realtime.topic() from 7))
    )
  );

drop policy if exists watch_party_realtime_insert on realtime.messages;
create policy watch_party_realtime_insert on realtime.messages
  for insert to authenticated
  with check (
    extension in ('broadcast', 'presence')
    and realtime.topic() ~ '^party:[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$'
    and (
      exists (
        select 1 from public.watch_rooms r
        where r.code = substring(realtime.topic() from 7)
          and r.host_key = (select auth.uid())::text
      )
      or public.is_watch_room_member(substring(realtime.topic() from 7))
    )
  );
