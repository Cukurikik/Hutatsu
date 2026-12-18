# Ekstensi Terkelola R2.1+R2.2 — pipeline paket + publish bertanda tangan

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
5. Loader DEX adalah ronde R2.3.

Publish bertanda tangan (R2.2, server/CI saja):
- `publish.mjs` default dry-run mencetak rencana unggah; `--execute`
  wajib `CLOUDFLARE_API_TOKEN` + `CLOUDFLARE_ACCOUNT_ID` di env CI
  dan kunci privat Ed25519 di `EXT_INDEX_SIGNING_KEY_FILE`.
  Tanpa itu pipeline menolak deploy, tidak ada jalan pintas.
- Manifest: `{entries:[{channel,siteId,version,fileName,sha256,
  size,nsfw}], localFiles:{"site@version":"path.apk"}}`. APK resmi
  diunggah apa adanya, hash/size diverifikasi ulang sebelum unggah,
  paket dulu baru index terakhir.
- Index envelope schema v2 ditandatangani Ed25519 atas JSON
  kanonik; aplikasi mem-pin kunci publik + keyId dan menolak
  envelope lain, index basi >30 hari, dan entri komunitas yang
  mengaku verified. Worker menolak menyajikan index tak
  bertanda tangan (502).
- Komunitas: paket ke prefix `ext-quarantine/` yang tidak
  disajikan Worker, `verified:false`, karantina 7 hari; promosi
  sesudah cek tanda tangan/hash/pindai adalah langkah manual
  terpisah. User tetap memilih sendiri unduh/pasang dari aplikasi.
- Republish terjadwal mingguan:
  `.github/workflows/ext-index-republish.yml` (ter-guard secret +
  manifest; belum live sampai secret server + manifest resmi ada).
- Kunci publik hasil publish wajib di-pin di aplikasi saat deploy
  pertama (hardcode public key + keyId saja, bukan kunci privat).

Test: `node --test src/index.test.mjs publish.test.mjs`
