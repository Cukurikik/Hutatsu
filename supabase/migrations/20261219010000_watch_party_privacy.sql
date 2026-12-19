-- Watch Party privacy (Audit Skills C2): member-scoped rooms.
--
-- Before this migration, `rooms_select_authenticated using (true)`
-- let ANY signed-in user enumerate every watch_rooms row: show
-- title, episode, host position, and the room code itself. The
-- broadcast/presence channel was public, so anyone holding a code
-- could listen to chat/positions or spoof host_state.
--
-- After: a room row is readable only by its host and by members who
-- joined through join_watch_room (exact code required; membership
-- recorded server-side). The realtime channel is private and its
-- authorization policies apply the same host-or-member rule.
-- Presence payloads carry identity + generic state only (client).
--
-- Apply BEFORE enabling WatchTogetherController.isEnabled.

create table if not exists public.watch_room_members (
  code text not null references public.watch_rooms(code) on delete cascade,
  user_key text not null,
  joined_at timestamptz not null default now(),
  primary key (code, user_key)
);
alter table public.watch_room_members enable row level security;
-- No direct client policies: membership is written only by the
-- security-definer RPCs below and read only through the helper.
revoke all on public.watch_room_members from anon, authenticated;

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
  );
$$;

create or replace function public.is_watch_room_member(p_code text)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select public.is_watch_room_member_as(p_code, (select auth.uid())::text);
$$;

-- Join by exact code. Returns the room row, or no row when the code
-- is malformed, unknown, or the room has ended. Knowing the code is
-- the invitation; there is no listing path for non-members.
create or replace function public.join_watch_room(p_code text)
returns setof public.watch_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid text := (select auth.uid())::text;
  v_room public.watch_rooms%rowtype;
begin
  if v_uid is null or p_code is null
     or p_code !~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$' then
    return;
  end if;
  select * into v_room from public.watch_rooms where code = p_code;
  if not found or v_room.status = 'ended' then
    return;
  end if;
  insert into public.watch_room_members (code, user_key)
  values (p_code, v_uid)
  on conflict (code, user_key) do nothing;
  return next v_room;
end;
$$;

create or replace function public.leave_watch_room(p_code text)
returns void
language sql
security definer
set search_path = public
as $$
  delete from public.watch_room_members
  where code = p_code and user_key = (select auth.uid())::text;
$$;

revoke all on function public.is_watch_room_member_as(text, text)
  from public, anon;
revoke all on function public.is_watch_room_member(text) from public, anon;
grant execute on function public.is_watch_room_member_as(text, text)
  to authenticated;
grant execute on function public.is_watch_room_member(text) to authenticated;
revoke all on function public.join_watch_room(text) from public, anon;
revoke all on function public.leave_watch_room(text) from public, anon;
grant execute on function public.join_watch_room(text) to authenticated;
grant execute on function public.leave_watch_room(text) to authenticated;

-- Room rows: host or member only (was: any authenticated user).
drop policy if exists rooms_select_authenticated on public.watch_rooms;
drop policy if exists rooms_read on public.watch_rooms;
drop policy if exists rooms_select_member on public.watch_rooms;
create policy rooms_select_member on public.watch_rooms
  for select to authenticated
  using (
    host_key = (select auth.uid())::text
    or public.is_watch_room_member(code)
  );

-- Host updates: current host only, and host transfer may only hand
-- the room to an existing member (was: with check (true)).
drop policy if exists rooms_update_host on public.watch_rooms;
create policy rooms_update_host on public.watch_rooms
  for update to authenticated
  using (host_key = (select auth.uid())::text)
  with check (
    host_key = (select auth.uid())::text
    or public.is_watch_room_member_as(code, host_key)
  );

-- Private realtime channel party:<code>: broadcast + presence are
-- readable/writable only by the host and joined members.
drop policy if exists watch_party_realtime_select on realtime.messages;
create policy watch_party_realtime_select on realtime.messages
  for select to authenticated
  using (
    realtime.topic() like 'party:%'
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
    realtime.topic() like 'party:%'
    and (
      exists (
        select 1 from public.watch_rooms r
        where r.code = substring(realtime.topic() from 7)
          and r.host_key = (select auth.uid())::text
      )
      or public.is_watch_room_member(substring(realtime.topic() from 7))
    )
  );
