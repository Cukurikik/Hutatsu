-- Hutatsu owner Supabase project (R61): bidang A surface only.
-- Auth + profiles + avatars bucket + tv_pairings (+ pair-tv function) +
-- watch_rooms/Realtime. Cloud-data sync tables stay on the VPS (bidang B)
-- and are deliberately NOT created here. No secrets in this file.
-- RLS on every exposed table, explicit Data API grants, TO-clause policies
-- (auth.role() is deprecated), UPDATE policies carry USING + WITH CHECK
-- except watch_rooms host transfer (see note there).

-- ── profiles ────────────────────────────────────────────────────────────────
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  avatar_path text,
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;

drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own on public.profiles
  for select to authenticated
  using (id = (select auth.uid()));
drop policy if exists profiles_insert_own on public.profiles;
create policy profiles_insert_own on public.profiles
  for insert to authenticated
  with check (id = (select auth.uid()));
drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));
drop policy if exists profiles_delete_own on public.profiles;
create policy profiles_delete_own on public.profiles
  for delete to authenticated
  using (id = (select auth.uid()));

revoke all on public.profiles from anon;
grant select, insert, update, delete on public.profiles to authenticated;

-- Public name+avatar view (repo migration had it; client does not use it).
-- security_invoker so the profiles RLS above still applies per caller.
create or replace view public.public_profiles
  with (security_invoker = true) as
  select id, display_name, avatar_path from public.profiles;
revoke all on public.public_profiles from anon;
grant select on public.public_profiles to authenticated;

-- ── tv_pairings ─────────────────────────────────────────────────────────────
-- TV (signed out) inserts ONE pending row; every read/update goes through
-- the pair-tv Edge Function with the service role. No client select/update/
-- delete policy exists, so app_secret/tracker_blob are never client-readable.
create table if not exists public.tv_pairings (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  tv_secret text not null,
  status text not null default 'pending',
  device_name text not null default '',
  app_user_id text,
  app_secret text,
  tracker_blob text,
  expires_at bigint not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_tv_pairings_code on public.tv_pairings(code);
alter table public.tv_pairings enable row level security;

drop policy if exists pairings_insert_pending on public.tv_pairings;
create policy pairings_insert_pending on public.tv_pairings
  for insert to anon, authenticated
  with check (
    status = 'pending'
    and app_user_id is null
    and app_secret is null
    and tracker_blob is null
    and length(code) = 8
    and length(tv_secret) >= 16
    and length(device_name) <= 128
    -- Client TTL is 5 minutes; allow generous TV clock skew, but no
    -- far-future rows that would squat a code indefinitely.
    and expires_at > (extract(epoch from now()) * 1000)::bigint - 3600000
    and expires_at < (extract(epoch from now()) * 1000)::bigint + 3600000
  );

revoke all on public.tv_pairings from anon, authenticated;
grant insert on public.tv_pairings to anon, authenticated;

-- ── watch_rooms (Watch Together) ────────────────────────────────────────────
create table if not exists public.watch_rooms (
  code text primary key,
  host_key text not null,
  status text not null default 'live',
  content jsonb,
  host_pos_ms bigint not null default 0,
  host_rate double precision not null default 1.0,
  host_playing boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.watch_rooms enable row level security;

-- Joining is by room code, so any signed-in user may read a room row.
drop policy if exists rooms_select_authenticated on public.watch_rooms;
create policy rooms_select_authenticated on public.watch_rooms
  for select to authenticated
  using (true);
drop policy if exists rooms_insert_host on public.watch_rooms;
create policy rooms_insert_host on public.watch_rooms
  for insert to authenticated
  with check (host_key = (select auth.uid())::text);
-- Only the current host may update. WITH CHECK is intentionally open:
-- host transfer writes host_key = the NEW host, which a
-- host_key = auth.uid() check would reject. The USING clause still limits
-- updates to rows the caller currently hosts.
drop policy if exists rooms_update_host on public.watch_rooms;
create policy rooms_update_host on public.watch_rooms
  for update to authenticated
  using (host_key = (select auth.uid())::text)
  with check (true);
-- No delete policy/grant: the client never deletes rooms.

revoke all on public.watch_rooms from anon;
grant select, insert, update on public.watch_rooms to authenticated;

-- Realtime postgres_changes binding requires the table in the publication;
-- replica identity full so filtered UPDATE events carry the complete row.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'watch_rooms'
  ) then
    alter publication supabase_realtime add table public.watch_rooms;
  end if;
end $$;
alter table public.watch_rooms replica identity full;

-- ── avatars bucket ──────────────────────────────────────────────────────────
-- Public-read bucket: the client renders avatars via getPublicUrl (no auth
-- header). Writes are confined to the caller's own <uid>/ folder.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars', 'avatars', true, 5242880,
  array['image/jpeg', 'image/png', 'image/webp', 'image/gif']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists avatars_select_own on storage.objects;
create policy avatars_select_own on storage.objects
  for select to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
drop policy if exists avatars_insert_own on storage.objects;
create policy avatars_insert_own on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
drop policy if exists avatars_update_own on storage.objects;
create policy avatars_update_own on storage.objects
  for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
drop policy if exists avatars_delete_own on storage.objects;
create policy avatars_delete_own on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- Supabase default privileges hand authenticated full table rights on create;
-- trim back to exactly what the policies above intend.
revoke truncate, references, trigger, maintain on public.profiles from authenticated;
revoke insert, update, delete, truncate, references, trigger, maintain
  on public.public_profiles from authenticated;
revoke delete, truncate, references, trigger, maintain
  on public.watch_rooms from authenticated;
revoke truncate, references, trigger, maintain
  on public.tv_pairings from anon, authenticated;
