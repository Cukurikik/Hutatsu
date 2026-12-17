# Runbook DNS / WAF / Turnstile — BELUM DITERAPKAN (Cloudflare C7)

Status per 18 Des 2026: **BELUM DITERAPKAN, dan belum bisa diterapkan.**
Dokumen ini adalah konfigurasi siap pakai untuk hari ketika Hutatsu punya
zona Cloudflare sendiri. Tidak ada satu pun rule, widget, token, atau secret
yang dibuat dari dokumen ini.

## Kenapa belum bisa

- Akun Cloudflare terhubung (milik owner) terverifikasi punya **0 zona**.
  DNS, WAF, rate-limit, dan Turnstile yang menempel ke hostname hanya bekerja
  pada zona di akun yang sama.
- `skom.id` berada di akun Cloudflare lain. **Jangan disentuh** dari akun ini:
  jangan buat record, jangan ubah NS, jangan pasang rule atas nama zona itu.
- Situs utama `hutatsu.vercel.app` berada di zona `vercel.app` milik Vercel.
  WAF/Turnstile Cloudflare **tidak melindungi** hostname itu, apa pun yang
  dipasang di akun owner. Perlindungan untuk situs utama hanya bisa datang
  dari Vercel sendiri atau dari domain sendiri yang diarahkan ke sana.
- Cermin Pages (`cloudflare/pages-landing/`) berjalan di `*.pages.dev`
  tanpa zona; header keamanannya datang dari `_headers`, bukan WAF.

## Prasyarat sebelum menerapkan apa pun

1. Owner menyediakan domain sendiri dan menambahkan zonanya ke akun
   Cloudflare terhubung (atau memberi akses akun pemilik zona yang ada).
2. Domain itu diarahkan: situs utama tetap di Vercel (custom domain di
   proyek Vercel) atau cermin Pages naik kelas jadi situs utama — keputusan
   owner, bukan asumsi runbook ini.
3. Email domain tidak boleh rusak: selama mail cPanel hidup, Email Routing
   Cloudflare **ditolak** (rencana C7); record MX/SPF/DKIM yang ada disalin
   apa adanya sebelum NS dipindah.

## DNS (contoh untuk zona sendiri)

| Nama | Tipe | Nilai | Proxy | Catatan |
|---|---|---|---|---|
| `@` | CNAME | target dari dashboard (Pages/Vercel) | Proxied | CNAME flattening menangani apex |
| `www` | CNAME | `@` | Proxied | lalu redirect www → apex (atau sebaliknya, satu saja) |
| `@` | MX/TXT | salinan persis dari penyedia mail | DNS only | jangan diubah saat migrasi |

- SSL/TLS: mode **Full (strict)**; Always Use HTTPS aktif; minimum TLS 1.2.
- HSTS hanya setelah HTTPS terbukti stabil di semua subdomain; mulai
  `max-age=86400` tanpa `includeSubDomains`, naikkan bertahap. Jangan
  preload tanpa keputusan owner — preload sulit dibatalkan.
- DNSSEC aktifkan setelah zona stabil; DS record dipasang di registrar.

## WAF — rule contoh aman (paket Free: 5 custom rule)

Terapkan berurutan, satu per satu, pantau log 24 jam sebelum rule berikutnya.
Semua contoh di bawah bersifat defensif dan tidak memblokir pengguna sah
yang dikenal:

1. **Tolak metode aneh di halaman statis**
   `(http.request.method in {"TRACE" "TRACK" "CONNECT"})` → Block.
2. **Tantang bot kosong di rute akun** (hanya bila rute akun ada di zona ini)
   `(http.request.uri.path contains "/auth/" and http.user_agent eq "")`
   → Managed Challenge.
3. **Blokir pemindaian file sensitif**
   `(http.request.uri.path contains "/.env" or http.request.uri.path contains "/.git/")`
   → Block.
4. **Tantang lonjakan dari satu ASN mencurigakan** — hanya bila ada serangan
   nyata; jangan pasang preventif berdasarkan negara (pengguna Hutatsu
   tersebar, blokir geo akan mengenai pengguna sah).

Yang **tidak** dilakukan: blokir negara, blokir VPN/Tor secara membabi buta,
"Bot Fight Mode" tanpa memantau dampaknya ke klien aplikasi (aplikasi
mengakses API, bukan halaman web — rule web tidak boleh mengenai hostname API).

## Rate limiting (paket Free: 1 rule)

Satu rule disimpan untuk permukaan paling sensitif yang ada di zona ini:

- Bila form masuk/daftar pindah ke zona ini:
  path mengandung `/auth/`, 10 request/menit per IP → Block 10 menit.
- Selama belum ada form: **jangan pasang** rate-limit ke halaman statis;
  Pages sudah menahan beban statis, dan rule yang terbuang tidak bisa dipakai
  saat benar-benar dibutuhkan.

## Turnstile — hanya untuk form masa depan

- **Belum ada widget.** Jangan buat widget/token sekarang; tidak ada form
  yang dilindunginya, dan widget yatim hanya jadi permukaan serangan.
- Saat form pertama (masuk/daftar/kontak) benar-benar dibangun di zona ini:
  1. Buat widget Turnstile khusus hostname zona tersebut, mode Managed.
  2. Sitekey boleh publik di HTML; **secret key hanya di environment
     variable** platform yang menjalankan verifikasi (Vercel/Worker secret),
     tidak pernah di repo, tidak pernah di `_headers`/`wrangler.toml` vars.
  3. Verifikasi token **di server** (`siteverify`) sebelum memproses form;
     token sekali pakai, kedaluwarsa ±5 menit; gagal verifikasi = tolak form.
  4. Sediakan jalur aksesibel: Turnstile harus lulus tanpa interaksi untuk
     pengguna sah; jangan tambahkan CAPTCHA kedua di atasnya.
- Turnstile di zona sendiri tidak melindungi form di `hutatsu.vercel.app`;
  form di sana memakai perlindungan Vercel sampai domain sendiri aktif.

## Verifikasi sesudah menerapkan (nanti)

- [ ] `dig` apex/www mengarah ke target yang benar, proxied.
- [ ] HTTPS valid, redirect http→https, HSTS sesuai tahap.
- [ ] Halaman utama, `/download/`, `/privacy/`, `/auth/` tetap 200/302 benar.
- [ ] Aplikasi Android/TV/iOS tetap bisa masuk dan sinkron (rule web tidak
      mengenai hostname API Supabase/Worker).
- [ ] Email masuk/keluar domain tetap jalan (MX/SPF/DKIM utuh).
- [ ] Log WAF 24 jam: tidak ada blokir pengguna sah.
- [ ] Rollback siap: rule bisa dimatikan satu per satu; NS lama dicatat.

## Yang tetap jujur sampai zona sendiri ada

- `hutatsu.vercel.app` tidak dilindungi WAF/Turnstile Cloudflare.
- Cermin Pages hanya mengandalkan `_headers` + `noindex`; itu cukup untuk
  halaman statis tanpa form dan tanpa data.
- Tidak ada widget, token, atau secret Turnstile/WAF yang dibuat di C7.
