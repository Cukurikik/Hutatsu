-- Hutatsu Vercel V5 (C1 read-only) — admin_users + admin_audit_log.
--
-- GERBANG CUTOVER: file ini TIDAK diterapkan otomatis oleh paket.
-- Terapkan manual (Supabase SQL editor / migration) hanya sesudah owner:
--   1. enroll MFA TOTP di akun owner dan membuktikan login aal2,
--   2. mengisi admin_users dengan UUID owner (contoh di bawah),
--   3. memasang SUPABASE_SECRET_KEY hanya di Vercel Production (Secret),
--      TIDAK di Preview,
--   4. verifikasi live: non-admin ditolak + tercatat denied, admin aal1
--      ditolak, cabut baris allowlist langsung berlaku request berikut.
-- Sebelum SQL ini diterapkan panel fail-closed 503 (disengaja).
-- Tidak ada secret di file ini.

-- ── admin_users: allowlist UUID immutable ─────────────────────────────────
-- Bukan email (bisa berubah), bukan user_metadata (bisa diubah user).
-- Pencabutan baris berlaku pada request berikutnya, tanpa menunggu
-- token kedaluwarsa.
create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  note text not null default '',
  created_at timestamptz not null default now()
);
alter table public.admin_users enable row level security;

-- Satu-satunya akses klien: user membaca baris SENDIRI (dipakai server
-- route dengan JWT user sendiri sebelum secret key disentuh).
drop policy if exists admin_users_select_own on public.admin_users;
create policy admin_users_select_own on public.admin_users
  for select to authenticated
  using (user_id = (select auth.uid()));

-- Restrictive: pembacaan itu pun hanya pada sesi MFA aal2.
drop policy if exists admin_users_require_aal2 on public.admin_users;
create policy admin_users_require_aal2 on public.admin_users
  as restrictive
  for select to authenticated
  using ((select auth.jwt()->>'aal') = 'aal2');

revoke all on public.admin_users from anon, authenticated;
grant select on public.admin_users to authenticated;
-- service_role (secret key) hanya membaca untuk statistik agregat;
-- menulis allowlist tetap lewat Dashboard/SQL owner, bukan panel C1.
revoke insert, update, delete, truncate on public.admin_users from service_role;
grant select on public.admin_users to service_role;

-- ── admin_audit_log: insert-only ──────────────────────────────────────────
-- Tanpa token/password/IP mentah (ip_hash = HMAC), tanpa body request,
-- tanpa email target utuh. Mutasi C2 nanti memakai reason wajib;
-- C1 selalu reason null.
create table if not exists public.admin_audit_log (
  id bigint generated always as identity primary key,
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null check (action in (
    'login', 'mfa_verify', 'logout', 'overview_read', 'users_read',
    'pairings_read', 'audit_read', 'denied'
  )),
  target_type text check (target_type is null or target_type in (
    'login', 'mfa', 'allowlist'
  )),
  target_id uuid,
  reason text,
  result text not null check (result in ('ok', 'denied', 'error')),
  ip_hash text check (ip_hash is null or length(ip_hash) = 64),
  user_agent text check (user_agent is null or length(user_agent) <= 160),
  created_at timestamptz not null default now()
);
create index if not exists idx_admin_audit_log_created
  on public.admin_audit_log (created_at desc);
create index if not exists idx_admin_audit_log_actor
  on public.admin_audit_log (actor_user_id, created_at desc);
alter table public.admin_audit_log enable row level security;

-- Nol policy/grant klien: anon/authenticated tidak bisa membaca atau
-- menulis audit lewat Data API sama sekali.
revoke all on public.admin_audit_log from anon, authenticated;
-- Server (secret key/service_role) hanya insert + select untuk tampilan
-- panel. Update/delete/truncate dicabut: insert-only lewat API.
revoke update, delete, truncate on public.admin_audit_log from service_role;
grant insert, select on public.admin_audit_log to service_role;
grant usage, select on sequence public.admin_audit_log_id_seq to service_role;

-- ── Isi allowlist (manual oleh owner, ganti UUID contoh) ──────────────────
-- insert into public.admin_users (user_id, note)
-- values ('00000000-0000-0000-0000-000000000000', 'owner')
-- on conflict (user_id) do nothing;
--
-- Cabut akses (berlaku request berikutnya):
-- delete from public.admin_users where user_id = '<uuid-owner>';
