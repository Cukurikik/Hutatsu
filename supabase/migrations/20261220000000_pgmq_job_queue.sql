-- BE14 pgmq antrean job Postgres — SIAP APPLY, BELUM DI-APPLY.
-- GERBANG BE1: jangan apply ke produksi sebelum jalur aman BE1
-- (persetujuan owner terikat sidik jari + backup segar terverifikasi
-- drill + dry-run sama) dan perintah owner eksplisit. File ini hanya
-- disiapkan + diuji kontraknya dari test Dart; ronde BE14 tidak
-- menyentuh database produksi mana pun.
--
-- Desain: queue pgmq per jenis job tertutup (samakan dengan
-- PgmqJobKind di lib/core/job_queue/pgmq_job_policy.dart) + queue
-- dead-letter `<queue>_dlq`. Klien (anon/authenticated) NOL akses:
-- semua wrapper security definer, search_path terpaku, execute hanya
-- service_role (worker server-side). Dedupe idempotensi 24 jam di
-- tabel ledger privat tanpa policy klien. Tanpa Google, tanpa gate
-- umur, tanpa secret di file ini.

create extension if not exists pgmq;

-- Queue utama + dead-letter, idempoten lewat pgmq.meta.
do $$
declare
  q text;
begin
  foreach q in array array[
    'hutatsu_account_cleanup',
    'hutatsu_backup_snapshot',
    'hutatsu_catalog_index',
    'hutatsu_push_fanout',
    'hutatsu_extension_index'
  ] loop
    if not exists (select 1 from pgmq.meta where queue_name = q) then
      perform pgmq.create(q);
    end if;
    if not exists (select 1 from pgmq.meta where queue_name = q || '_dlq') then
      perform pgmq.create(q || '_dlq');
    end if;
  end loop;
end $$;

-- Ledger dedupe: satu kunci idempotensi per queue dalam jendela 24 jam.
create table if not exists public.hutatsu_job_dedupe (
  queue_name text not null,
  idempotency_key text not null
    check (idempotency_key ~ '^[A-Za-z0-9_-]{16,128}$'),
  enqueued_at timestamptz not null default now(),
  primary key (queue_name, idempotency_key)
);
alter table public.hutatsu_job_dedupe enable row level security;
-- Sengaja nol policy: hanya service_role (bypass RLS) yang menyentuh.
revoke all on public.hutatsu_job_dedupe from anon, authenticated;

-- Enqueue: dedupe dulu; dobel dalam 24 jam mengembalikan null (suppress),
-- bukan error, agar produsen aman mengulang.
create or replace function public.hutatsu_job_enqueue(
  p_queue text,
  p_idempotency_key text,
  p_payload jsonb,
  p_priority int default 0,
  p_delay_seconds int default 0,
  p_ordering_key text default null
) returns bigint
language plpgsql
security definer
set search_path = public, pgmq
as $$
declare
  v_msg_id bigint;
begin
  if p_queue not in (
    'hutatsu_account_cleanup', 'hutatsu_backup_snapshot',
    'hutatsu_catalog_index', 'hutatsu_push_fanout',
    'hutatsu_extension_index'
  ) then
    raise exception 'unknown queue %', p_queue using errcode = '22023';
  end if;
  if p_priority < 0 or p_priority > 9 then
    raise exception 'priority out of range' using errcode = '22023';
  end if;
  if p_delay_seconds < 0 or p_delay_seconds > 604800 then
    raise exception 'delay out of range' using errcode = '22023';
  end if;

  delete from public.hutatsu_job_dedupe
   where queue_name = p_queue
     and idempotency_key = p_idempotency_key
     and enqueued_at < now() - interval '24 hours';

  insert into public.hutatsu_job_dedupe (queue_name, idempotency_key)
  values (p_queue, p_idempotency_key)
  on conflict (queue_name, idempotency_key) do nothing;
  if not found then
    return null; -- dobel dalam jendela dedupe: suppress
  end if;

  select pgmq.send(
    p_queue,
    jsonb_build_object(
      'idempotency_key', p_idempotency_key,
      'priority', p_priority,
      'ordering_key', p_ordering_key,
      'payload', p_payload
    ),
    p_delay_seconds
  ) into v_msg_id;
  return v_msg_id;
end $$;

-- Claim: batch di-clamp 1..10 di server juga (jangan percaya pemanggil).
create or replace function public.hutatsu_job_claim(
  p_queue text,
  p_visibility_timeout_seconds int,
  p_batch int default 1
) returns setof pgmq.message_record
language plpgsql
security definer
set search_path = public, pgmq
as $$
begin
  return query
    select * from pgmq.read(
      p_queue,
      greatest(p_visibility_timeout_seconds, 1),
      least(greatest(p_batch, 1), 10)
    );
end $$;

-- Ack: arsip (bukan delete) agar retensi 30 hari bisa diaudit.
create or replace function public.hutatsu_job_ack(
  p_queue text,
  p_message_id bigint
) returns boolean
language sql
security definer
set search_path = public, pgmq
as $$ select pgmq.archive(p_queue, p_message_id) $$;

-- Nack: retry menunda visibilitas; dead-letter memindah pesan ke DLQ
-- lalu mengarsipkan aslinya.
create or replace function public.hutatsu_job_nack(
  p_queue text,
  p_message_id bigint,
  p_dead_letter boolean default false,
  p_retry_delay_seconds int default 0
) returns boolean
language plpgsql
security definer
set search_path = public, pgmq
as $$
declare
  v_message jsonb;
begin
  if p_queue not in (
    'hutatsu_account_cleanup', 'hutatsu_backup_snapshot',
    'hutatsu_catalog_index', 'hutatsu_push_fanout',
    'hutatsu_extension_index'
  ) then
    raise exception 'unknown queue %', p_queue using errcode = '22023';
  end if;
  if p_dead_letter then
    -- Baca baris persis dari tabel queue (pgmq.read mengambil pesan
    -- berikutnya yang terlihat, bukan msg_id tertentu). Nama tabel
    -- hanya dari whitelist di atas, di-quote sebagai identifier.
    execute format(
      'select message from pgmq.%I where msg_id = $1',
      'q_' || p_queue
    ) into v_message using p_message_id;
    if v_message is not null then
      perform pgmq.send(p_queue || '_dlq', v_message);
      perform pgmq.archive(p_queue, p_message_id);
      return true;
    end if;
    return false;
  end if;
  perform pgmq.set_vt(
    p_queue, p_message_id, greatest(p_retry_delay_seconds, 0));
  return true;
end $$;

-- Klien nol akses; hanya worker service_role.
revoke all on function public.hutatsu_job_enqueue(text, text, jsonb, int, int, text)
  from public, anon, authenticated;
revoke all on function public.hutatsu_job_claim(text, int, int)
  from public, anon, authenticated;
revoke all on function public.hutatsu_job_ack(text, bigint)
  from public, anon, authenticated;
revoke all on function public.hutatsu_job_nack(text, bigint, boolean, int)
  from public, anon, authenticated;
grant execute on function public.hutatsu_job_enqueue(text, text, jsonb, int, int, text)
  to service_role;
grant execute on function public.hutatsu_job_claim(text, int, int)
  to service_role;
grant execute on function public.hutatsu_job_ack(text, bigint)
  to service_role;
grant execute on function public.hutatsu_job_nack(text, bigint, boolean, int)
  to service_role;

-- Retensi (dijalankan pg_cron sesudah gerbang BE1, BUKAN di sini):
--   arsip pgmq + DLQ > 30 hari di-purge; baris dedupe > 24 jam dibersihkan
--   oleh hutatsu_job_enqueue per kunci dan sweep terjadwal:
--   delete from public.hutatsu_job_dedupe
--    where enqueued_at < now() - interval '24 hours';
