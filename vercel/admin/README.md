# Panel Admin Owner-Only Hutatsu (Vercel V5, C1 read-only)

Paket **belum terintegrasi**: situs `site/` sudah ada di branch utama,
tetapi paket ini belum tersalin ke root situs (rute-nya belum disajikan
`site/`; inventaris: `docs/BACKEND-CONTRACT.md` §3). Paket ini tinggal di `vercel/admin/` dan tidak membuat/mengubah file
root situs. Nol dependensi (HTML/CSS/JS vanilla + Vercel Function Node
stdlib), nol skrip pihak ketiga, nol analytics, nol storage browser di
rute admin.

**C1 saja: read-only.** Mutasi C2 (ban/unban, reset untuk user, cabut
sesi, bersihkan pairing, hapus user) **tidak ikut** — itu gerbang owner
tersendiri sesudah audit log terbukti live. Tidak ada editor SQL bebas,
tidak ada impersonation/login-as-user.

Isi:

- `admin/index.html` (id) + `admin/en/index.html` (en): halaman `/admin`
  statis `noindex`, login web Supabase, verifikasi MFA TOTP, ringkasan
  agregat, pengguna/profil termasking, pairing TV tanpa secret, audit
  log terbaru. Semua data tampil via `textContent`.
- `admin/admin.js`, `admin/admin.css`: aset same-origin halaman admin.
- `api/admin/{login,mfa,logout,session,overview,users,pairings,audit}.js`
  + `_lib.js`: server route. Login diproksi server; access token hanya
  di cookie `__Host-hutatsu_admin` httpOnly+Secure+SameSite=Strict maks
  1 jam, refresh token tidak disimpan, token tak pernah ke JS browser.
  Logout `scope=local` (sesi HP/TV owner tidak ikut tercabut),
  rate-limit 20/IP/5 menit dan tercatat audit `logout`. Client
  membersihkan password/kode MFA/email + DOM data sesudah logout,
  gagal login/MFA, dan tahap bukan-ready.
- `sql/20261218_admin_users_audit.sql`: migrasi `admin_users` +
  `admin_audit_log` + RLS. **Belum diterapkan live** (gerbang cutover
  di bawah); sebelum diterapkan panel fail-closed 503.
- `headers.vercel.json`: snippet header untuk digabung ke `vercel.json`
  root situs saat merge (`no-store`, `no-referrer`, `frame-ancestors
  'none'`, CSP ketat).
- `check_admin.py` + `tests/`: checker stdlib (allowlist file persis
  — file ekstra gagal, `__pycache__` hanya pyc nama persis
  `tests/__pycache__/test_checker_mutations.cpython-312.pyc` dan
  byte-nya dipindai pola secret termasuk pandangan UTF-16 dan
  sesudah NUL dibuang, isi route delegasi persis, JS dinormalisasi
  dulu — komentar dibuang, escape unicode/hex di identifier+string
  di-decode, kurung/spasi diratakan, bracket string/template
  menjadi dot dan `?.` dilipat menjadi dot, konkatenasi string
  dilipat — lalu env di luar allowlist persis
  termasuk bentuk kurung/bracket tak cocok, alias/spread/
  destructure env, Object/JSON/Reflect atas env bentuk apa pun,
  eval/Function telanjang, setTimeout alias/string, Reflect
  properti string, atob/fromCharCode untuk nama properti, sink DOM,
  dan computed member access bracket selain literal tunggal atau
  variabel allowlist pada konteks persisnya (`item[key]`, `}[lang]`)
  — nama dinamis dari join/reverse/replace/regex `.source`/
  `Buffer.from`/`TextDecoder` dan `Object.defineProperty` bernama
  dinamis terlarang, sedangkan join/replace sah non-member tetap
  boleh — semua terlarang; `Buffer` hanya decode JWT persis satu
  konteks di `_lib.js` (body dibaca tanpa Buffer), `TextDecoder`/
  `.reverse()`, `indexedDB`/`caches`/`cookieStore`/`sendBeacon`/
  `EventSource`/`Worker`/`WebSocket`, `serviceWorker`/`navigator`/
  `storage`/`getDirectory` (OPFS)/`BroadcastChannel`/
  `WebTransport`/`RTCPeerConnection`/worklet/`XMLHttpRequest`/
  `WebAssembly`/`Proxy`/`btoa`, dan
  `__defineGetter__`/`__defineSetter__`/`__lookupGetter__`/
  `__lookupSetter__` terlarang; CSS `@import`/`url()` terlarang
  bentuk escape/komentar/kapital apa pun; pandangan terlipat juga
  dipindai pola URL eksternal (userinfo, backslash, protocol-
  relative tanpa TLD/IP), analytics (termasuk mixpanel/posthog/
  segment/amplitude),
  cookie/script-src; satu daftar pola
  secret bersama checker dan runtime, HTML allowlist tag/atribut/
  type input-button (src hanya script sendiri, meta tiap jenis
  tepat satu) — svg/meta-refresh/iframe srcdoc/URI javascript/
  base/object/embed terlarang, tag script persis satu yang
  diizinkan, statement SQL allowlist persis utuh,
  CSP header utuh persis, README/tests dipindai pola secret dengan
  fixture test persis bukan prefix), test mutasi negatif untuk tiap
  invarian itu, probe perilaku server node (`tests/test_admin.mjs`).

## Gate berlapis (fail-closed, urutan wajib)

1. Rate limit IP **sebelum** panggilan upstream (data 60/IP + 30/user,
   login 20/IP + 10/email-ter-hash, MFA 20/IP + 10/user, session 60/IP,
   logout 20/IP, semua per 5 menit) → 429. Eviction bucket hanya yang
   kedaluwarsa/tidak terkunci — bucket yang sedang 429 tidak ter-reset
   oleh banjir bucket baru; cap keras 10.000 bucket penuh terkunci =
   kunci baru fail-closed 429. **In-memory per instance dan tidak
   terdistribusi**: ini lapisan pertama saja, rate-limit
   terdistribusi/WAF tetap gerbang cutover sebelum live (belum ada di
   paket ini, jangan diklaim selesai).
2. `getUser()` server-side ke `/auth/v1/user` memvalidasi token cookie.
   Penolakan tegas 401/403 dibedakan dari gangguan upstream: gangguan
   menjawab 503 dan cookie **tidak** dihapus.
3. **MFA wajib:** klaim `aal` JWT yang sudah tervalidasi `getUser()`
   harus `aal2` **dan** user punya faktor TOTP terverifikasi. Sesi
   password-saja (`aal1`) ditolak 403 di server. Step-up MFA lewat
   `POST /api/admin/mfa` (challenge+verify Auth); token hasil wajib
   benar-benar `aal2` sebelum cookie diganti. Panel ini **tidak**
   menyediakan enroll MFA — owner enroll dulu lewat aplikasi/Dashboard.
4. **Allowlist UUID** `admin_users` dibaca memakai **JWT user sendiri**
   (publishable key + Bearer user; RLS select-baris-sendiri + policy
   restrictive `aal2`). Bukan email, bukan `user_metadata`.
   Pencabutan baris berlaku request berikutnya.
5. **Baru sesudah lolos** secret key dipakai membaca data. Secret key
   server-only env `SUPABASE_SECRET_KEY`, Production saja, bertipe
   Secret/Sensitive di Vercel, **tidak dipasang di Preview** — absen
   atau salah bentuk (termasuk legacy service-role JWT, whitespace/
   karakter kontrol C0/C1/bidi/zero-width di nama env, nilai publik,
   URL, dan kedua kunci, spasi apa pun di nilai publik, atau nama/
   nilai berbentuk secret pada `NEXT_PUBLIC_*` mana pun sesudah
   normalisasi NFKD sebelum strip Mn/Me/Cf + buang spasi/
   invisible luas (fullwidth, huruf precomposed beraksen satu
   codepoint, spasi di tengah token, FFF0-FFF8, tag
   E0001/E0020-E007F, variation selector astral E0100-E01EF, dan
   semua Mn/Me/Cf tidak menyamarkan; nama publik menyamar
   fullwidth/precomposed/spasi/invisible ditolak) — nilai pola
   bersama checker+runtime case-insensitive
   (antara lain SK_LIVE/sk_test, rk_live, sbp_, whsec_, AKIA/ASIA,
   JWT dua segmen, GOCSPX-, npm_, pypi-, webhook Slack/Discord,
   token Discord/Telegram, shpat_, dop_v1_, lin_api_, ntn_, hvs.,
   xapp-, glrt-, re_, sq0atp-, AGE-SECRET-KEY-, Twilio SK+32hex,
   Notion secret_, AccountKey=, api_key=/apikey=/apiKey=, Basic
   base64, blok PGP, URL berkredensial skema apa pun termasuk
   0-1 slash, user/password kosong, dan backslash, Bearer, AIza,
   xai-, hf_, glpat-, SG., ya29.)
   dan nama mengandung antara lain KEY (kecuali akhiran persis _PUBLISHABLE_KEY), DSN, WEBHOOK,
   SIGNING, JWT, SESSION, BEARER, PWD/PASS, CERT, SALT, SEED,
   SERVICE, ACCESS, ADMIN, CONNECTION, DB_URL, BOT, MASTER ikut
   ditolak; publishable key hanya sah persis di nama persisnya) →
   semua route admin 503. Kode juga
   fail-closed kecuali `VERCEL_ENV=production`: Preview/development/
   nilai lain mati walau secret terpasang. Satu-satunya pengecualian
   probe lokal/test eksplisit `HUTATSU_ADMIN_ALLOW_NONPROD=1` saat
   `VERCEL_ENV` absen/`development`/`test` — flag itu tidak membuka
   Preview dan jangan dipasang di Vercel.
   Satu-satunya pemakaian secret sesudah keputusan gate adalah insert
   audit log (termasuk `denied`): keputusan otorisasi tidak pernah
   memakai secret, dan data tidak pernah dibaca untuk request ditolak.

Anti-CSRF: POST wajib `Origin` same-host + `Sec-Fetch-Site`
same-origin/same-site; GET data menolak `Sec-Fetch-Site` lintas situs.
Cookie `SameSite=Strict` lapisan kedua.

## Data read-only termasking

- Ringkasan: hitungan profil, watch room, pairing per status
  (pending/approved/consumed), admin allowlist, baris audit.
- Pengguna: ID sebagian, email sebagian (`p***@e***.id`), tanggal
  dibuat/login terakhir, status konfirmasi/ban sebagai boolean.
  `user_metadata`, token, password tidak pernah diteruskan.
- Profil: ID sebagian, nama sebagian (`B***`), tanggal dibuat.
  `avatar_path` tidak dikembalikan.
- Pairing: kolom eksplisit `id,status,device_name,app_user_id,
  created_at,expires_at` — `code` dan kolom secret pairing tidak
  pernah di-select; `app_user_id` termasking, nama perangkat
  tersanitasi bidi/zero-width.
- Audit: 25 baris terbaru, aktor termasking, `ip_hash` dipotong.
- Pagination `?page=1..1000`, 25 baris/halaman, tanpa ekspor massal.
  Dilarang `select *` (checker menjaga).

## Audit log

`admin_audit_log` insert-only (RLS aktif, nol grant klien; server hanya
insert+select, update/delete/truncate dicabut dari `service_role`).
Dicatat: `login`, `mfa_verify`, `logout`, tiap pembacaan data
(`overview/users/pairings/audit_read`), dan `denied` (login gagal,
MFA gagal, aal1, bukan allowlist). Audit `denied` tanpa aktor
terotentikasi (login gagal, logout token tidak valid) dibatasi bucket
terpisah lebih ketat 5/5 menit/IP, dan `denied` terautentikasi (MFA
gagal, aal1, bukan allowlist) dibatasi bucket ketat 5/5 menit per
user dan per IP, agar banjir tidak membanjiri audit log; respons
penolakan tidak berubah saat bucket itu penuh. Tanpa token/password/IP mentah —
IP di-HMAC-SHA256 memakai secret key (tidak bisa di-brute-force dari
ruang IPv4; rotasi secret mengubah hash, itu wajar), user-agent
ringkas tersanitasi maks 160 karakter, tanpa body request mentah.
**Gagal menulis audit untuk pembacaan data = 503, data tidak keluar.**

## Env (nama saja, tanpa nilai)

- `NEXT_PUBLIC_SUPABASE_URL` — URL proyek Supabase owner
  (`https://<ref>.supabase.co`, tanpa port eksplisit).
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` — publishable key
  (`sb_publishable_...`). Secret/service key di nama ini ditolak.
- `SUPABASE_SECRET_KEY` — **secret, server-only, Production saja**,
  tandai Secret/Sensitive di Vercel. Jangan pasang di Preview:
  preview memakai proyek Supabase produksi yang sama, dan admin harus
  mati fail-closed di sana.
- `VERCEL_ENV` — diisi platform Vercel; admin hanya hidup saat
  `VERCEL_ENV=production` (lihat gate di atas).
- `HUTATSU_ADMIN_ALLOW_NONPROD=1` — hanya probe lokal/test, jangan
  dipasang di Vercel; tidak membuka Preview.

Env hilang/salah bentuk → 503 generik dan halaman menampilkan pesan
jujur "belum tersedia".

## Gerbang cutover (belum dilakukan, urutan wajib)

1. Owner enroll MFA TOTP di akun owner; buktikan login menghasilkan
   sesi `aal2` (aplikasi/Dashboard). Tanpa faktor terverifikasi panel
   menolak semua orang, termasuk owner — itu disengaja.
2. Terapkan `sql/20261218_admin_users_audit.sql` manual (SQL editor /
   migration), lalu isi `admin_users` dengan UUID owner (contoh di
   file SQL). Jangan terapkan dari paket ini secara otomatis.
3. Pasang env publik + `SUPABASE_SECRET_KEY` (Production saja, Secret)
   di Vercel. Siapkan prosedur rotasi secret terjadwal + darurat
   sebelum live: kebocoran secret = kendali penuh data (melewati RLS),
   panel ini satu-satunya konsumennya.
4. Verifikasi live: akun non-admin → 403 + tercatat `denied`; owner
   `aal1` → ditolak; sesudah TOTP `aal2` → masuk; cabut baris
   allowlist → request berikutnya langsung ditolak; Preview → 503
   (termasuk bila flag probe ikut terpasang); WAF/rate-limit
   terdistribusi terpasang dan terbukti membatasi lintas instance;
   bundle/respons/log tanpa secret key dan tanpa kolom secret pairing;
   email termasking di daftar.
5. Cek pengaturan captcha Supabase Auth sebelum live (login password
   grant tanpa token captcha akan ditolak Auth bila captcha aktif;
   jangan matikan captcha demi panel ini tanpa keputusan owner).

## Asumsi platform dan gerbang merge (jujur, belum terverifikasi live)

- **Header IP Vercel:** rate limit + `ip_hash` mendahulukan
  `x-vercel-forwarded-for` (diisi edge Vercel), lalu `x-real-ip`, baru
  `x-forwarded-for`; nilai bukan-IP diabaikan. Hanya aman di belakang
  edge Vercel. Verifikasi di deployment nyata; jangan deploy di luar
  Vercel tanpa meninjau ulang `clientIp()`.
- **Rate limit belum terdistribusi:** bucket in-memory per instance
  serverless, jadi batas efektif bisa lebih longgar lintas instance
  dan reset saat instance berganti. Pasang WAF/rate-limit
  terdistribusi (mis. aturan WAF Vercel/Upstash) sebagai gerbang
  cutover sebelum panel live; paket ini belum menyediakannya.
- **Analytics root wajib mengecualikan** `/admin`, `/admin/en`,
  `/api/admin/*` saat merge situs (V6), lalu verifikasi HTML live
  tanpa skrip analytics. CSP `script-src 'self'` lapisan kedua.
- Service worker/PWA root tidak boleh meng-cache rute admin/API-nya.
- Sesi owner dicuri = panel terbuka sampai sesi dicabut/cookie
  kedaluwarsa (maks 1 jam, refresh tidak disimpan). Dashboard Supabase
  tetap jalan keluar darurat; panel tidak menggantikannya untuk operasi
  destruktif tingkat proyek.

## Langkah merge ke situs (saat branch situs merge)

1. Salin `admin/` ke root situs (jadi `/admin/`, `/admin/en/`) dan
   `api/admin/` ke `api/admin/` root situs. File `sql/` tidak ikut
   deploy.
2. Gabungkan `headers` dari `headers.vercel.json` ke `vercel.json` root.
3. Jalankan `python3 check_admin.py`,
   `python3 -m unittest discover -s tests`, dan bila node ada
   `node tests/test_admin.mjs`. Selesaikan gerbang cutover di atas.
4. Sesudah tersalin, kecualikan paket ini dari root deploy bila root
   deploy adalah root repo — tambahkan ke `.vercelignore` root deploy:
   `vercel/admin/`. Jangan kecualikan sebelum langkah 1–2 selesai.

## Di luar lingkup (gerbang owner)

- C2 mutasi satu-satu dengan alasan wajib: belum dibangun.
- Enroll/reset MFA dari panel: tidak ada.
- Belum deploy, belum merge situs, SQL belum diterapkan, env belum
  dipasang: paket ini baru kode + test. Panel sungguhan belum
  terverifikasi live.
