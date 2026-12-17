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
(CDN cache), `GET /api/v1/health` (tanpa upstream). Provider utama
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
tanpa itu degradasi memori/tanpa-cache jujur, bukan error pengguna.
Env lain (nama saja): `TRANSLATE_CACHE_ENABLED`,
`TRANSLATE_CACHE_TTL_SECONDS`, `TRANSLATE_CACHE_HMAC_SECRET`,
`TRANSLATE_PROVIDER_ORDER`, `TRANSLATE_UPSTREAM_TIMEOUT_MS`,
`TRANSLATE_RATE_LIMIT_USER_PER_MIN`, `TRANSLATE_QUOTA_USER_CHARS_PER_DAY`,
`TRANSLATE_RATE_LIMIT_GUEST_PER_MIN`,
`TRANSLATE_QUOTA_GUEST_CHARS_PER_DAY`, `DEEP_TRANSLATOR_BASE_URL`,
`DEEP_TRANSLATOR_SHARED_TOKEN`, `LINGVA_BASE_URL`, `LINGVA_OWNER_INSTANCE`,
`TRANSLATE_ALLOWED_ORIGIN`. Nilai secret tidak pernah masuk repo/log.
