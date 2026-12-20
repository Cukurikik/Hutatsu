# Pairing TV Web Hutatsu (Vercel V3)

Paket **merge-aman**: paket ini tinggal di `vercel/pair-tv/` dan tidak
membuat/mengubah file root situs. Situs (`site/`) hari ini **belum**
menyajikan rute `/pair` — paket ini belum terintegrasi dan belum deploy.

**Jalur resmi pairing TV adalah Edge Function Supabase `pair-tv`**
(`supabase/functions/pair-tv/`), yang dipanggil langsung oleh aplikasi.
Paket Vercel ini **bukan implementasi pairing kedua**: ia hanya front-end
web yang meneruskan `info`/`approve` ke Edge Function itu dengan JWT user
(lihat `api/pair/_lib.js`), tidak pernah membaca/menulis tabel
`tv_pairings` sendiri, dan tidak memegang secret pairing apa pun. Jangan
menambah logika pairing di sini; perubahan perilaku pairing milik Edge
Function. Rincian: `docs/BACKEND-DOBEL-HARDENING.md`; inventaris rute: `docs/BACKEND-CONTRACT.md` bagian 3. Nol dependensi (HTML/CSS/JS vanilla + Vercel Function Node
stdlib), nol skrip pihak ketiga dan nol analytics di rute pair.

Isi:

- `pair/index.html` (id) + `pair/en/index.html` (en): halaman `/pair` statis,
  `noindex`, login web Supabase, input/prefill kode 8 karakter **tanpa
  auto-approve**, nama perangkat dari aksi `info`, approve eksplisit klik,
  peringatan hanya setujui kode di TV sendiri, opsi keluar sesudah approve.
- `pair/pair.js`, `pair/pair.css`: aset same-origin halaman pair.
- `api/pair/{login,logout,session,info,approve}.js` + `_lib.js`: server
  route. Login diproksi server; access token hanya di cookie `httpOnly`
  (`__Host-`, `Secure`, `SameSite=Lax`, maks 1 jam, refresh token tidak
  disimpan) dan tidak pernah sampai ke JavaScript browser.
- `headers.vercel.json`: snippet header untuk digabung ke `vercel.json`
  root situs saat merge (`no-store`, `no-referrer`, `frame-ancestors
  'none'`, CSP ketat). `frame-ancestors` hanya bekerja lewat header HTTP.
- `check_pair_tv.py` + `tests/`: checker stdlib, test mutasi negatif
  (auto-approve prefill, secret bocor, error membedakan, tanpa cek Origin,
  analytics di pair, logout scope global, approve membaca kolom hidup),
  probe perilaku server node (`tests/test_pair.mjs`), dan probe perilaku
  UI snapshot kode (`tests/test_pair_ui.mjs`).

## Keamanan (ringkas)

- Setiap `info`/`approve`: cek `Origin` same-host + `Sec-Fetch-Site`
  (anti-CSRF), validasi `getUser()` server-side ke `/auth/v1/user`, lalu
  JWT user diteruskan ke Edge Function `pair-tv`. Identitas diambil
  `pair-tv` dari JWT; body upstream dibangun ulang persis `{action, code}`,
  field browser lain (mis. user id) diabaikan.
- Respons `info` disanitasi: hanya `deviceName` yang diteruskan ke
  browser. Secret pairing (`tv_secret`/`app_secret`) tidak pernah ke
  browser; nol secret/service-role di paket ini.
- Kode salah/kedaluwarsa/sudah dipakai/format salah = status 400 + body
  generik yang sama persis. Rate limit anti tebak per IP + per user
  (pair 10/user dan 30/IP, session 60/IP, login 10/email dan 20/IP, semua
  per 5 menit) → 429. Rate limit IP dicek **sebelum** `getUser()` di
  session/info/approve, supaya banjir tanpa login tidak mengamplifikasi
  panggilan ke Auth upstream. Eviction bucket membuang yang kedaluwarsa
  lalu tertua satu per satu, bukan clear-all yang mereset semua hitungan.
  Rate limit in-memory per instance function: cukup sebagai lapisan
  pertama, tambahkan WAF/Upstash saat merge bila trafik menuntut
  (instance paralel masing-masing punya hitungan sendiri).
- Logout memakai `scope=local`: hanya sesi web ini yang dicabut. Default
  Supabase `scope=global` akan mencabut semua sesi user (HP dan TV yang
  baru dipairing ikut mati).
- Penolakan tegas Auth (401/403 dari `getUser()`) dibedakan dari gangguan
  upstream (5xx/network/timeout/respons cacat): gangguan menjawab
  `503 unavailable` dan cookie sesi **tidak** dihapus, karena sesi user
  mungkin masih sah. Login juga begitu: gangguan upstream 503, kredensial
  salah tetap 401 generik.
- Prefill `?code=` dari QR hanya mengisi kolom lalu membersihkan URL
  (`replaceState`); mengubah kode membatalkan tampilan approve, jadi nama
  perangkat yang dilihat selalu milik kode yang disetujui. Info/approve
  terikat snapshot kode saat request dimulai: respons info yang basi
  (kode berubah selama request) diabaikan, approve hanya mengirim
  snapshot yang nama perangkatnya sudah dilihat, dan semua tombol
  nonaktif selama request berjalan.
- Nama perangkat disanitasi dari karakter kontrol, bidi control, dan
  zero-width sebelum tampil, supaya nama TV tidak bisa menyamarkan diri
  saat user memutuskan approve. Format kode UI dan server konsisten:
  alfabet 8 karakter tanpa I/O/0/1, bentuk berkelompok (`ABCD-2345`,
  `ABCD 2345`) diterima dan dinormalisasi sama di kedua sisi.
- Nol log buatan sendiri: kode, token, email, password tidak dicatat.
  Catatan jujur: URL `/pair?code=...` dari QR bisa terekam log platform
  sebelum halaman membersihkannya; kode sekali-pakai + TTL 5 menit +
  approve eksplisit adalah mitigasinya.

## Env (nama saja, tanpa nilai)

Hanya nama publik Supabase:

- `NEXT_PUBLIC_SUPABASE_URL` — URL proyek Supabase owner
  (`https://<ref>.supabase.co`).
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` — publishable key
  (`sb_publishable_...`). Secret/service key ditolak fail-closed.

Env belum terpasang/salah bentuk → semua route pair menjawab
`503 {error:"unavailable"}` dan halaman menampilkan pesan jujur
"belum tersedia" (fail-closed, bukan sukses palsu).

## Asumsi platform dan gerbang merge (jujur, belum terverifikasi live)

- **L1 asumsi header Vercel:** rate limit per IP membaca
  `x-forwarded-for` (entri pertama) / `x-real-ip`. Itu hanya aman karena
  paket ini berjalan di belakang edge Vercel yang menimpa/menambah header
  tersebut dari koneksi nyata. Bila route ini dipindah ke proxy lain atau
  diekspos langsung, header itu bisa dipalsukan klien dan rate limit per
  IP bisa dilewati (rate limit per user/email tetap bekerja). Saat merge,
  verifikasi di deployment nyata bahwa header kiriman klien tidak lolos
  apa adanya; jangan deploy paket ini di luar Vercel tanpa meninjau ulang
  `clientIp()`.
- **L4 guard analytics saat merge:** paket ini nol analytics dan checker
  melarang pola analytics di file pair, tetapi itu tidak cukup bila root
  situs (V6 observability) memasang analytics global lewat layout/script
  bersama. Saat merge wajib: kecualikan `/pair`, `/pair/en`, dan
  `/api/pair/*` dari analytics/speed-insights root, lalu verifikasi HTML
  `/pair` live tidak memuat skrip analytics apa pun. Alasannya bukan
  sekadar privasi umum: URL prefill `/pair?code=...` bisa terekam sebagai
  pageview sebelum halaman membersihkannya. CSP `script-src 'self'` di
  halaman pair adalah lapisan kedua, bukan pengganti pengecualian ini.
- **M2 captcha:** login web memakai password grant tanpa token captcha.
  Bila proteksi captcha Supabase Auth (Turnstile/hCaptcha) diaktifkan di
  dashboard, login web ini akan ditolak Auth dan pairing web tidak bisa
  dipakai sampai integrasi captcha ditambahkan (site key publik + token
  dari widget diteruskan server). Gerbang merge: cek pengaturan captcha
  proyek owner sebelum live; jangan mematikan captcha hanya supaya login
  ini jalan tanpa keputusan owner — permukaan login publik tanpa captcha
  adalah permukaan credential stuffing (rate limit per IP/email adalah
  mitigasi parsial, bukan pengganti captcha/WAF).
- **M2 MFA/aal:** password grant menghasilkan sesi `aal1`. Akun dengan
  MFA terdaftar mungkin ditolak Edge Function `pair-tv`/policy yang
  menuntut `aal2`, dan paket ini belum punya step-up TOTP. Gerbang merge:
  verifikasi kebutuhan aal di `pair-tv` dan uji akun MFA sungguhan sebelum
  live. Bila `aal2` dituntut, pairing web untuk akun MFA harus gagal
  jujur (pesan jelas) atau step-up dibangun — jangan melonggarkan
  tuntutan aal di `pair-tv` demi paket web ini.

## Langkah merge ke situs (saat branch situs merge)

1. Salin `pair/` ke root situs (jadi `/pair/`, `/pair/en/`) dan
   `api/pair/` ke `api/pair/` root situs.
2. Gabungkan `headers` dari `headers.vercel.json` ke `vercel.json` root.
3. Pasang dua env publik di atas di Vercel (Production; Preview memakai
   proyek Supabase yang sama — sadari sesi/data uji tercampur produksi).
4. Jalankan `python3 check_pair_tv.py`,
   `python3 -m unittest discover -s tests`, dan bila node ada
   `node tests/test_pair.mjs` + `node tests/test_pair_ui.mjs`.
   Kecualikan rute pair dari analytics root situs (lihat L4 di atas) dan
   selesaikan gerbang captcha/aal (M2) sebelum live.
5. Sesudah tersalin, kecualikan paket ini dari root deploy bila root
   deploy adalah root repo, supaya checker/test/README tidak ikut
   terpublikasi — tambahkan ke `.vercelignore` root deploy:
   `vercel/pair-tv/`. Jangan kecualikan sebelum langkah 1–2 selesai.
6. Audit ulang Edge Function `pair-tv` sebelum live (permukaan web
   menaikkan eksposurnya; `verify_jwt=false`, pertahanan di dalam fungsi),
   lalu verifikasi live: pairing TV sungguhan dari web, kode
   salah/kedaluwarsa ditolak generik, prefill tidak menyetujui apa pun,
   rate limit 429 terbukti.

## Di luar lingkup (gerbang owner)

- B2 tv-connect tracker (AniList/MAL/Simkl) **tidak ikut** paket ini.
  Secret tracker tetap hanya di Edge Function Supabase, bukan Vercel.
- Skema/policy `tv_pairings` tidak berubah; web tidak pernah
  insert/select tabel itu langsung.
- Belum deploy dan belum merge situs: paket ini baru kode + test.
  Pairing TV sungguhan dari web belum terverifikasi live.
