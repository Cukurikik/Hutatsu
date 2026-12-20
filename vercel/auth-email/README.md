# Reset Password + Konfirmasi Email Hutatsu (Vercel V2)

Paket **belum terintegrasi**: situs `site/` sudah ada di branch utama,
tetapi paket ini belum tersalin ke root situs (rute-nya belum disajikan
`site/`; inventaris: `docs/BACKEND-CONTRACT.md` §3). Paket ini tinggal di `vercel/auth-email/` dan tidak membuat/mengubah
file root situs. Nol dependensi (HTML/CSS/JS vanilla + Vercel Function Node
stdlib, REST Supabase Auth langsung), nol skrip pihak ketiga, nol
analytics, dan nol storage browser di rute auth.

**Status jujur: belum live, belum deploy, env belum dipasang di Vercel,
SMTP kustom belum ada, template email belum diganti, konfigurasi Supabase
belum diubah, dan aplikasi belum di-patch.** Paket ini baru kode + test +
runbook, siap merge/deploy sesudah gerbang owner di bawah. Jangan flip
`mailer_autoconfirm=false` sebelum seluruh urutan cutover selesai.

Isi:

- `auth/forgot-password/` (id) + `en/`: form minta tautan reset +
  kirim ulang konfirmasi, respons generik anti-enumerasi.
- `auth/confirm/` (id) + `en/`: interstitial anti-prefetch. GET halaman
  ini tidak memverifikasi apa pun; token dibersihkan dari URL seketika
  (`history.replaceState`, hanya hidup di memori halaman), verifikasi
  hanya POST dari klik tombol eksplisit.
- `auth/update-password/` (id) + `en/`: buat kata sandi baru dengan sesi
  recovery cookie httpOnly umur pendek.
- `auth/confirmed/`, `auth/reset-complete/` (id + `en/`): halaman sukses
  statis tanpa JS; arahkan masuk lagi di aplikasi, nol sesi web tertinggal.
- `auth/auth.js`, `auth/auth.css`: aset same-origin halaman auth.
- `api/auth/{forgot,resend,confirm,update-password}.js` + `_lib.js`:
  server route. `forgot` → `POST /auth/v1/recover`, `resend` →
  `POST /auth/v1/resend` (`type=signup`), `confirm` →
  `POST /auth/v1/verify` (`{type, token_hash}`), `update-password` →
  `getUser()` server-side lalu `PUT /auth/v1/user`, cabut sesi lain
  (`logout?scope=others`, fallback `scope=global`), sign-out lokal
  (`scope=local`), hapus cookie.
- `templates/confirm-signup.html`, `templates/recovery.html`: template
  email Supabase pola `token_hash` (`type=email` / `type=recovery`).
- `headers.vercel.json`: snippet header untuk digabung ke `vercel.json`
  root situs saat merge (`no-store`, `no-referrer`, `nosniff`,
  `frame-ancestors 'none'`, CSP ketat). `frame-ancestors` hanya bekerja
  lewat header HTTP.
- `check_auth_email.py` + `tests/`: checker stdlib, test mutasi negatif,
  probe perilaku server node (`tests/test_auth_email.mjs`), dan probe
  perilaku UI confirm/forgot/update (`tests/test_auth_ui.mjs`).

## Desain dan keamanan (ringkas)

- **Alur `token_hash` + verifyOtp server-side, bukan PKCE `?code=`**
  (terikat `code_verifier` browser peminta; reset diminta dari aplikasi,
  email dibuka di browser lain) **dan bukan implicit fragment**
  (`#access_token=...`). Template menautkan
  `{{ .SiteURL }}/auth/confirm?token_hash={{ .TokenHash }}&type=recovery`
  (atau `type=email`); server memverifikasi lewat REST.
- **Anti-prefetch scanner email:** scanner keamanan (Safe Links dsb.)
  mengklik tautan otomatis; GET interstitial tidak mengonsumsi token
  sekali-pakai. Verifikasi hanya POST same-origin dari tombol. Sesudah
  sukses browser diarahkan ke URL bersih tanpa token. Konsekuensi jujur:
  memuat ulang halaman confirm sesudah URL dibersihkan menghilangkan
  token dari memori — halaman memperingatkan dan menawarkan minta tautan
  baru.
- **Type allowlist ketat** hanya `recovery` + `email`; format `token_hash`
  charset + cap ketat, prefix `pkce_` ditolak. **Parameter `next`/
  `redirect` dari URL/body tidak dibaca sama sekali**; tujuan dipetakan
  tetap per type (+ bahasa allowlist id/en), dan UI memvalidasi tujuan
  server terhadap allowlist path lokal. Tidak ada open-redirect.
- **Error generik identik:** token salah/kedaluwarsa/sudah dipakai/type
  salah/format salah/gangguan upstream pada confirm = `400
  confirm_failed` yang sama persis, dengan jalan minta tautan baru.
- **Forgot/resend anti-enumerasi:** jawaban `200 {ok:true}` yang sama ada/
  tidak ada akun, bentuk email tidak valid, batas kirim Auth, maupun
  kegagalan SMTP upstream. Membedakan kegagalan kirim hanya untuk akun
  nyata adalah oracle keberadaan akun, jadi hasil upstream sengaja tidak
  dibedakan; wording UI kondisional ("jika email terdaftar…") supaya
  tetap jujur. **Padding timing:** semua jalur generik itu — termasuk
  format email tidak valid dan `400 captcha_required` — dipadding ke
  lantai 750 ms (`MAIL_MIN_RESPONSE_MS`) supaya upstream instan vs lambat
  tidak menjadi timing oracle keberadaan akun. Sisa risiko jujur: bila
  SMTP/Auth upstream untuk akun nyata lebih lambat dari lantai 750 ms,
  selisih waktu di atas lantai masih bisa teramati; naikkan lantai atau
  tambah WAF bila pengukuran live menunjukkan sebaran SMTP melewatinya.
  Cek keberadaan/panjang token captcha berjalan **sebelum** rate limit
  per email, jadi permintaan tanpa token tidak membakar bucket email
  korban. Rate limit per IP (20/15 menit) + per email ter-hash
  SHA-256 (5/jam, bucket bersama forgot+resend; email mentah tidak masuk
  bucket/log) → `429`. Origin same-host + `Sec-Fetch-Site`, content-type
  JSON ketat, body cap (mail 8 KiB, confirm/update 4 KiB → `413`), method
  selain POST → `405`.
- **Captcha seam fail-closed:** bila env publik
  `NEXT_PUBLIC_TURNSTILE_SITE_KEY` terpasang, token captcha wajib ada di
  body dan diteruskan ke Auth sebagai `gotrue_meta_security.captcha_token`;
  tanpa token → `400 captcha_required`. Widget captcha **belum dipasang**
  (skrip pihak ketiga di rute auth dilarang paket ini), jadi **jangan
  pasang sitekey itu** sampai integrasi widget diputuskan saat merge
  (termasuk pengecualian CSP sempit untuk domain captcha). Gerbang
  sebelum live: cek pengaturan captcha Supabase Auth proyek owner. Bila
  captcha Auth aktif, forgot/resend dari web akan ditolak Auth sampai
  widget terpasang — jangan mematikan captcha Auth hanya supaya form ini
  jalan tanpa keputusan owner; permukaan form email publik tanpa captcha
  adalah permukaan email-bombing (rate limit adalah mitigasi parsial,
  bukan pengganti captcha/WAF).
- **Sesi recovery:** access token hanya cookie `__Host-hutatsu_recovery`
  `HttpOnly; Secure; SameSite=Lax; Path=/`, maks 15 menit; refresh token
  tidak disimpan dan tidak pernah sampai ke JS browser. Update password
  memvalidasi `getUser()` server-side sebelum `PUT /auth/v1/user`
  (penolakan tegas 401/403 dibedakan dari gangguan upstream 503 yang
  mempertahankan cookie, pola V3). Kebijakan kata sandi minimal 8
  karakter samakan aplikasi, maks 256; samakan juga minimum di Auth
  config Supabase saat cutover. Sesudah sukses: cabut sesi lain
  `scope=others` (fallback fail-safe `scope=global` bila others gagal),
  lalu sign-out lokal `scope=local` + hapus cookie. Kata sandi tidak
  pernah masuk log/respons. **Revoke parsial jujur:** bila `scope=others`
  dan fallback `scope=global` sama-sama gagal, respons tetap `200` (kata
  sandi sudah berubah) dengan `sessions_revoked:false`; UI
  memperingatkan di halaman update dan **tidak** auto-redirect ke
  halaman yang mengklaim sesi tercabut. Caveat access token: pencabutan
  sesi mencabut refresh token, tetapi access token perangkat lain yang
  sudah terbit masih mungkin sah hingga 1 jam (umur access token Auth)
  sesudah reset — jangan janjikan perangkat lain terputus seketika.
- **Konfirmasi email tidak meninggalkan sesi web:** sesudah verify,
  sesi hasil verify langsung di-logout `scope=local`, cookie tidak pernah
  dipasang, refresh token dibuang, lalu arahkan masuk di aplikasi.
  Cookie web memang tidak berpindah ke aplikasi; jangan janjikan sesi
  aplikasi otomatis.
- **Nol log buatan sendiri:** token, email, kata sandi tidak dicatat.
  Catatan jujur: URL `/auth/confirm?token_hash=...` bisa terekam log
  platform sebelum halaman membersihkannya; mitigasinya token
  sekali-pakai + kedaluwarsa pendek (set Email OTP expiration ≤3600
  detik di Auth config) + interstitial POST + `no-referrer` + nol skrip
  pihak ketiga. Sesudah POST token sudah mati sehingga sisa di log tidak
  bisa dipakai ulang.
- Rate limit in-memory per instance function: lapisan pertama saja.
  Tambahkan WAF/Upstash saat merge bila trafik menuntut (instance paralel
  masing-masing punya hitungan sendiri). Asumsi header platform sama
  dengan V3: `x-forwarded-for`/`x-real-ip` hanya dipercaya di belakang
  edge Vercel; verifikasi di deployment nyata bahwa header kiriman klien
  tidak lolos apa adanya, dan jangan deploy route ini di luar Vercel
  tanpa meninjau ulang `clientIp()`.

## Env (nama saja, tanpa nilai)

Hanya nama publik:

- `NEXT_PUBLIC_SUPABASE_URL` — URL proyek Supabase owner
  (`https://<ref>.supabase.co`).
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` — publishable key
  (`sb_publishable_...`). Secret/service-role key ditolak fail-closed.
- `NEXT_PUBLIC_TURNSTILE_SITE_KEY` — opsional, **jangan dipasang** sampai
  widget captcha terintegrasi (lihat seam captcha di atas).

Site URL env sengaja tidak dibutuhkan: tujuan redirect adalah path
relatif tetap, dan Host/forwarded-host tidak dipercaya untuk redirect
sensitif. Env belum terpasang/salah bentuk → semua route auth menjawab
`503 {error:"unavailable"}` (fail-closed, bukan sukses palsu). Nol
secret/service-role/password SMTP di paket ini; kredensial SMTP hanya
masuk konfigurasi Auth Supabase lewat jalur aman, tidak pernah ke
repo/chat/log.

## Prasyarat owner (gerbang sebelum cutover)

1. **Domain pengirim milik owner — wajib.** `hutatsu.vercel.app` adalah
   subdomain Vercel; owner tidak mengendalikan DNS-nya, jadi SPF/DKIM/
   DMARC tidak bisa dipasang di sana. Perlu domain/subdomain yang DNS-nya
   dipegang owner (mis. subdomain khusus `mail.<domain-owner>` agar
   reputasi email auth terpisah). SMTP bawaan Supabase hanya mengirim ke
   anggota tim org, dibatasi sangat ketat, dan dinyatakan tidak untuk
   produksi; tanpa SMTP kustom reset/konfirmasi publik tidak layak dan
   `rate_limit_email_sent` tidak bisa dinaikkan.
2. **Provider SMTP selain Resend — Resend ditolak owner (15 Des), tidak
   diusulkan lagi di sini.** Kandidat untuk dievaluasi saat eksekusi
   (kuota/harga free tier berubah; verifikasi ulang sebelum memilih):
   Brevo, AWS SES, Postmark, SendGrid, ZeptoMail, Mailgun, SMTP2GO.
   Kriteria: SMTP standar, DKIM custom domain, **click tracking bisa
   dimatikan** (tautan yang ditulis ulang tracking merusak token auth),
   webhook bounce/complaint, region dekat Singapura bila ada. SMTP
   cPanel mail owner yang sudah ada paling jauh untuk uji owner-only
   sementara, bukan produksi (reputasi IP shared hosting, batas kirim,
   password mailbox menjadi kredensial auth kritis).
3. **SPF + DKIM + DMARC** di domain pengirim: SPF mencakup provider,
   DKIM custom domain terverifikasi, DMARC mulai `p=none` lalu naikkan
   sesudah laporan bersih. Domain baru tanpa reputasi bisa masuk spam di
   awal; subdomain khusus + jangan kirim massal mendadak.
4. Keputusan captcha Auth (di atas) dan batas kirim awal
   `rate_limit_email_sent` (mulai 30/jam sesudah SMTP kustom, naikkan
   hanya dengan alasan).

## Urutan cutover persis (tiap langkah bisa di-rollback sendiri)

Urutan ini tidak boleh dibalik. Mematikan autoconfirm sebelum SMTP/
template/aplikasi siap = pengguna baru terkunci di luar.

1. **Deploy** halaman + route paket ini (langkah merge di bawah) ke
   domain produksi. Template masih bawaan, autoconfirm masih `true`;
   belum ada perubahan perilaku pengguna. Verifikasi halaman auth live
   `noindex`, header `no-store`/`no-referrer` hadir (`curl -I`), dan
   route menjawab fail-closed jujur sebelum env dipasang, lalu pasang dua
   env publik dan verifikasi form forgot menjawab generik.
2. **Pasang SMTP kustom** (prasyarat owner di atas) di Supabase Auth:
   host, port, user, password, alamat From di domain owner, nama
   pengirim. **Matikan click tracking** (dan open tracking bila bisa) di
   provider. Verifikasi kirim nyata ke alamat di luar tim org (Gmail +
   satu provider lain): sampai di inbox bukan spam, header SPF/DKIM/
   DMARC pass, From sesuai domain owner, tautan dalam email adalah URL
   asli bukan URL tracking. Set `rate_limit_email_sent` sadar (mulai
   30/jam). Autoconfirm masih `true`.
3. **Set `site_url` + allowlist persis.** `site_url` →
   `https://hutatsu.vercel.app` (atau domain kustom owner bila V7 sudah
   jalan; tanpa path dan **tanpa trailing slash** — template menambah
   `/auth/confirm?...`, trailing slash membuat slash ganda).
   `uri_allow_list`: **baca dan verifikasi nilai aktual** yang sedang
   terpasang di proyek owner (dashboard/Management API) sebelum mengubah,
   catat apa adanya, dan pertahankan entri yang benar-benar ada dan masih
   dipakai — **jangan menyalin daftar dari README ini membabi buta**
   (deep link lama bisa sudah berubah; menyalin daftar basi bisa
   menghapus entri hidup atau menghidupkan entri mati). Sesudah set,
   baca ulang nilai aktual dan cocokkan. Tambah **persis** tanpa wildcard:
   `https://hutatsu.vercel.app/auth/update-password/` dan
   `https://hutatsu.vercel.app/auth/confirmed/`. Dilarang wildcard
   `https://*.vercel.app/**` atau `https://**` — itu mengizinkan situs
   orang lain menerima sesi. URL preview tidak pernah masuk allowlist;
   uji email hanya di domain produksi (atau proyek staging terpisah).
   Set juga Email OTP expiration ≤3600 detik dan minimum kata sandi Auth
   config = 8 (samakan aplikasi); aktifkan leaked-password protection
   bila plan mendukung (verifikasi ketersediaan plan, jangan asumsikan).
   Periksa juga **secure password change** / reauthentication Auth: bila
   aktif, perubahan kata sandi bisa menuntut reauth (nonce) untuk sesi
   yang tidak baru; sesi recovery paket ini baru terbit dari verify,
   tetapi verifikasi di staging bahwa setting itu tidak memblokir alur
   reset ini sebelum flip — jangan mematikan secure password change
   hanya supaya alur jalan tanpa keputusan owner. Ingat caveat access
   token di atas: revoke tidak memotong access token terbit ≤1 jam.
4. **Ganti template email** Confirm signup + Reset password dengan
   `templates/confirm-signup.html` (`type=email`) dan
   `templates/recovery.html` (`type=recovery`). Simpan template lama
   untuk rollback. Periksa tidak ada sisa `{{ .ConfirmationURL }}` atau
   `{{ .RedirectTo }}`, dan `type` tidak tertukar. **Caveat template
   lain:** template bawaan Supabase untuk magiclink, email-change, dan
   invite masih pola implicit `{{ .ConfirmationURL }}` (fragment berisi
   token) dan paket ini **tidak** menanganinya (type allowlist hanya
   `recovery` + `email`). Jangan aktifkan magiclink/email-change dari
   aplikasi/web sebelum template-nya diganti pola `token_hash` dan
   allowlist type diperluas lewat ronde tersendiri; membiarkannya default
   sambil mengaktifkan fiturnya membocorkan token ke fragment URL.
5. **Uji ujung-ke-ujung** dengan akun uji (checklist verifikasi live di
   bawah), termasuk simulasi scanner dan token dipakai ulang.
   Autoconfirm masih `true` selama seluruh uji ini. **Uji konfirmasi
   pra-flip tidak sirkular:** jangan flip autoconfirm hanya untuk bisa
   menguji konfirmasi (itu membuktikan sesudah membahayakan). Buat akun
   uji **belum terkonfirmasi** tanpa flip — lewat admin API/dashboard
   Auth owner (jalur aman owner, bukan paket ini, nol secret di repo)
   atau akun lama yang memang belum terkonfirmasi — lalu uji tautan
   konfirmasi + resend (`/api/auth/resend`) ke akun itu; atau pakai
   proyek staging terpisah dengan autoconfirm `false` di sana. Konfirmasi
   terbukti bekerja **sebelum** flip produksi di langkah 7.
6. **Patch aplikasi** (ronde box tersendiri, belum dilakukan paket ini):
   `resetPasswordForEmail(email, redirectTo:
   'https://hutatsu.vercel.app/auth/update-password/')`,
   `signUp(..., emailRedirectTo:
   'https://hutatsu.vercel.app/auth/confirmed/')`, UI kirim ulang
   konfirmasi (`auth.resend(type: OtpType.signup, email: ...)`), dan
   pesan error email-belum-konfirmasi yang dibedakan dari kredensial
   salah tanpa membocorkan keberadaan akun. Catatan: dengan template
   `token_hash`, tautan email dibangun dari `site_url`, jadi
   `redirectTo`/`emailRedirectTo` adalah penanda tujuan yang harus ada
   di allowlist, bukan pembangun tautan; jangan meneruskan
   `{{ .RedirectTo }}` mentah di template (open-redirect). Web bisa jalan
   duluan untuk reset lewat form web, tetapi flip autoconfirm menunggu
   aplikasi siap.
7. **Flip paling terakhir**, sesudah langkah 1–6 lolos:
   flip `mailer_autoconfirm=false`. Akun lama yang terbuat saat
   autoconfirm sudah terkonfirmasi dan tidak terdampak; signup baru
   tidak dapat sesi sebelum klik tautan konfirmasi.

**Rollback urutan terbalik dari cutover:** bila signup macet sesudah
flip, kembalikan `mailer_autoconfirm=true` lebih dulu (tanpa deploy)
sambil diagnosis — jangan rollback template/deploy/site_url selagi
autoconfirm masih `false`, itu memperpanjang kunci pengguna baru.
Sesudah autoconfirm kembali `true`, baru bila perlu: rollback template
(pasang kembali template lama langkah 4), rollback `site_url`/allowlist
ke nilai aktual lama yang dicatat sebelum langkah 3, terakhir rollback
deploy web Vercel 1 langkah (sadari auto-assign mati sesudah rollback).
Catat semua nilai lama sebelum mengubah apa pun.

## Langkah merge ke situs (saat branch situs merge)

1. Salin `auth/` ke root situs (jadi `/auth/forgot-password/`,
   `/auth/confirm/`, `/auth/update-password/`, `/auth/confirmed/`,
   `/auth/reset-complete/` + varian `en/`) dan `api/auth/` ke
   `api/auth/` root situs.
2. Gabungkan `headers` dari `headers.vercel.json` ke `vercel.json` root.
3. Pasang dua env publik di Vercel **Production saja** — jangan pasang
   di Preview/Development. Preview tanpa env menjawab `503` fail-closed
   dan itu disengaja: env di Preview mengarahkan deployment preview ke
   proyek Supabase produksi (sesi/data uji tercampur, permukaan auth
   publik di URL preview). Email auth tidak pernah diarahkan ke URL
   preview. Jangan pasang `NEXT_PUBLIC_TURNSTILE_SITE_KEY` sebelum
   widget captcha terintegrasi.
4. Kecualikan `/auth/*` dan `/api/auth/*` dari service worker/PWA situs:
   service worker jangan meng-cache, precache, atau menyajikan halaman
   auth dari cache, dan navigation fallback PWA jangan menangkap
   `/auth/*` (halaman basi/token di cache = celah). Verifikasi sesudah
   deploy bahwa membuka `/auth/confirm` tidak dilayani service worker.
   Kecualikan juga `/auth/*` dan `/api/auth/*` dari analytics/speed-insights
   root situs (guard V6 sudah mendenylist segmen `auth`/`forgot`/
   `confirm`/`reset`/`verify`; verifikasi HTML `/auth/confirm` live
   tidak memuat skrip analytics apa pun — URL-nya membawa token).
5. Jalankan `python3 check_auth_email.py`,
   `python3 -m unittest discover -s tests`, dan bila node ada
   `node tests/test_auth_email.mjs` + `node tests/test_auth_ui.mjs`.
   Selesaikan gerbang captcha sebelum live.
6. Sesudah tersalin, kecualikan paket ini dari root deploy bila root
   deploy adalah root repo, supaya checker/test/template/README tidak
   ikut terpublikasi — tambahkan ke `.vercelignore` root deploy:
   `vercel/auth-email/`. Jangan kecualikan sebelum langkah 1–2 selesai.

## Verifikasi live (checklist cutover, belum dilakukan)

- [ ] Reset dari form web **dan** dari aplikasi → email sampai ke alamat
      non-tim → buka di browser/perangkat berbeda dari peminta →
      interstitial → klik → kata sandi baru → masuk aplikasi dengan kata
      sandi baru berhasil, kata sandi lama ditolak, sesi perangkat lama
      tercabut.
- [ ] Simulasi scanner: `GET` URL confirm saja (tanpa klik POST) → token
      masih bisa dipakai sesudahnya. Token yang sama dipakai dua kali →
      kedua ditolak generik. Token kedaluwarsa/`type` salah/`next` jahat
      (`next=https://evil.example`) → error generik, tidak ada redirect
      keluar domain.
- [ ] Signup baru sesudah flip autoconfirm: tidak ada sesi sebelum
      konfirmasi, tautan konfirmasi bekerja lintas perangkat, resend
      bekerja, login sebelum konfirmasi ditolak dengan pesan benar, akun
      lama tetap bisa login.
- [ ] Form forgot/resend untuk email terdaftar vs tidak terdaftar:
      respons dan wording identik; rate limit `429` terbukti sesudah
      permintaan beruntun.
- [ ] Header rute auth live: `no-store`, `no-referrer`, `nosniff`, CSP
      `frame-ancestors 'none'` (`curl -I`); HTML auth tanpa skrip
      pihak ketiga/analytics.
- [ ] Grep log Vercel + bundle klien: tidak ada token/kata sandi/secret;
      cookie recovery `__Host-` httpOnly dan hilang sesudah update.
- [ ] Email uji: SPF/DKIM/DMARC pass, masuk inbox, tautan asli tanpa
      click tracking, From domain owner.

## Sisa risiko / caveat yang belum tertutup paket ini

- Timing di atas lantai 750 ms bila SMTP/Auth lambat (lihat padding di
  atas); access token perangkat lain sah ≤1 jam sesudah revoke, dan
  `sessions_revoked:false` berarti refresh token pun belum tentu tercabut.
- Rate limit in-memory per instance + header IP tepercaya hanya di
  belakang edge Vercel; tanpa WAF/Upstash dan captcha widget, form email
  publik tetap permukaan email-bombing yang dimitigasi parsial.
- URL confirm membawa `token_hash` yang bisa terekam log platform
  sebelum halaman membersihkannya; token sekali-pakai + kedaluwarsa
  pendek adalah mitigasi, bukan penghapusan.
- Template magiclink/email-change/invite bawaan masih implicit dan di
  luar allowlist paket ini; jangan aktifkan fiturnya sebelum ronde
  template `token_hash` tersendiri.
- Halaman confirm yang dimuat ulang sesudah URL dibersihkan kehilangan
  token dari memori; pengguna harus minta tautan baru (disengaja,
  anti-prefetch + anti-simpan-token).

## Di luar lingkup (gerbang owner / ronde lain)

- Domain pengirim + provider SMTP: keputusan dan akun owner (di atas).
- Patch aplikasi `redirectTo`/`emailRedirectTo`/`resend`: ronde box
  tersendiri sesudah merge web (langkah cutover 6).
- Widget captcha + pengecualian CSP-nya: keputusan saat merge bila
  captcha Auth aktif.
- Belum deploy dan belum merge situs: paket ini baru kode + test +
  runbook. Reset/konfirmasi sungguhan belum terverifikasi live.
