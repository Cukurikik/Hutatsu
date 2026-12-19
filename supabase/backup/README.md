# Backup Supabase → Backblaze B2 (S3)

Ekspor terjadwal database Supabase Hutatsu ke bucket privat B2
`hutatsu-backup`: `pg_dump` format custom → verifikasi `pg_restore
--list` → upload B2 native API → **unduh balik dan cocokkan SHA-256**
→ retensi (hapus hanya objek pola kita yang lewat jendela, selalu
sisakan 7 terbaru). Nama objek:
`supabase/hutatsu-supabase-<UTC>-<sha256>.dump`.

## Gerbang owner (aktivasi produksi)

Skrip **fail-closed**: tanpa kredensial ia keluar kode 2 menyebut nama
variabel yang kurang — tanpa dump, tanpa panggilan jaringan. Untuk
mengaktifkan, owner memasang lewat jalur aman (bukan chat, bukan repo):

1. **Application key B2** terbatas bucket `hutatsu-backup`
   (baca+tulis+hapus versi untuk retensi), bukan master key.
2. File `/etc/hutatsu-backup/supabase-b2.env` mode `600` di host
   penjadwal berisi `B2_APPLICATION_KEY_ID`, `B2_APPLICATION_KEY`,
   `PGHOST` (host koneksi langsung Supabase), `PGUSER`, `PGPASSWORD`.
   Opsional: `PGPORT`, `PGDATABASE`, `B2_BUCKET_NAME`,
   `BACKUP_RETENTION_DAYS` (30), `BACKUP_KEEP_MIN` (7).
3. Pasang `backup_supabase_to_b2.py` ke `/opt/hutatsu-backup/`,
   unit `hutatsu-supabase-backup.service/.timer` ke systemd,
   `systemctl enable --now hutatsu-supabase-backup.timer`.
4. Verifikasi tanpa jaringan: `backup_supabase_to_b2.py --check`
   (kode 0 = konfigurasi lengkap; nilai tidak pernah dicetak).
5. `pg_dump`/`pg_restore` di host harus versi mayor ≥ server
   Supabase, kalau tidak dump ditolak Postgres sendiri.

Password database hanya lewat environment `PGPASSWORD`, tidak pernah
lewat argv/log. Error B2 hanya mencetak status HTTP, bukan body.

## Restore drill (wajib sebelum percaya backup)

Unduh objek terbaru dari B2, cocokkan SHA-256 di namanya, lalu
`pg_restore --list` dan restore ke database sekali-pakai. Backup yang
belum pernah di-restore belum terbukti.

## Secret tracker pair-tv (S3, pasangan ronde ini)

Exchange AniList/Simkl di Edge Function `pair-tv` membaca secret dari
Supabase Edge Function secrets `ANILIST_TV_CLIENT_SECRET` dan
`SIMKL_CLIENT_SECRET`. Selama belum dipasang owner, exchange gagal
aman `503 tracker_secret_missing` (+ nama env yang kurang) sebelum
menyentuh tracker. MAL memakai PKCE, tanpa secret. Pasang lewat
dashboard/CLI Supabase, lalu deploy ulang function — jangan tempel
nilai secret di chat/repo.
