# S1 — Kebersihan Database Supabase

Ronde S1 antrean memaksimalkan Supabase (perintah owner 19 Des 2026).
Migrasi: `supabase/migrations/20261219000000_db_hygiene_cron_vault.sql`
(idempoten, aman diulang). Wilayah: database/migrasi saja; auth UI,
player, dan merge tidak disentuh. Auth tetap Supabase email/password.

**Status apply: BELUM di-apply ke Supabase produksi.** Di box penulis
tidak ada Supabase CLI/psql dan tidak ada jalur kredensial aman yang
terbukti, jadi migrasi disiapkan siap-apply dan dibuktikan lokal
(lihat Bukti). Apply + verifikasi di bawah adalah gerbang tersisa.

## 1. pg_cron cleanup harian

Job `hutatsu-db-cleanup`, jadwal `17 3 * * *` (03:17 UTC = 12:17 JST),
memanggil `public.hutatsu_db_cleanup()`. Fungsi security-definer,
advisory-lock (jalan ganda = skip), tiap delete dibatasi batch 5.000
baris, execute hanya `service_role`/postgres (anon + authenticated
di-revoke). Isi satu pass:

- `tv_pairings`: kedaluwarsa > 1 jam lalu (TTL klien 5 menit; 1 jam
  menyerap skew jam TV), plus baris `consumed` berumur > 15 menit
  supaya `app_secret`/`tracker_blob` yang sudah diambil TV tidak
  mengendap di tabel sampai kedaluwarsa.
- `watch_rooms`: host account sudah tidak ada, atau tidak ada update
  baris selama 7 hari. Klien tidak pernah menulis `updated_at`
  (hanya default insert; beat host 4 detik broadcast tanpa tulis DB),
  jadi migrasi menambah trigger `watch_rooms_touch_updated_at` agar
  "basi" berarti tidak aktif, bukan sekadar tua. Klien tidak punya
  policy delete, jadi tanpa cleanup ini room menumpuk selamanya.
- Baris yatim `user_key` (tabel legacy, bila ada): `user_key`
  berbentuk UUID tanpa baris `auth.users` yang cocok. Kunci non-UUID
  adalah id legacy pra-migrasi yang menunggu claim dan **tidak pernah
  disentuh**. Baris hanya bisa ditulis pengguna login, jadi kunci
  UUID tanpa akun berarti akun dihapus; datanya dibuang demi privasi.
- Akun yatim `auth.users`: tidak pernah terkonfirmasi (email dan
  telepon), tidak pernah login, tanpa baris `profiles`, berumur
  > 30 hari (batch 500). Yang terkonfirmasi, pernah login, atau
  punya profil tidak disentuh. Akun terhapus yang belum pernah
  terkonfirmasi tidak kehilangan apa pun dan bisa daftar ulang.

Sengaja **tidak** dibersihkan: `sync_mutations` (ledger idempotensi)
dan baris `profile_sync_leases` (fencing token harus monoton).
Objek Storage tidak dihapus lewat SQL (menghapus baris
`storage.objects` tidak menghapus objeknya); cleanup avatar tetap
pekerjaan jalur API.

**Jangan apply migrasi ini di database sync VPS**: cleanup yatim
mengacu ke `auth.users` proyek owner; populasi auth yang berbeda
membuat baris hidup terlihat yatim. Semua statement tabel legacy
di-guard `to_regclass`, jadi migrasi tetap bersih di proyek owner
yang hanya punya permukaan bidang A.

## 2. Index + advisor

Audit dari skema/migrasi repo (bukan dari advisor live, karena belum
ada akses produksi di ronde ini):

| Temuan | Perbaikan |
| --- | --- |
| `pair-tv` mencari `code` + status `pending`; index lama hanya `code` | `idx_tv_pairings_code_status (code, status)`; index lama `idx_tv_pairings_code` di-drop (tertutup prefix composite) |
| Predikat cleanup pairing tanpa index | `idx_tv_pairings_expires_at (expires_at)`, partial `idx_tv_pairings_consumed_created (created_at) where status='consumed'` |
| Policy RLS update `watch_rooms` memfilter `host_key`, PK adalah `code` | `idx_watch_rooms_host_key (host_key)` |
| Predikat room basi tanpa index | `idx_watch_rooms_updated_at (updated_at)` |
| FK `profile_mylist_categories → profile_list_categories` kolomnya bukan prefix PK (FK tak ber-index; delete kategori seq-scan) | `idx_profile_mylist_categories_category (user_key, profile_id, category_id)` (guarded; tabel tidak ada di proyek owner) |

FK lain di skema repo semuanya prefix primary key, tidak butuh index
tambahan. Policy permukaan owner sudah membungkus `auth.uid()` dalam
`(select ...)` sejak `20261215000000`, jadi tidak ada rewrite policy
di ronde ini. Policy legacy di `0002/0004/0005/0007`, series_groups,
dan notifications masih memanggil `auth.uid()` tanpa bungkus
(initplan per baris); tabel-tabel itu tidak ada di proyek owner dan
policy-nya sengaja tidak disentuh — catat sebagai pekerjaan terpisah
bila permukaan legacy itu dihidupkan lagi di Supabase.

## 3. Vault untuk secret Edge Function

Migrasi mengaktifkan ekstensi `supabase_vault` (guarded + WARNING
bila tidak tersedia) dan membuat satu-satunya pintu dari Edge
Function ke Vault: `public.edge_secret(p_name)`, security-definer,
execute hanya `service_role`, dengan allowlist nama:

- `pair_tv_anilist_client_secret`
- `pair_tv_simkl_client_secret`

Nama di luar allowlist, nama null, Vault belum ada, atau nilai belum
diset → return `null` (fail-closed; pemanggil tidak boleh mengarang
fallback). Migrasi tidak membuat nilai secret apa pun. Nilai diset
owner di luar repo (ronde S3 memasang + menyambungkan `pair-tv`):

```sql
-- Jalankan sebagai postgres di SQL editor proyek owner.
-- Ganti <nilai> di tempat; jangan commit nilai ke repo/chat.
select vault.create_secret(
  '<nilai>', 'pair_tv_anilist_client_secret', 'pair-tv AniList');
select vault.create_secret(
  '<nilai>', 'pair_tv_simkl_client_secret', 'pair-tv Simkl');
-- Rotasi: vault.update_secret(<id>, '<nilai-baru>') — id dari
-- select id, name from vault.secrets;
```

## Apply + verifikasi (gerbang tersisa)

1. Apply `20261219000000_db_hygiene_cron_vault.sql` ke proyek owner
   (SQL editor / Management API / CLI, jalur yang biasa dipakai).
   Perhatikan WARNING di log apply: warning pg_cron/Vault berarti
   ekstensi belum aktif dan jadwal/pintu Vault belum terpasang.
2. Verifikasi jadwal dan fungsi:

   ```sql
   select jobname, schedule, command, active
     from cron.job where jobname = 'hutatsu-db-cleanup';
   select public.hutatsu_db_cleanup();  -- pass manual pertama
   select indexname from pg_indexes
    where schemaname = 'public' and indexname like 'idx_%'
    order by 1;
   ```

3. Jalankan `test/server/db_hygiene_test.sql` (sintetis, rollback).
4. Set nilai Vault (di atas) saat S3 menyambungkan `pair-tv`.

## Bukti lokal (box penulis)

- Postgres 16 vanilla (Docker) + stub `auth`/`cron`/`vault`:
  migrasi apply dua kali berturut-turut tanpa error (idempoten),
  job cron tepat satu, index redundan ter-drop,
  `edge_secret` mengembalikan nilai allowlist dan `null` untuk nama
  di luar allowlist.
- `test/server/db_hygiene_test.sql` di harness yang sama: pass
  pertama `tv_pairings=2, watch_rooms=2, orphan_mylist=1,
  orphan_user_rows=1, orphan_auth_accounts=1`; pass kedua semua nol.
  Baris yang dilindungi terbukti selamat: pairing segar, room segar,
  room tua yang baru di-update, akun terkonfirmasi / pernah login /
  punya profil / masih muda, baris legacy non-UUID, baris user asli.
  `anon` dan `authenticated` terbukti ditolak menjalankan kedua
  fungsi.
- Test kontrak Dart `test/core/supabase/db_hygiene_migration_test.dart`
  (pola `sync_merge_migration_test.dart`) memaku bentuk fail-closed
  migrasi. Batas jujur: harness stub bukan Supabase asli — perilaku
  ekstensi pg_cron/supabase_vault asli dan advisor live baru terbukti
  sesudah apply + verifikasi di atas.
- `scripts/ci-server.sh` di box penulis: Analyze bersih, suite penuh
  **10.547 lulus / 0 gagal / 3 skip**; langkah build APK berhenti
  karena box penulis tidak punya Android SDK (celah lingkungan box,
  bukan kode ronde ini — perubahan hanya SQL, test Dart, laporan,
  dan version code 23755 → 23756). Build dibuktikan di merge.
