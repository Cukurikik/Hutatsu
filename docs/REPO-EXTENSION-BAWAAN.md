# Repo Extension Bawaan

Dua repositori ter-seed siap pasang nol input (owner 29 Des 2026):

| Label | URL | Isi |
|---|---|---|
| Hutatsu | `https://raw.githubusercontent.com/Spyou/zangetsu-providers/main/index.json` | repo bawaan pertama |
| Hutatsu Extension | `https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/index.json` | repo bawaan kedua (JS QuickJS, bare-array) |

Repo Aniyomi `https://raw.githubusercontent.com/Cukurikik/Extension/repo`
juga ter-seed ke `aniyomi_repos` (marker `seeded_aniyomi_v1`).

## Seed repo kedua

- Tipe yang dipasang otomatis: `anime`, `movie`, `drama`
  (`kSecondDefaultRepoInstallTypes`). `music` sengaja dilewati:
  provider musik tidak punya permukaan pemutar di jalur provider
  video ini, jadi tidak dipasang diam-diam.
- Tipe `drama` berperilaku sebagai `movie` di daftar sumber,
  pencarian, beranda, dan pemutar (`providerTypeFromManifestType`).
- Marker seed: box Hive `default_repo_seed`, kunci
  `seeded_hutatsu_extensions_v1`. Seed sekali jalan; menghapus repo
  atau sumber sesudahnya adalah pilihan pengguna dan tidak
  dibangkitkan lagi. Gagal fetch manifest tidak menulis marker,
  jadi boot berikutnya mencoba lagi.
- Reset marker untuk debugging: hapus kunci
  `seeded_hutatsu_extensions_v1` dari box `default_repo_seed`
  (dan `seeded_v1` / `seeded_aniyomi_v1` untuk seed lain), lalu
  restart aplikasi.

## Sinkronisasi extractor repo

- Repo kedua boleh menyediakan sibling opsional `extractors.json`
  (bare-array `{id, name, version, file, hosts}`) di samping
  `index.json`. Format `index.json` tidak berubah.
- Extractor hanya hidup di runtime JS, jadi sinkronisasi berjalan
  **tiap boot** di background (`syncDefaultRepoExtractors`),
  terpisah dari marker seed — pengguna yang sudah ter-seed tetap
  sinkron. Boot tidak menunggu jaringan; kegagalan non-fatal.
- HTTP 404 pada `extractors.json` berarti repo tidak punya
  extractor; aplikasi tetap normal dan cache lama dibersihkan.
- Offline: JS extractor terakhir yang berhasil diunduh disimpan di
  box Hive `repo_extractor_cache` dan dimuat saat jaringan gagal.
- Keamanan: extractor repo yang menyatakan host milik extractor
  bawaan (okru, mp4upload, streamlare, doodstream, blogger,
  example_embed) dilewati seluruhnya, dan registrasi host di
  runtime bersifat first-wins sehingga host bawaan tidak bisa
  ditimpa. File kosong atau lebih besar dari 512 KiB ditolak.
