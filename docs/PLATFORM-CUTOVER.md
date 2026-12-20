# Persiapan cutover platform (tanpa secret owner)

Runbook ini disiapkan dari kode/config repo dan laporan ronde yang
sudah PASS. Ia **tidak** mengubah konfigurasi live apa pun dan
**tidak** memegang nilai secret: yang dicatat hanya nama gerbang,
nama env/secret, urutan aman, dan rollback. Gerbang mesinnya ada di
`lib/core/platform/platform_cutover_gate.dart` (fail-closed, fakta
kehadiran saja) dan dijaga `test/core/platform/platform_cutover_gate_test.dart`.

## Keadaan terverifikasi dari repo

- **Login tetap Supabase** (proyek owner, region Singapura).
  Override staging `SUPABASE_URL` + `SUPABASE_ANON_KEY` wajib
  berpasangan; `selectLaunchAuthRoute` gagal keras bila hanya satu.
  Sesi lama tidak dibaca ulang; pengguna daftar/masuk lagi.
- **Firebase bukan auth.** Nol `firebase_auth` di `pubspec.yaml`/`lib/`.
  Firebase hanya Crashlytics (F1), Analytics (F2), Remote Config
  (F3), Messaging (F4), App Check pantau (F5), Performance (F6) —
  semuanya gate fail-closed. `android/app/google-services.json` dan
  `ios/Runner/GoogleService-Info.plist` di-gitignore, tidak di repo.
- **Signing rilis fail-closed** (Paket 5): build rilis yang dituntut
  tanpa `key.properties` gagal keras, workflow membuktikan alias dan
  fingerprint penanda tangan. `site/release.json` jujur:
  `no-stable-release-published`, checksum/fingerprint `null`.
- **Situs Vercel** (`site/`): landing + unduh + privasi (V1),
  placeholder reset/konfirmasi ber-header `no-store`/`no-referrer`/
  `noindex`, proxy translator fail-closed (`TRANSLATE_ENABLED` harus
  `true` + env auth Supabase). Paket V2 (reset/konfirmasi), V3
  (pairing TV), V5 (admin read-only), V6 (observabilitas), V7
  (domain kustom) PASS **bersyarat merge/cutover** — belum berarti
  live; V2/V7 menunggu domain + SMTP owner.
- **Cloudflare**: C1 keep-alive, C2 sync JWT, C3 merge RPC, C6 aset
  R2, C7 cermin Pages tercatat LIVE di laporan ronde; C4
  profile_lock dan C5 klien sync PASS bersyarat (verifikasi dua
  perangkat token asli masih gerbang owner). Jangan mengarang status
  di luar laporan itu.
- **Ekstensi Terkelola R2 belum live.**
  `cloudflare/ext-packages/wrangler.toml` sudah memakai KV
  namespace asli (id publik, bukan secret), tetapi
  `BILLING_ALERT_CONFIRMED = "false"` sehingga Worker tetap
  fail-closed sampai billing alert terverifikasi owner. Index bertanda tangan schema
  v2 ditolak aplikasi bila `generatedAt` lebih tua dari 30 hari;
  contoh tenggat: index terbit 2026-12-18 UTC basi pada
  **2027-01-17 UTC**, republish wajib jalan sebelum itu (lead 7
  hari). Workflow `ext-index-republish.yml` mingguan ter-guard
  secret `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`,
  `EXT_INDEX_SIGNING_KEY_PEM` dan artefak
  `cloudflare/ext-packages/manifest.official.json`; tanpa itu ia
  berhenti jujur tanpa deploy.
- **Host web lama** masih dipakai tautan `/open/`, `/pair/`,
  `/tv-connect/` sampai rute itu ada di host baru; flip-nya satu
  konstanta di `lib/core/environment.dart`, sesudah rute terbukti.

## Urutan cutover aman

1. **Bekukan basis**: merge berurutan selesai, suite penuh hijau di
   head merge, version code final urutan merge. Server-green bukan
   device-green: uji perangkat owner sebelum klaim rilis.
2. **Signing dulu**: owner membuat keystore rilis + backup, mengisi
   secret GitHub `ANDROID_KEYSTORE_BASE64`,
   `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`,
   `ANDROID_KEY_ALIAS`, memutuskan Play Store vs APK langsung.
   Build rilis membuktikan fingerprint = kunci owner, bukan debug.
   Baru sesudah itu `site/release.json` boleh diisi versi, URL,
   SHA-256, fingerprint.
3. **Domain + SMTP**: domain kustom owner (DNS milik owner) dan
   provider SMTP selain yang ditolak owner, SPF/DKIM/DMARC beres,
   click tracking mati. Tanpa ini reset/konfirmasi produksi tidak
   layak dan langkah 4 tidak dimulai.
4. **Env Vercel** (nama saja): env auth Supabase untuk reset/
   konfirmasi/pairing/admin, `TRANSLATE_ENABLED` hanya bila proxy
   translator memang dinyalakan, beserta
   `TRANSLATE_ALLOW_ANONYMOUS=false` kecuali owner memutuskan lain,
   HMAC/cache/Upstash bila fitur itu dipakai. Deploy preview dulu,
   verifikasi rute auth `no-store`/`no-referrer`, lalu production.
5. **Supabase**: `site_url` ke domain final, allowlist persis path
   web reset/konfirmasi + skema aplikasi lama yang masih sah;
   wildcard dilarang. Uji akun uji: daftar → email tiba → klik
   lintas perangkat → login; reset dari aplikasi → password baru →
   login; token kedaluwarsa/pakai ulang gagal jujur.
6. **Flip terakhir**: `mailer_autoconfirm=false` hanya sesudah
   langkah 3–5 terbukti (`mayFlipMailerAutoconfirmOff`). Membaliknya
   mengunci pendaftar baru.
7. **Cloudflare lanjutan**: env Worker (nama saja)
   `SUPABASE_JWKS_URL`/`SUPABASE_JWT_ISSUER`/`SUPABASE_JWT_AUDIENCE`
   untuk sync, billing alert R2 terkonfirmasi sebelum bucket
   ekstensi dibuka (KV namespace asli sudah terpasang, id publik),
   kunci privat Ed25519 index hanya di CI secret, manifest resmi
   tersedia. Publish index dry-run dulu, lalu execute; verifikasi
   aplikasi menerima index dan menolak yang basi.
8. **Apple**: plist iOS/tvOS + APNs + Apple team owner; tanpa itu
   klaim iOS/push Apple tidak dibuat.
9. **Flip host web** tautan share/pair hanya sesudah `/open/`,
   `/pair/`, `/tv-connect/` terbukti hidup di host baru.

## Rollback

- **Email**: saklar satu langkah — kembalikan
  `mailer_autoconfirm=true` dan `site_url`/allowlist lama; akun yang
  sudah terkonfirmasi tidak terpengaruh.
- **Vercel**: rollback deployment satu langkah (batas free tier);
  karena itu preview + verifikasi sebelum production wajib.
- **Signing**: rilis debug-signed tidak pernah diterbitkan sebagai
  stabil; bila fingerprint tidak cocok, workflow gagal keras dan
  tidak ada artefak yang diumumkan. Keystore hilang = update tidak
  bisa memakai kunci sama — backup owner adalah rollback-nya.
- **Index ekstensi**: aplikasi menolak index basi/tak bertanda
  tangan dan jatuh ke cache terakhir bagus/index bawaan; republish
  ulang dengan `generatedAt` baru memulihkan. Jangan menurunkan
  batas 30 hari untuk menutupi republish yang macet.
- **Sync Cloudflare**: matikan pintu Worker (env/kill switch)
  mengembalikan aplikasi ke data lokal; merge di Postgres tidak
  dihapus saat rollback pintu.
- **Host web**: kembalikan satu konstanta base URL; tautan lama
  tetap sah selama host lama hidup.

## Daftar gerbang owner persis (belum ada = belum cutover)

1. Keystore rilis Android + backup + 4 secret GitHub signing di atas.
2. Keputusan Play Store vs APK langsung.
3. Domain kustom milik owner + akses DNS-nya.
4. Provider SMTP + kredensialnya di dashboard (bukan di repo/chat).
5. Env Vercel production (nama di langkah 4) di dashboard Vercel.
6. Env/secret Cloudflare + billing alert R2 (KV namespace asli
   sudah terpasang).
7. Kunci privat Ed25519 index ekstensi di CI secret + manifest resmi.
8. Plist iOS/tvOS + APNs + Apple team.
9. Verifikasi dua perangkat sync token asli + uji perangkat rilis.
10. Perintah push/merge final dan perintah deploy live — cutover
    tidak jalan hanya karena runbook ini ada.
