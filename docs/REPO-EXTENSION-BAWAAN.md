# Repo Extension Bawaan

Dua repositori ter-seed siap pasang nol input (owner 29 Des 2026):

| Label | URL | Isi |
|---|---|---|
| Hutatsu | URL di `kDefaultRepoUrl` | repo bawaan pertama |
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
  `seeded_hutatsu_extensions_v1`. Menghapus repo atau sumber
  sesudahnya adalah pilihan pengguna dan tidak dibangkitkan lagi.
  Gagal fetch manifest tidak menulis marker, jadi boot berikutnya
  mencoba lagi.
- **Sinkronisasi tiap boot** (`syncSecondDefaultRepo`, owner
  31 Des 2026): index live `hutatsu-extensions` (35 entri per
  30 Des 2026: 29 anime, 4 movie, 1 drama, 1 music) diambil tiap
  boot di background. Entri baru terpasang otomatis, entri
  terpasang dengan versi index lebih baru diperbarui paksa,
  sumber yang di-uninstall pengguna tidak dibangkitkan, dan repo
  yang dihapus pengguna menghentikan sinkron seluruhnya. Catatan
  sinkron: kunci `synced_hutatsu_extensions_v1` (id -> versi).
- Repo Aniyomi `Cukurikik/Extension` (branch `repo`, 8 APK per
  30 Des 2026) katalognya diambil live tiap tab repo dibuka,
  jadi entri APK baru langsung tampil siap pasang; APK diunduh
  dari `repo/apk/` dan diverifikasi signer-nya saat pasang.
- Extension APK sekunder (AIDL Model B) aktif secara default
  (`kEnableSecondaryExtensions`); discovery paket terpercaya
  berjalan tiap boot. Paket hanya dipercaya bila signer-nya sama
  dengan aplikasi atau masuk allowlist sertifikat native.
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

## Penghapusan repo menghentikan sinkron extractor

- Sinkron extractor mengikuti keberadaan repo "Hutatsu Extension":
  marker `seeded_hutatsu_extensions_v1` sudah `done` tetapi repo
  tidak lagi terdaftar di `ProviderReposRegistry` berarti pengguna
  menghapusnya. Sinkron dilewati seluruhnya (tidak fetch, tidak
  memuat dari cache) dan entri cache `repo_extractor_cache` untuk
  URL repo kedua dihapus, jadi tidak ada JS basi yang tersisa.
  Penghapusan menempel termasuk extractor-nya.
- Instalasi baru bukan penghapusan: marker belum `done` (seed
  pending/gagal) tetap sinkron. Sinkron dirantai sesudah future
  seed repo kedua selesai (tetap `unawaited` di level
  `scheduleDefaultRepoSeed`, boot tidak menunggu jaringan),
  sehingga pada instalasi baru repo sudah terdaftar saat cek
  penghapusan berjalan.
- Menambah ulang URL repo secara manual menghidupkan kembali
  sinkron extractor pada boot berikutnya.
- `kBundledExtractorHosts` (`lib/core/provider/repo_extractor.dart`)
  adalah daftar tertulis tangan; paritasnya dengan `hosts` di
  `extractors/*.js` (kecuali `_template.js`, normalisasi lowercase
  tanpa `www.`, termasuk `embed.test`) dikunci oleh
  `test/core/provider/bundled_extractor_hosts_test.dart`. Menambah
  extractor bawaan/host tanpa memperbarui daftar (atau sebaliknya)
  membuat test itu gagal menyebut host dan berkas asalnya.

## Uji manual di perangkat

Dikerjakan manusia/owner dengan build dari branch
`feat/connect-hutatsu-extensions` di perangkat Android sungguhan.
Catat versi build dan hasil: LULUS / GAGAL / TIDAK DIUJI.

1. **Instal bersih:** hapus data aplikasi → buka → tunggu beberapa
   detik. Buka daftar sumber: repo "Hutatsu Extension" ada dan
   provider anime/movie/drama terpasang (`music`/`radio-browser`
   tidak terpasang otomatis).
2. **Drama:** cari/buka sumber `drakor`. Harus muncul di mode
   Streaming/film (perilaku `movie`), **bukan** di mode Anime.
3. **Tailwind/Toroflix:** buka sumber `tailwind` dan `toroflix`;
   beranda/pencarian harus menampilkan judul (bukan kosong/error).
   Catat bila situs target memang mati (bedakan dari bug aplikasi).
4. **Boot ke-2:** tutup paksa → buka lagi dengan internet. Tidak
   ada crash, tidak ada duplikasi sumber.
5. **Offline:** matikan internet → tutup paksa → buka. Aplikasi
   tetap terbuka, sumber terpasang tetap terlihat, tidak ada
   crash/layar putih.
6. **Hapus repo:** hapus repo "Hutatsu Extension" → tutup paksa →
   buka lagi. Repo **tidak** muncul kembali; sumbernya tidak
   dipasang ulang.
7. **Tambah ulang manual:** tambahkan kembali URL
   `https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/index.json`
   lewat menu tambah repository; harus berhasil.
8. **Pemutaran:** putar satu episode/film dari sumber yang hidup;
   catat host embed yang dipakai dan apakah berhasil.
9. **Regresi:** Aniyomi repo bawaan masih tampil, sumber bawaan
   lain (mis. extractor `okru`, `doodstream`) masih memutar.
