# Observabilitas Hutatsu Web (Vercel V6)

Paket **belum terintegrasi**: situs `site/` sudah ada di branch utama,
tetapi paket ini belum tersalin ke root situs (inventaris:
`docs/BACKEND-CONTRACT.md` §3). Paket ini tinggal di `vercel/observability/`
dan tidak membuat file root situs yang bisa tabrakan. Saat branch situs
merge: salin `health.json` ke root situs (jadi `/health.json`), salin/
bundle `analytics-guard.js` ke aset situs dan pasang hanya di halaman
publik, lalu jalankan checker. Sesudah penyalinan itu, **kecualikan
paket ini dari root deploy** supaya test/checker/README tidak ikut
terpublikasi: bila root deploy adalah root repo, tambahkan ke
`.vercelignore` di root deploy:

```gitignore
vercel/observability/
```

Paket tetap tinggal di repo untuk checker/test; yang terdeploy hanya
`health.json` hasil salinan di root situs + guard yang sudah terbundle
di aset situs. Jangan mengecualikan sebelum guard tersalin/terbundle,
nanti halaman publik kehilangan guard-nya.

Isi: `health.json` statis + `make_health.py` (generator/validator),
`analytics-guard.js` (guard murni Analytics/Speed Insights),
`check_observability.py` (checker stdlib), `tests/`.

## Keadaan jujur sekarang

- Analytics/Speed Insights **belum aktif** sampai owner menyalakannya di
  dashboard Vercel dan guard terpasang di situs hasil merge. Kode di sini
  tidak mengaktifkan apa pun sendiri.
- `health.json` statis membuktikan CDN + deploy hidup. Ia **tidak**
  membuktikan Supabase/backend hidup — itu tugas monitor Better Stack
  yang sudah ada. Nol Vercel Function, nol kuota function.
- Uptime/alert mengandalkan Better Stack (monitor "Hutatsu Web" untuk
  `https://hutatsu.vercel.app`, status page Hutatsu). Hobby tidak punya
  log drain / alert kustom Vercel.

## Kuota Hobby (batas jujur)

| Hal | Batas Hobby | Catatan |
|---|---|---|
| Web Analytics | 50.000 event/bulan, jendela data 1 bulan | **tanpa custom event, tanpa UTM** (itu add-on berbayar) |
| Speed Insights | 10.000 event/team/rolling 30 hari | hanya RES (Real Experience Score); Core Web Vitals per-metrik berbayar |
| Fast Data Transfer | 100 GB/bulan | APK tetap di GitHub Releases, bukan Vercel |
| CDN Requests | 1.000.000/bulan | tiap file = 1 request |
| Function Invocations | 1.000.000/bulan | landing statis + health statis = 0 function |
| Deployments | 100/hari, 1 build konkuren | preview boros deploy cepat kena cap harian |
| Runtime Logs | 1 jam | observabilitas server sangat tipis di free |
| Kena cap | fitur **pause**, bukan tagihan | Hobby tidak menagih overage; umumnya tunggu ±30 hari sebelum fitur yang kena cap bisa dipakai lagi, khusus Web Analytics collection bisa resume sesudah 7 hari; team yang ter-pause tidak resume sendiri |
| Plan | **non-komersial** | iklan/monetisasi/langganan = naik Pro atau pindah host, keputusan owner |

Sampling dilakukan **sampling sekali** saja, oleh undian guard:
`sampleRate` Speed Insights bawaan guard 0,5 (<1, dapat diatur lewat
`window.__HUTATSU_OBS__ = { sampleRate: 0.25 }`), dan skrip Speed
Insights yang disuntikkan **tidak** diberi atribut sampling tambahan,
jadi laju efektif tidak terkuadratkan (0,5 bukan 0,25). Angka jujurnya:
satu kunjungan menghasilkan **3-6 data point** Speed Insights (satu per
metrik Web Vital), jadi kuota 10.000 data point/30 hari itu setara
hanya ±1.700–3.300 kunjungan ter-sample, atau ±3.300–6.700 kunjungan
total pada `sampleRate` 0,5 — bukan 10.000 kunjungan.

## Langkah owner: aktifkan di dashboard (tidak bisa via helper API)

Helper API yang ada tidak bisa menyalakan Analytics/Speed Insights.
Owner, sekali saja, di dashboard Vercel proyek `hutatsu`:

1. Buka proyek `hutatsu` → tab **Analytics** → **Enable** Web Analytics.
2. Tab **Speed Insights** → **Enable**.
3. Sesudah merge situs: pastikan guard hanya dimuat halaman publik
   (beranda, `/en/`, `/privacy/`, `/download/`), **tidak pernah** di
   `/reset-password`, `/confirm-email`, `/pair`, `/admin`, `/api/*`,
   `/auth`, `/login`, `/forgot-password`, `/verify-email`,
   `/tv-connect`, `/open`, `/settings` (termasuk subpath-nya; segmen
   persis, jadi `/open-source` dan `/pairing-guide` tetap publik).
   Guard sudah menolak path itu (termasuk varian persen-encoding,
   slash ganda, backslash, titik/semicolon ekor, dan homoglyph
   Cyrillic/Greek/fullwidth/zero-width), preview deployment,
   hostname kosong, `localhost`/`127.0.0.1`, IP privat LAN
   (10/8, 172.16/12, 192.168/16, termasuk bentuk IPv6-mapped dan
   link-local `fe80::`), dan halaman noindex (meta `robots` maupun
   `googlebot`), serta menghormati Do Not Track + Global Privacy
   Control, tanpa cookie — tapi jangan pasang skripnya di template
   auth/admin sama sekali.
4. Saat diaktifkan, perbarui CSP seperlunya (origin skrip/endpoint
   analytics Vercel saja, uji report-only di preview dulu) dan halaman
   privasi: analytics **bukan anonim mutlak** — tanpa cookie, tetapi
   Vercel membedakan pengunjung dengan **hash harian** yang diturunkan
   dari IP (dan sinyal request lain), jadi IP tetap diproses; tulis
   apa adanya, jangan klaim anonim total. Sertakan jendela data
   1 bulan, Speed Insights RES, cara menghubungi owner, tautan
   kebijakan Vercel. Begitu ada alat ber-cookie, gerbang consent
   wajib dibangun dulu.
5. Verifikasi live: kunjungan uji muncul di dashboard Analytics, RES
   mulai terisi, tidak ada cookie analytics, halaman auth tidak memuat
   skrip analytics.

## Health, preview, rollback

- Stamp versi tiap rilis situs:
  `python3 make_health.py --version 2.3.7+23717` lalu salin
  `health.json` ke root situs saat merge. Generator menolak kunci
  rahasia dan kunci JSON duplikat, outputnya deterministik, dan
  checker membandingkan versi `health.json` ke `pubspec.yaml`
  (versi basi = gagal). Cache `health.json`/`release.json`:
  revalidasi singkat, jangan immutable. Contoh header di
  `vercel.json` root situs (gabungkan dengan header yang sudah ada,
  jangan timpa):

  ```json
  {
    "headers": [
      {
        "source": "/health.json",
        "headers": [
          { "key": "Cache-Control",
            "value": "public, max-age=0, s-maxage=60, must-revalidate" }
        ]
      }
    ]
  }
  ```
- Preview deployment: lindungi **Vercel Authentication** (tersedia di
  Hobby; password protection berbayar tidak diambil) + `noindex`,
  tidak masuk sitemap. Guard juga menolak memuat analytics di preview.
- Rollback Hobby hanya **1 langkah** ke deployment production
  sebelumnya, tanpa rebuild. Sesudah rollback, **auto-assign** domain
  production mati sampai deployment berikutnya di-promote manual —
  sadari sebelum deploy berisiko; jangan tumpuk deploy tak teruji.
  Retensi Hobby ±3 deployment production terakhir: rollback jauh tidak
  dijamin; jalan keluarnya revert commit + deploy baru.
- Pageview `/download/` **bukan unduhan selesai**: Hobby tanpa custom
  event, jadi tombol unduh melewati halaman `/download/` hanya memberi
  angka pageview kasar. Angka unduhan sebenarnya dari statistik aset
  GitHub Releases. Labeli begitu di laporan internal.

## Cek lokal

```sh
python3 check_observability.py
python3 -m unittest discover -s tests -v
node --test tests/analytics-guard.test.js   # bila node tersedia
```

Checker memindai semua file paket (ekstensi apa pun) untuk pola
rahasia dan alias cookie/penyimpanan browser — termasuk varian
UTF-16LE/BE, rahasia terkonkatenasi antar-literal, dan alias
ter-encode persen di string literal — menolak kunci JSON duplikat
dan versi health basi terhadap `pubspec.yaml`, dan memvalidasi guard
secara perilaku (probe node wajib bila node ada, marker stdout harus
persis `PROBE OK`) plus parser statis ketat — needle di komentar
(termasuk komentar HTML README) atau `decide` selalu-lolos gagal.

Checker juga memegang **pin sha256** `analytics-guard.js`: mutasi
guard apa pun tanpa update pin membuat checker gagal, termasuk di
mesin tanpa node. Update pin **wajib disertai JS test hijau**
(`node --test tests/analytics-guard.test.js` lulus penuh) dalam
commit yang sama — pin hanya boleh dibuat sesudah perilaku guard
terbukti oleh JS test hijau itu, tidak pernah untuk sekadar membuat
checker diam. Urutannya: ubah guard → JS test hijau → hitung ulang
sha256 guard → update pin di `check_observability.py` → checker +
unittest hijau.
