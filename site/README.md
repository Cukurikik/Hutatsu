# Hutatsu web (Vercel V1)

Situs statis Hutatsu untuk https://hutatsu.vercel.app — vanilla HTML/CSS,
0 JavaScript wajib, anggaran total ≤150 KB (diperiksa `scripts/check_vercel_site.py`
di root repo).

Isi: landing `/` (id) + `/en/` dengan hreflang, `/download/` jujur soal status
rilis, `/privacy/` + `/en/privacy/`, placeholder noindex `/reset-password/` dan
`/confirm-email/` (alur sungguhan = ronde V2, menunggu domain + SMTP owner),
`robots.txt`, `sitemap.xml`, `manifest.webmanifest`, `release.json`, dan
`vercel.json` (CSP enforce ketat, header keamanan; HSTS bawaan Vercel tidak
ditimpa).

Keputusan jujur V1:
- Belum ada rilis stabil: `release.json` berstatus
  `no-stable-release-published` tanpa checksum/sidik jari karangan. Isi ketiganya
  hanya dari artefak rilis sungguhan saat Paket 5 (signing) selesai.
- Service worker PWA sengaja dilewati tahap ini (diizinkan rencana V1) agar tidak
  ada risiko cache halaman auth / `release.json`; manifest tetap disediakan.
- Tautan status: subdomain `hutatsu` dari API Better Stack
  (https://hutatsu.betteruptime.com).
- Tanpa domain kustom dan tanpa SMTP pada tahap ini (gerbang owner V0/V2/V7).

Deploy: `vercel_api.py deploy-static --team <teamId> --project hutatsu --dir site`
dari root repo (connector `custom.vercel-api`). Jalankan pemeriksa dulu:
`python3 scripts/check_vercel_site.py`.

## V4 — Proxy translator (`/api/v1/*`)

Node functions di `api/v1/` + inti bersama `api/_lib/core.cjs`; test di
`tests-web/translate.test.cjs` (root repo, `node --test tests-web/translate.test.cjs`).
Kontrak: `POST /api/v1/translate` (≤100 segmen, ≤20.000 karakter, status
per segmen `translated|cached|untranslated`), `GET /api/v1/languages`
(CDN cache), `GET /api/v1/health` (tanpa upstream, `no-store`;
HTTP 200 hanya bila benar-benar siap produksi, selain itu 503). Provider utama
`google-translate-api-x` 10.7.3 (MIT, di-pin di `package.json`);
fallback deep-translator hanya bila layanan Python terpisah dikonfigurasi
env, Lingva hanya instance owner sendiri (default mati, publik ditolak).

Fail-closed: tanpa `TRANSLATE_ENABLED=true` + env auth Supabase
(`SUPABASE_URL`/`SUPABASE_JWKS_URL`, `SUPABASE_JWT_ISSUER`,
`SUPABASE_JWT_AUDIENCE`) endpoint menjawab 503 jujur — tidak pernah proxy
terbuka. Auth JWT Supabase via JWKS lokal; tamu anonymous hanya bila
`TRANSLATE_ALLOW_ANONYMOUS=true` (kuota ketat). Rate-limit per user/IP
berbasis karakter + cache HMAC konten publik + idempotency memakai
Upstash bila `UPSTASH_REDIS_REST_URL`/`UPSTASH_REDIS_REST_TOKEN` ada;
tanpa itu degradasi memori per-instance (health `ok:false` +
`store_memory_degraded`, HTTP 503) — bukan siap produksi, karena
kuota/idempotency antar-instance tidak terjamin. Kuota karakter hanya
kena segmen yang benar-benar dikirim upstream: cache-hit, segmen
kosong, dan replay idempotency tidak kena; segmen yang berakhir
`untranslated` kuotanya dikembalikan. Request invalid/auth-gagal ikut
ter-limit bucket IP pra-auth (`TRANSLATE_RATE_LIMIT_PREAUTH_PER_MIN`,
default 3x limit user) sebelum verifikasi JWT. IP klien dibaca dari
header platform Vercel `x-real-ip`/`x-vercel-forwarded-for` (validasi
IP), bukan entri pertama `x-forwarded-for` yang bisa di-spoof;
`x-forwarded-for`/socket hanya fallback bila header platform absen
(dev/non-Vercel — di luar Vercel fallback itu tidak tepercaya). Body translate wajib `Content-Type: application/json`
(selain itu 415) dan ≤256 KB (413).
Env lain (nama saja): `TRANSLATE_CACHE_ENABLED`,
`TRANSLATE_CACHE_TTL_SECONDS`, `TRANSLATE_CACHE_HMAC_SECRET`,
`TRANSLATE_PROVIDER_ORDER`, `TRANSLATE_UPSTREAM_TIMEOUT_MS`,
`TRANSLATE_RATE_LIMIT_USER_PER_MIN`, `TRANSLATE_QUOTA_USER_CHARS_PER_DAY`,
`TRANSLATE_RATE_LIMIT_GUEST_PER_MIN`,
`TRANSLATE_QUOTA_GUEST_CHARS_PER_DAY`,
`TRANSLATE_RATE_LIMIT_PREAUTH_PER_MIN`, `TRANSLATE_IDENTITY_HMAC_SECRET`,
`TRANSLATE_AUTH_TIMEOUT_MS`, `TRANSLATE_STORE_TIMEOUT_MS`,
`TRANSLATE_ALLOW_PRIVATE_UPSTREAM`, `DEEP_TRANSLATOR_BASE_URL`,
`DEEP_TRANSLATOR_SHARED_TOKEN`, `LINGVA_BASE_URL`, `LINGVA_OWNER_INSTANCE`,
`TRANSLATE_ALLOWED_ORIGIN`. Nilai secret tidak pernah masuk repo/log.

### Keamanan & operasi V4 (perbaikan review)

- URL keluar (JWKS Supabase, deep-translator, Lingva, Upstash) wajib
  HTTPS + host publik; IP privat/link-local/loopback, hostname lokal,
  dan userinfo ditolak. Pengecualian hanya flag dev eksplisit
  `TRANSLATE_ALLOW_PRIVATE_UPSTREAM=true` (jangan di produksi; http pun
  hanya ke host privat saat flag itu). Semua fetch keluar
  `redirect: 'error'`. Catatan jujur: hostname publik yang resolve ke
  IP privat (DNS rebinding) tidak dibuktikan di kode — mitigasinya
  checklist WAF/egress di bawah.
- JWKS: single-flight, force-refresh saat kid-miss maks 1x/menit,
  negative-cache kid tak dikenal HANYA sesudah fetch sukses. Fetch
  gagal -> cooldown kegagalan 60 detik (tidak menghajar JWKS), cache
  stale ≤1 jam tetap dipakai untuk kid yang dikenal, kid tak dikenal
  saat fetch gagal = 503 `auth_unavailable` tanpa negative-cache
  (rotasi kunci tidak ikut terblokir). Deadline auth
  `TRANSLATE_AUTH_TIMEOUT_MS` (default 4000), store
  `TRANSLATE_STORE_TIMEOUT_MS` (default 3000).
- Idempotency: limit request kena sebelum replay; reservasi atomik
  (Upstash `SET NX` + Lua swap; memori atomik satu thread —
  antar-instance tanpa Upstash tidak terjamin). Request bersamaan
  kunci sama = 409 `idempotency_in_progress`.
- Store: error pipeline Upstash diperiksa; kuota/idempotency
  fail-closed 503 bila Upstash terkonfigurasi tapi error/tidak valid
  (cache konten tetap degradasi tanpa-cache). Kuota atomik Lua
  INCRBY+EXPIRE-aman; pengembalian kuota hanya pada kunci yang masih
  ada. Map memori cache TERPISAH dari Map ketat kuota/idempotency,
  keduanya cap entri+byte (cache 5.000 entri/4 MiB, ketat 5.000/8 MiB):
  banjir cache hanya mengevict cache, tidak pernah kuota/idempotency;
  Map ketat penuh fail-closed 503, bukan mengevict entri hidup.
  JSON upstream dibaca streaming dengan cap byte (berhenti+cancel
  saat cap terlampaui). TTL cache maks
  30 hari. Hash sub/IP selalu HMAC; bersama Upstash secret stabil
  wajib (`TRANSLATE_IDENTITY_HMAC_SECRET` atau
  `TRANSLATE_CACHE_HMAC_SECRET`), selain itu 503 jujur.
- Health `configured` jujur terbatas: provider Google true hanya bila
  `require.resolve('google-translate-api-x')` berhasil dari lokasi
  `api/_lib/core.cjs` — itu membuktikan paket terpasang/ter-resolve,
  BUKAN `require()` sukses, API-nya cocok, atau upstream Google hidup
  (kesehatan provider lihat `breaker`/`lastOkAt`). Deep/Lingva hanya
  bila URL lolos validasi di atas. Health `ok:true`/HTTP 200 hanya
  bila provider yang ada di `TRANSLATE_PROVIDER_ORDER` terkonfigurasi
  dan breaker-nya tidak terbuka semua, auth+enabled siap, DAN store
  layak produksi (Upstash + secret HMAC stabil); mode memori =
  `ok:false`, `degraded:true`, HTTP 503, `no-store`. Respons per
  segmen memuat `provider` sendiri (`mixed` di level payload bila
  lebih dari satu).
- Routing: kunci `trailingSlash` tidak ada sama sekali di
  `vercel.json` (di-assert tepat oleh test+checker) agar `/api/v1/*`
  tidak kena 308; slash kanonis halaman statis dijaga redirect
  eksplisit yang di-assert persis di `vercel.json` (tidak ada
  redirect untuk `/api/*`).
- `package-lock.json`: BELUM ada — gerbang owner melarang install
  `google-translate-api-x` saat ini, dan lockfile tanpa install akan
  mengarang integrity hash. Buat lockfile (`npm install
  --package-lock-only` di `site/`) hanya sesudah owner membuka
  gerbang itu, lalu commit bersama `package.json`.

### Checklist WAF / Vercel Firewall (manual owner, belum diterapkan)

Belum ada aturan yang diterapkan dari repo ini (deploy/WAF = langkah
owner). Sebelum `TRANSLATE_ENABLED=true` di produksi:

- [ ] Rate-limit rule Firewall untuk `POST /api/v1/translate`
      per IP (mis. 60/menit) + blokir sementara pelanggar berulang.
- [ ] Bot protection / challenge untuk `/api/v1/*` dari user-agent
      kosong/mencurigakan; aplikasi resmi memakai Bearer JWT.
- [ ] Batasi method: hanya POST translate, GET languages/health.
- [ ] Alert saat 429/503 melonjak (kuota, store, auth) dan saat
      breaker provider terbuka berulang (health `providers`).
- [ ] Env produksi terpasang semua + secret HMAC stabil; flag
      `TRANSLATE_ALLOW_PRIVATE_UPSTREAM` TIDAK terpasang.
- [ ] Upstash Redis: eviction policy `noeviction` (WAJIB) — policy
      `allkeys-lru`/sejenis bisa mengevict kunci kuota (`rl:*`) dan
      idempotency (`idem:*`) diam-diam saat memori penuh, membatalkan
      jaminan fail-closed. Pantau memori + alert sebelum penuh;
      idealnya DB/instance terpisah untuk cache (`tr:*`) vs
      kuota/idempotency agar banjir cache tidak menekan yang ketat.
      Dengan `noeviction`, tulis saat penuh error: kuota/idempotency
      fail-closed 503, cache degradasi tanpa-cache (jujur, terlihat).
- [ ] Health monitoring memperlakukan HTTP 503/`ok:false` (termasuk
      mode memori degraded) sebagai tidak siap, bukan liveness hijau.
- [ ] Egress: hanya host Supabase/Upstash/provider yang diharapkan;
      waspadai DNS rebinding untuk URL provider dari env.
- [ ] Uji `curl -i` POST `/api/v1/translate` tanpa slash: tidak
      boleh 308; halaman statis tanpa slash tetap 308 ke bentuk `/`.
