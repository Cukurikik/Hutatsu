# S3 — Backup Supabase ke B2 + secret tracker pair-tv

Ronde S3 antrean Supabase maksimal (perintah owner 19 Des 2026
"MASUKIN SEMUA"), boxd hutatsu-box11, branch `parallel/box11`,
version code 23755 → 23756. Auth tetap Supabase; Google tidak
didukung dan tidak ditambahkan. Tidak ada apply/deploy produksi:
aktivasi menunggu gerbang owner di bawah.

## Temuan akar

- `pair-tv` sebenarnya sudah membaca secret dari env sejak commit
  `592b541f9`, tetapi fail-open: `Deno.env.get(...) ?? ""` mengirim
  secret kosong ke AniList/Simkl sehingga kegagalan tampil sebagai
  error tracker yang buram, bukan "secret belum dipasang".
- Belum ada backup terjadwal Supabase ke B2 `hutatsu-backup`
  (yang ada backup VPS ke R2, pola yang diikuti ronde ini).

## Yang dikerjakan

1. **Gate secret fail-closed** — `supabase/functions/pair-tv/secrets.ts`
   (`trackerExchangeGate`): AniList/Simkl tanpa secret
   `ANILIST_TV_CLIENT_SECRET`/`SIMKL_CLIENT_SECRET` (kosong/blank
   termasuk) ditolak `503 tracker_secret_missing` + `missingEnv`
   sebelum request apa pun ke tracker; tracker tak dikenal `400
   bad_tracker`; MAL tetap jalan tanpa secret (PKCE). `index.ts`
   memakai gate; tidak ada secret hardcoded (client_id publik tetap).
2. **Backup B2 siap jalan** — `supabase/backup/backup_supabase_to_b2.py`:
   fail-closed exit 2 menyebut nama variabel yang kurang (tanpa dump,
   tanpa jaringan, nilai tidak pernah dicetak); `pg_dump` custom +
   `pg_restore --list`; password hanya via `PGPASSWORD` env, env B2
   di-scrub dari child pg_dump; upload B2 native API ke bucket
   `hutatsu-backup` (kunci terbatas bucket lain ditolak); unduh balik
   + cocokkan ukuran & SHA-256; retensi hanya objek pola
   `supabase/hutatsu-supabase-<UTC>-<sha256>.dump` lewat jendela
   (default 30 hari) dengan lantai simpan 7 terbaru; kegagalan
   retensi dilaporkan terpisah sesudah backup terverifikasi.
3. **Jadwal** — `hutatsu-supabase-backup.timer` harian 03:45 UTC
   (sesudah backup VPS 03:15), service hardened dengan
   `EnvironmentFile=/etc/hutatsu-backup/supabase-b2.env`.
   Panduan aktivasi + restore drill: `supabase/backup/README.md`.

## Test

- `test/server/backup_supabase_to_b2_test.py` — 5 test fake B2:
  fail-closed sebelum dump/jaringan, upload+checksum+retensi
  (2 terhapus, lantai 7, objek asing utuh), unduhan korup gagal
  tanpa retensi, kunci bucket lain ditolak, `--check` tanpa nilai.
- `supabase/functions/pair-tv/secrets.test.ts` — 6 test deno gate;
  logika sama diverifikasi di box via node (deno tidak terpasang).
- `test/core/supabase/supabase_s3_gate_test.dart` — 5 test kontrak
  di suite Flutter: gate 503, nol secret hardcoded, backup
  fail-closed, checksum+lantai retensi, timer hardened.
- Suite penuh via `scripts/ci-server.sh`: analyze bersih
  ("No issues found!"), **10.522 lolos, ~3 skip, 0 gagal**
  ("All tests passed!"). Run pertama 10.521/1 gagal flake
  `echo_library_test` (wilayah lain, nol sentuh diff ini; lolos
  re-run tunggal dan di run kedua). Langkah build debug APK tidak
  bisa jalan di box11: Android SDK tidak terpasang di box ini
  ("No Android SDK found") — keterbatasan provisioning box, diff
  ronde ini nol kode Android/lib selain version code.

## Gerbang owner persis (aktivasi produksi)

1. **Application key B2** terbatas bucket `hutatsu-backup`
   (baca+tulis+hapus versi) + file env mode 600 di host penjadwal
   berisi `B2_APPLICATION_KEY_ID`, `B2_APPLICATION_KEY`, `PGHOST`,
   `PGUSER`, `PGPASSWORD` — lewat jalur aman, bukan chat/repo.
   Lalu pasang unit systemd dan jalankan `--check` + restore drill.
2. **Secret AniList/Simkl** sebagai Supabase Edge Function secrets
   `ANILIST_TV_CLIENT_SECRET` dan `SIMKL_CLIENT_SECRET` lewat
   dashboard/CLI Supabase, lalu deploy ulang `pair-tv`. Selama belum
   dipasang, exchange web gagal aman 503 (perilaku yang memang
   diharapkan, bukan bug).

## Changelog (Unreleased)

- Added: backup terjadwal Supabase ke Backblaze B2 `hutatsu-backup`
  dengan verifikasi checksum unduh-balik dan retensi berlantai;
  fail-closed sampai application key dipasang owner.
- Changed: exchange tracker AniList/Simkl di `pair-tv` gagal aman
  `503 tracker_secret_missing` bila secret belum dipasang, bukan
  mengirim secret kosong ke tracker.
