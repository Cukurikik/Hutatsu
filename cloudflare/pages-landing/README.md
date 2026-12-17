# Cloudflare Pages — cermin landing Hutatsu (C7)

Cermin statis halaman perkenalan Hutatsu untuk Cloudflare Pages.
Situs utama tetap **https://hutatsu.vercel.app**; cermin ini hanya cadangan
yang jujur soal dirinya sendiri.

## Kontrak cermin

- **noindex di mana-mana**: meta robots + `X-Robots-Tag` + `robots.txt`
  `Disallow: /`. Canonical semua halaman menunjuk ke `hutatsu.vercel.app`
  (halaman Inggris ke `/en/`).
- **Tanpa rute auth.** Tidak ada halaman masuk/daftar di sini dan tidak akan
  ada placeholder-nya. `/auth/*` dan `/login` di-redirect 302 ke situs utama.
- **Unduhan & privasi** di-redirect 302 ke halaman canonical-nya.
  Belum ada rilis stabil; halaman cermin menyatakannya apa adanya.
- **Deep-link** `/open/*`, `/pair/*`, `/tv-connect/*` menjawab **404 jujur**:
  tidak ada rule redirect untuknya (Pages tidak mendukung rewrite-ke-404)
  dan tidak ada aset di rute itu, jadi Pages menyajikan `404.html` dengan
  status 404 otomatis. Tambahkan redirect 302 ke canonical hanya setelah
  rute canonical benar-benar hidup.
- **0 JavaScript, 0 form, 0 pelacak.** CSP `default-src 'none'` di `_headers`;
  satu-satunya subresource adalah `style.css`, `favicon.svg`, dan manifest
  dari origin yang sama.
- Halaman: `/` (Indonesia), `/en/` (English), `404.html` dwibahasa.

## Struktur

```
cloudflare/pages-landing/
  public/                  <- output directory Pages (yang di-deploy)
    index.html  en/index.html  404.html
    style.css  favicon.svg  manifest.webmanifest
    robots.txt  _headers  _redirects
  check_pages_landing.py   <- checker kontrak cermin (stdlib saja)
  RUNBOOK-DNS-WAF-TURNSTILE.md
  wrangler.toml
```

## Checker

```
python3 cloudflare/pages-landing/check_pages_landing.py
```

Memvalidasi: noindex + canonical semua HTML, tidak ada file/rute auth,
tidak ada JavaScript/form/inline style, header keamanan + CSP ketat,
redirect yang benar dan hanya ke host canonical, `robots.txt` disallow
semua, tidak ada nama lama atau string berbentuk secret, tautan internal
valid, ukuran total di bawah anggaran. Jalankan sebelum setiap deploy dan
setiap mengubah isi `public/`.

## Deploy

Deploy dikoordinasikan sesudah review; jangan deploy dari salinan yang
belum lolos checker. Bentuk perintahnya (project Pages baru, direct upload):

```
python3 cloudflare/pages-landing/check_pages_landing.py
wrangler pages deploy cloudflare/pages-landing/public --project-name hutatsu-landing
```

Tidak ada build step dan tidak ada environment variable yang dibutuhkan;
cermin ini tidak memegang kredensial apa pun.

## Degradasi jujur

- Akun Cloudflare terhubung punya **0 zona**; `skom.id` ada di akun lain dan
  tidak disentuh. Karena itu DNS/WAF/Turnstile **belum diterapkan** — lihat
  `RUNBOOK-DNS-WAF-TURNSTILE.md` untuk konfigurasi siap zona sendiri.
- WAF/Turnstile Cloudflare tidak melindungi `hutatsu.vercel.app` (zona
  Vercel). Cermin `*.pages.dev` hanya mengandalkan `_headers`.
- Cermin bisa tertinggal dari situs utama; canonical + banner cermin di
  setiap halaman memastikan pengunjung dan mesin pencari diarahkan ke
  sumber yang benar.
