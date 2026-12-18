# Ekstensi Terkelola R2.1 — pipeline paket R2

Worker read-only di atas bucket R2 privat `hutatsu-ext-packages` +
KV cache index. Resmi per-situs target kita terkelola otomatis;
komunitas boleh di prefix `community/` tetapi user memilih sendiri
unduh/pasang dari aplikasi (label belum terverifikasi).

Rute publik (GET/HEAD saja, tanpa listing/tulis):
- `GET /health`
- `GET /ext-index/{official|community}/index.json` (KV cache, TTL 60–3600 dtk)
- `GET /ext-packages/{official|community}/{site}/{semver}/{file}.apk`
  (immutable, Range/resume didukung)

Runbook deploy (server/CI saja; API key/account ID tidak masuk aplikasi):
1. Buat bucket R2 privat `hutatsu-ext-packages` (jangan aktifkan r2.dev).
2. Buat KV namespace, isi id-nya di wrangler.toml.
3. Pastikan billing alert aktif, baru set BILLING_ALERT_CONFIRMED="true"
   (alert bukan hard cap; R2 menagih lewat free tier, egress gratis).
4. `wrangler deploy`, cek `/health` configured:true, unggah index uji,
   verifikasi 200/304/404 traversal.
5. Publish paket/index bertanda tangan adalah ronde R2.2; loader DEX R2.3.

Test: `node --test src/index.test.mjs`
