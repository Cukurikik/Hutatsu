# Domain Kustom Hutatsu Web (Vercel V7)

> **DEPRECATED** (kontrak backend, `docs/BACKEND-CONTRACT.md` §3):
> owner memutuskan tetap workers.dev/pages.dev/vercel.app tanpa
> domain sendiri. Jangan dihidupkan/dikerjakan tanpa perintah baru.

Paket **belum terintegrasi**: situs `site/` sudah ada di branch utama,
tetapi paket ini belum tersalin ke root situs (inventaris:
`docs/BACKEND-CONTRACT.md` §3). Paket ini tinggal di
`vercel/custom-domain/` dan tidak membuat file root situs yang bisa
tabrakan. Isi: runbook ini, `plan.example.json` (template rencana),
`check_domain_plan.py` (validator stdlib), `redirects.vercel.json`
(snippet contoh, **bukan** `vercel.json` root), `tests/`.

Sesudah cutover selesai dan snippet (bila dipakai) tersalin ke
`vercel.json` root situs, kecualikan paket ini dari root deploy
supaya test/checker/README tidak ikut terpublikasi. Bila root deploy
adalah root repo, tambahkan ke `.vercelignore` di root deploy:

```gitignore
vercel/custom-domain/
```

## Keadaan jujur sekarang (gerbang owner)

- Situs live hanya di `https://hutatsu.vercel.app`. **Belum ada
  domain kustom terpasang**, dan paket ini tidak memasang apa pun:
  nol perubahan DNS, domain Vercel, Supabase, atau deploy.
- Domain kustom adalah **keputusan + milik owner**: domain harus
  dimiliki owner dan DNS-nya berada di akun yang owner kendalikan.
  Tanpa itu cutover tidak boleh jalan — jangan memakai domain
  orang lain, subdomain pinjaman, atau domain yang akses DNS-nya
  tidak terbukti.
- Caveat `skom.id`: domain itu ada di **akun Cloudflare lain**.
  Akun Cloudflare yang terhubung ke agen terverifikasi **0 zona**
  (cek read-only 18 Des 2026), jadi `skom.id` **tidak bisa**
  diatur dari akun terhubung ini. Bila owner memilih `skom.id`
  (atau subdomainnya), owner harus membuktikan akses DNS di akun
  Cloudflare yang benar itu dulu, dan rencana wajib
  `owner_dns_account_confirmed: true` — validator menolak
  `skom.id` tanpa pengakuan itu. Jangan mengasumsikan zona bisa
  dipindah antar-akun tanpa downtime; pemindahan zona adalah
  ronde tersendiri.
- DNS `hutatsu.vercel.app` bukan milik owner, jadi alamat itu
  tidak bisa dipakai untuk SPF/DKIM/DMARC pengirim email (V2).
  Domain kustom owner adalah prasyarat email produksi sekaligus
  wajah web permanen — satu domain menyelesaikan keduanya.

## Pilihan bentuk (putuskan sebelum DNS disentuh)

1. **Canonical apex** (`hutatsu.example`, `www` redirect ke apex)
   atau **canonical www** (apex redirect ke `www`). Satu saja yang
   melayani konten; yang lain redirect permanen 308. Apex lebih
   pendek untuk dibagikan; `www` membatasi cookie ke host itu saja
   (cookie apex terkirim ke semua subdomain). Paket auth/admin
   memakai cookie `__Host-` host-only, jadi keduanya aman —
   keputusan owner, catat di `canonical` rencana.
2. **DNS tetap di provider owner** (direkomendasikan): hanya
   record web yang ditambah, MX/TXT email tidak berpindah.
   Alternatif nameserver Vercel (`ns1.vercel-dns.com` /
   `ns2.vercel-dns.com` di registrar) mengambil alih **seluruh
   zona** — semua MX/SPF/DKIM/DMARC/subdomain lain harus disalin
   dulu dan diverifikasi, kalau tidak email mati. Validator
   mewajibkan `mx_txt_migrated_ack` untuk jalur itu. Untuk domain
   yang juga dipakai email, jangan ambil jalur nameserver.
3. **Subdomain saja** (mis. `app.<domain-owner>`) juga sah bila
   apex dipakai hal lain: satu CNAME, tanpa A apex. Rencana paket
   ini memodelkan apex+www; varian subdomain-only sesuaikan
   rencana + validator di ronde cutover, jangan dipaksakan.

## Record DNS (kartu domain adalah sumber kebenaran)

Tambah domain dulu di dashboard Vercel proyek `hutatsu` →
**Settings → Domains** (apex dan `www` keduanya), lalu salin
record **persis dari kartu domain** yang Vercel tampilkan untuk
proyek ini. Nilai umum historisnya A `@` → `76.76.21.21` dan
CNAME `www` → `cname.vercel-dns.com`, tetapi proyek yang lebih
baru bisa diberi nilai khusus proyek (IP A lain, target CNAME
`*.vercel-dns-NNN.com`). **Kartu domain menang atas contoh di
paket ini** — contoh hanya bentuk, bukan nilai untuk disalin
membabi buta.

| Type | Name | Value | Catatan |
|---|---|---|---|
| A | `@` | IP dari kartu domain | apex tidak bisa CNAME (SOA/NS wajib di apex) |
| CNAME | `www` | target `*.vercel-dns*.com` dari kartu | hapus A/AAAA lama di `www` dulu bila ada |
| TXT | `_vercel` | nilai dari Vercel | hanya bila Vercel meminta verifikasi akses (domain pernah dipakai tim Vercel lain); tidak memindahkan domain antar-akun |

Aturan keras:

- **Cloudflare: DNS-only** (awan abu-abu, `proxied: false`).
  Proxy Cloudflare di depan Vercel menghalangi verifikasi domain
  dan tantangan TLS; jangan menyalakannya demi CDN ganda.
- **Jangan sentuh MX** dan TXT email (SPF/DKIM/DMARC) saat
  menambah record web. Record web dan email hidup berdampingan.
- Tanpa AAAA untuk host web: Vercel tidak melayani IPv6 untuk
  domain kustom; AAAA basi membuat sebagian pengunjung gagal.
  Validator menolak record ekstra di rencana.
- CAA: bila zona punya record CAA, pastikan CA yang Vercel pakai
  untuk sertifikat otomatis diizinkan, kalau tidak penerbitan
  TLS gagal diam-diam. Tanpa CAA = semua CA boleh, itu pilihan
  sadar owner.
- TTL awal 300 detik selama cutover supaya rollback cepat;
  naikkan ke 3600 sesudah stabil. Turunkan TTL record lama ke
  300 **sehari sebelum** pindah bila mengganti record hidup.
- Catat semua nilai lama sebelum mengubah apa pun (rollback).

## Redirect www <-> apex: tepat satu mekanisme

Pilih **satu**: (a) redirect domain di Settings → Domains Vercel
(direkomendasikan, dijawab sebelum proyek jalan), atau
(b) snippet `redirects.vercel.json` paket ini digabung ke
`vercel.json` root situs saat merge (host non-canonical →
`https://<canonical>/:path*`, `permanent: true` = 308).
Memasang keduanya mengundang loop/aturan ganda — validator
mewajibkan `redirect_mechanism` menyebut tepat satu, dan snippet
hanya divalidasi terhadap rencana bila mekanismenya `vercel-json`.
Snippet contoh memakai host `hutatsu.example`; ganti dengan
domain owner asli saat merge, jangan deploy contoh apa adanya.
HTTP → HTTPS di host yang sama ditangani Vercel (308) dan tidak
bisa dimatikan; jangan membuat aturan HTTP sendiri.

## TLS + HSTS

- Sertifikat TLS diterbitkan + diperbarui otomatis Vercel sesudah
  DNS benar (status kartu domain **Valid Configuration**).
  Tidak ada sertifikat manual untuk diunggah.
- Domain kustom menerima HSTS bawaan Vercel untuk host itu saja.
  **Jangan preload dulu.** HSTS `preload` + `includeSubDomains`
  nyaris permanen: browser menolak HTTP untuk domain dan semua
  subdomainnya, dan keluar dari daftar preload lambat/tidak
  dijamin. Syarat sebelum preload dipertimbangkan: domain yakin
  permanen, **semua** subdomain yang melayani web terbukti HTTPS,
  dan owner mengakui sifat permanennya — validator mewajibkan
  dua ack itu. Perhatian: redirect domain-level dijawab sebelum
  header proyek, jadi header HSTS kustom di proyek tidak
  menimpa respons redirect apex; uji header di host canonical
  dan host redirect secara terpisah.

## Urutan cutover (sesudah gerbang owner lolos)

1. Isi salinan `plan.example.json` dengan domain owner asli,
   `template: false`, `domain_owned_by_owner: true`, nilai record
   dari kartu domain. Jalankan validator sampai OK:
   `python3 check_domain_plan.py rencana.json`.
2. Catat nilai lama: record DNS yang akan diganti, `site_url` +
   `uri_allow_list` Supabase aktual (baca, jangan tebak), template
   email, monitor Better Stack, canonical/sitemap/OG situs.
3. Tambah apex + `www` di Settings → Domains, buat record DNS
   persis kartu domain (Cloudflare DNS-only bila di Cloudflare),
   tunggu **Valid Configuration** + TLS terbit di kedua host.
4. Pasang redirect satu mekanisme; verifikasi 308 host
   non-canonical → canonical dengan path + query utuh, dan
   canonical menjawab 200.
5. Perbarui situs hasil merge: canonical URL, sitemap, robots,
   OG/Twitter URL, manifest, tautan unduh/privasi/status ke host
   canonical. `hutatsu.vercel.app` tetap hidup sebagai alias
   (jangan dihapus) — tautan lama dan aplikasi terpasang masih
   menunjuk ke sana.
6. Supabase Auth: `site_url` → `https://<canonical>` (tanpa path,
   **tanpa trailing slash**), `uri_allow_list` tambah persis
   `https://<canonical>/auth/update-password/` dan
   `https://<canonical>/auth/confirmed/` tanpa wildcard apa pun
   (wildcard `*.vercel.app` dilarang — situs orang lain bisa
   menerima sesi). Entri legacy `hutatsu.vercel.app` hanya
   dipertahankan selama transisi dengan deadline hapus tertulis
   di rencana; URL preview tidak pernah masuk allowlist.
   Template email V2 dibangun dari `site_url`, jadi sesudah
   langkah ini tautan email otomatis berdomain baru — uji
   reset + konfirmasi ujung-ke-ujung sebelum mengumumkan.
   Urutan flip `mailer_autoconfirm` tetap mengikuti runbook V2
   (paling terakhir), bukan runbook ini.
7. Aplikasi (ronde box tersendiri): tautan website di Tentang
   (`settings_about.dart`), `environment.dart`, template issue
   GitHub, dan `redirectTo`/`emailRedirectTo` auth diganti host
   canonical. Aplikasi lama tetap bekerja lewat alias
   `hutatsu.vercel.app` selama alias dipertahankan.
8. Better Stack: tambah/ubah monitor "Hutatsu Web" ke host
   canonical (dan pertahankan pantauan alias selama transisi),
   status page menunjuk domain baru.
9. Bila domain dipakai SMTP (V2): SPF/DKIM/DMARC di domain owner
   harus pass dan click tracking provider mati sebelum flip
   autoconfirm — validator mewajibkan ack-nya di rencana.

## Rollback

- DNS: kembalikan record ke nilai lama yang dicatat (TTL 300
  membuat ini cepat), atau hapus record web baru; alias
  `hutatsu.vercel.app` tidak pernah dimatikan selama cutover,
  jadi situs selalu punya jalan pulang.
- Supabase: kembalikan `site_url`/allowlist ke nilai aktual lama
  yang dicatat; bila `mailer_autoconfirm` sudah `false`, ikuti
  urutan rollback V2 (autoconfirm `true` dulu) — jangan rollback
  domain/site_url selagi signup bergantung padanya.
- Redirect: matikan mekanisme yang dipilih; jangan menumpuk
  mekanisme kedua sebagai "perbaikan".
- HSTS preload tidak punya rollback praktis — itu sebabnya
  gerbangnya di atas.

## Verifikasi live (checklist cutover, belum dilakukan)

- `dig <apex> A +short` dan `dig www.<apex> CNAME +short` cocok
  kartu domain dari resolver publik (bukan hanya panel DNS).
- `curl -sI https://<canonical>/` 200, TLS valid, header
  keamanan situs utuh; host non-canonical 308 ke canonical
  path+query utuh; `http://` kedua host 308 ke HTTPS.
- Halaman auth/pair/admin tetap `noindex` + `no-store` di domain
  baru; analytics guard tetap menolak rute sensitif di host baru.
- Reset password + konfirmasi email sungguhan dari aplikasi →
  tautan berdomain canonical → selesai lintas perangkat; token
  kedaluwarsa/dipakai ulang gagal generik.
- Monitor Better Stack hijau di host canonical; alias
  `hutatsu.vercel.app` masih menjawab.

## Cek lokal

```sh
python3 check_domain_plan.py            # template contoh
python3 check_domain_plan.py rencana.json
python3 -m unittest discover -s tests -v
```
