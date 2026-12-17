# Observabilitas Hutatsu Web (Vercel V6)

Paket **merge-aman**: kode situs (V1/V4) masih di branch situs yang belum
merge ke branch utama, jadi paket ini tinggal di `vercel/observability/`
dan tidak membuat file root situs yang bisa tabrakan. Saat branch situs
merge: salin `health.json` ke root situs (jadi `/health.json`), pasang
`analytics-guard.js` hanya di halaman publik, lalu jalankan checker.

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
| Kena cap | fitur **pause**, bukan tagihan | Hobby tidak menagih overage; tunggu reset/pause berakhir |
| Plan | **non-komersial** | iklan/monetisasi/langganan = naik Pro atau pindah host, keputusan owner |

Sampling: `sampleRate` Speed Insights bawaan guard 0,5 (<1, dapat diatur
lewat `window.__HUTATSU_OBS__ = { sampleRate: 0.25 }`) supaya kuota
10.000/30 hari tidak habis di awal periode bila trafik tumbuh.

## Langkah owner: aktifkan di dashboard (tidak bisa via helper API)

Helper API yang ada tidak bisa menyalakan Analytics/Speed Insights.
Owner, sekali saja, di dashboard Vercel proyek `hutatsu`:

1. Buka proyek `hutatsu` → tab **Analytics** → **Enable** Web Analytics.
2. Tab **Speed Insights** → **Enable**.
3. Sesudah merge situs: pastikan guard hanya dimuat halaman publik
   (beranda, `/en/`, `/privacy/`, `/download/`), **tidak pernah** di
   `/reset-password`, `/confirm-email`, `/pair`, `/admin`, `/api/*`.
   Guard sudah menolak path itu, preview, dan halaman noindex, serta
   menghormati Do Not Track + Global Privacy Control, tanpa cookie —
   tapi jangan pasang skripnya di template auth/admin sama sekali.
4. Saat diaktifkan, perbarui CSP seperlunya (origin skrip/endpoint
   analytics Vercel saja, uji report-only di preview dulu) dan halaman
   privasi: analytics anonim tanpa cookie, jendela data 1 bulan,
   Speed Insights RES, cara menghubungi owner, tautan kebijakan Vercel.
   Begitu ada alat ber-cookie, gerbang consent wajib dibangun dulu.
5. Verifikasi live: kunjungan uji muncul di dashboard Analytics, RES
   mulai terisi, tidak ada cookie analytics, halaman auth tidak memuat
   skrip analytics.

## Health, preview, rollback

- Stamp versi tiap rilis situs:
  `python3 make_health.py --version 2.3.7+23716` lalu salin
  `health.json` ke root situs saat merge. Generator menolak kunci
  rahasia (token/password/secret/dll) dan outputnya deterministik.
  Cache `health.json`/`release.json`: revalidasi singkat, jangan immutable.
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
