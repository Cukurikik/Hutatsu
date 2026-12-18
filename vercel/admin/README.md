# Panel Admin Owner-Only Hutatsu (Vercel V5, C1 read-only)

Paket **merge-aman**: kode situs V1 masih di branch situs yang belum merge,
jadi paket ini tinggal di `vercel/admin/` dan tidak membuat/mengubah file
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
  di cookie `__Host-hutatsu_admin` httpOnly+Secure+SameSite=Lax maks
  1 jam, refresh token tidak disimpan, token tak pernah ke JS browser.
  Logout `scope=local` (sesi HP/TV owner tidak ikut tercabut).
- `sql/20261218_admin_users_audit.sql`: migrasi `admin_users` +
  `admin_audit_log` + RLS. **Belum diterapkan live** (gerbang cutover
  di bawah); sebelum diterapkan panel fail-closed 503.
- `headers.vercel.json`: snippet header untuk digabung ke `vercel.json`
  root situs saat merge (`no-store`, `no-referrer`, `frame-ancestors
  'none'`, CSP ketat).
- `check_admin.py` + `tests/`: checker stdlib, test mutasi negatif
  (gate aal2 dilepas, allowlist pakai secret, secret absen tidak
  fail-closed, kolom secret pairing di-select, email tak termasking,
  audit denied hilang, IP mentah, analytics, innerHTML, mutasi
  upstream, RLS audit dilemahkan, noindex hilang), probe perilaku
  server node (`tests/test_admin.mjs`).

## Gate berlapis (fail-closed, urutan wajib)

1. Rate limit IP **sebelum** panggilan upstream (data 60/IP + 30/user,
   login 20/IP + 10/email-ter-hash, MFA 20/IP + 10/user, session 60/IP,
   semua per 5 menit) → 429. In-memory per instance: lapisan pertama,
   tambahkan WAF/Upstash saat merge bila trafik menuntut.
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
   atau salah bentuk (termasuk legacy service-role JWT, atau secret
   menyamar di nama `NEXT_PUBLIC_*`) → semua route admin 503.
   Satu-satunya pemakaian secret sesudah keputusan gate adalah insert
   audit log (termasuk `denied`): keputusan otorisasi tidak pernah
   memakai secret, dan data tidak pernah dibaca untuk request ditolak.

Anti-CSRF: POST wajib `Origin` same-host + `Sec-Fetch-Site`
same-origin/same-site; GET data menolak `Sec-Fetch-Site` lintas situs.
Cookie `SameSite=Lax` lapisan kedua.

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
Dicatat: `login`, `mfa_verify`, tiap pembacaan data
(`overview/users/pairings/audit_read`), dan `denied` (login gagal,
MFA gagal, aal1, bukan allowlist). Tanpa token/password/IP mentah —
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
   allowlist → request berikutnya langsung ditolak; Preview → 503;
   bundle/respons/log tanpa secret key dan tanpa kolom secret pairing;
   email termasking di daftar.
5. Cek pengaturan captcha Supabase Auth sebelum live (login password
   grant tanpa token captcha akan ditolak Auth bila captcha aktif;
   jangan matikan captcha demi panel ini tanpa keputusan owner).

## Asumsi platform dan gerbang merge (jujur, belum terverifikasi live)

- **Header IP Vercel:** rate limit + `ip_hash` membaca
  `x-forwarded-for`/`x-real-ip`, hanya aman di belakang edge Vercel.
  Verifikasi di deployment nyata; jangan deploy di luar Vercel tanpa
  meninjau ulang `clientIp()`.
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
