# Pairing TV Web Hutatsu (Vercel V3)

Paket **merge-aman**: kode situs V1 masih di branch situs yang belum merge,
jadi paket ini tinggal di `vercel/pair-tv/` dan tidak membuat/mengubah file
root situs. Nol dependensi (HTML/CSS/JS vanilla + Vercel Function Node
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
  analytics di pair), dan probe perilaku node (`tests/test_pair.mjs`).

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
  (pair 10/user dan 30/IP per 5 menit; login 10/email dan 20/IP per
  5 menit) → 429. Rate limit in-memory per instance function: cukup
  sebagai lapisan pertama, tambahkan WAF/Upstash saat merge bila trafik
  menuntut (instance paralel masing-masing punya hitungan sendiri).
- Prefill `?code=` dari QR hanya mengisi kolom lalu membersihkan URL
  (`replaceState`); mengubah kode membatalkan tampilan approve, jadi nama
  perangkat yang dilihat selalu milik kode yang disetujui.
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

## Langkah merge ke situs (saat branch situs merge)

1. Salin `pair/` ke root situs (jadi `/pair/`, `/pair/en/`) dan
   `api/pair/` ke `api/pair/` root situs.
2. Gabungkan `headers` dari `headers.vercel.json` ke `vercel.json` root.
3. Pasang dua env publik di atas di Vercel (Production; Preview memakai
   proyek Supabase yang sama — sadari sesi/data uji tercampur produksi).
4. Jalankan `python3 check_pair_tv.py`,
   `python3 -m unittest discover -s tests`, dan bila node ada
   `node tests/test_pair.mjs`.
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
