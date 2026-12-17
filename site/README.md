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
