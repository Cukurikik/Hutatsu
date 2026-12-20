# SBOM + audit dependensi (D13)

Gerbang rilis Hutatsu: inventaris dependensi yang ikut rilis beserta
lisensinya, dan pemeriksaan kerentanan yang diketahui.

## Perintah

```sh
flutter pub get   # LICENSE dibaca dari pub-cache lokal
python3 tool/sbom/sbom.py generate            # -> tool/sbom/sbom.cdx.json
python3 tool/sbom/sbom.py audit               # gerbang: exit 1 bila gagal
python3 tool/sbom/sbom.py audit --offline     # lisensi saja; kerentanan
                                              # ditandai TIDAK diperiksa
python3 -m unittest tool.test_sbom            # test tool (nol jaringan)
```

## Aturan gerbang

- Sumber kebenaran versi: `pubspec.lock`. Dependensi `direct dev`
  tidak masuk SBOM rilis dan tidak menggagalkan audit.
- Lisensi dibaca dari berkas `LICENSE` paket di pub-cache (hosted),
  checkout git, path lokal, atau SDK Flutter. Tidak ditemukan/tidak
  dikenali = `UNKNOWN` dan audit gagal — tidak ditebak.
- Copyleft kuat (GPL/AGPL/LGPL) pada dependensi rilis menggagalkan
  audit; copyleft lemah (MPL/EPL/EUPL) dilaporkan sebagai peringatan.
- Kerentanan: query batch OSV (`api.osv.dev`, ekosistem Pub) untuk
  paket hosted yang ikut rilis. Jaringan gagal = audit gagal
  (fail-closed). `--offline` hanya untuk kerja lokal dan laporannya
  menyatakan kerentanan tidak diperiksa.
- Pengecualian hanya lewat `tool/sbom/allowlist.json`: setiap entri
  wajib `kind` (`license-unknown` / `license-copyleft` /
  `vulnerability`), `package`, `reason`, `expires` (dan `id` untuk
  kerentanan). Entri kedaluwarsa menggagalkan audit supaya pengecualian
  tidak hidup selamanya diam-diam.

## Batas jujur

- Hanya dependensi Dart/Flutter dari lockfile. Dependensi native
  Gradle/CocoaPods dan biner vendored (mis. libmpv di balik media_kit)
  belum masuk SBOM ini.
- Deteksi lisensi heuristik teks LICENSE, bukan nasihat hukum; hasil
  `UNKNOWN`/copyleft wajib ditinjau manusia sebelum rilis.
- OSV hanya tahu kerentanan yang terpublikasi untuk paket Pub;
  paket git/path tidak terquery.
- SBOM deterministik (tanpa timestamp) supaya diff antar-ronde terbaca.
  Regenerasi dan commit `tool/sbom/sbom.cdx.json` setiap lockfile berubah;
  workflow `sbom.yml` menggagalkan bila SBOM basi terhadap lockfile.
