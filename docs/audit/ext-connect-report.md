# Laporan Sambungan hutatsu-extensions ke Hutatsu

## 1. Ringkasan

1. `onLoadExtractor` kini disambungkan dari injector (manager yang sama
   dengan extractor bawaan) ke seed repo kedua saja.
2. Sinkronisasi extractor dipisah dari marker seed dan berjalan tiap
   boot di background, dengan cache offline Hive.
3. Extractor repo tidak bisa menimpa host extractor bawaan (guard
   Dart + first-wins di runtime JS); file kosong/>512 KiB ditolak.
4. EXT: `extractors.json` sengaja belum dibuat — `idmuvi` masih stub,
   bukti probe belum cukup (pilihan a). `check-manifest.mjs` kini
   memvalidasi `extractors.json` bila ada.
5. Tipe `drama` kini eksplisit berperilaku sebagai `movie`; test
   runtime tailwind/toroflix membuktikan `res.text()` di host asli.

## 2. Tabel temuan

| ID | Prioritas | Path:baris | Bukti | Perbaikan | Commit |
|---|---|---|---|---|---|
| P1-a | P1 | `lib/core/di/injector.dart:2045` (head 743eeff), `lib/core/provider/default_repo_seed.dart:187` | `grep -rn onLoadExtractor lib` hanya `default_repo_seed.dart`+`repo_extractor.dart`, tanpa pemanggil | Parameter `onLoadExtractor` di `scheduleDefaultRepoSeed`, diteruskan hanya ke repo kedua; injector meneruskan `manager.loadExtractor` instance yang sama | `94482ba38` |
| P1-b | P1 | `lib/core/provider/default_repo_seed.dart:100,151` (head) | Blok sinkron sesudah return awal marker `done` | `syncDefaultRepoExtractors()` terpisah, selalu jalan tiap boot | `93d359568` |
| P1-c | P1 | `lib/core/di/injector.dart:2020-2042`, `lib/core/provider/provider_manager.dart:350,1754` | Extractor bawaan dimuat ulang tiap boot dari rootBundle; tidak persisten | Sinkron tiap boot background `unawaited`, non-fatal, log tanpa URL; cache Hive `repo_extractor_cache` untuk offline; 404 membersihkan cache | `93d359568` |
| P1-d | P1 | EXT `extractors/idmuvi.js`, `docs/probe/raw/` | `extract(){return Promise.resolve([])}`; probe hanya `muvipro_player_content`+`data-id`, REST episode tanpa embed, host sarang-film21 000 | Pilihan (a): tidak didaftarkan, tidak ada `extractors.json`, didokumentasikan di README EXT; APP 404 = `notFound=true` (test existing + baru) | EXT upstream `6c11a3f` (sudah ada saat rebase; commit lokal duplikat dibuang) |
| P2-host | P2 | `lib/core/provider/js_bootstrap.dart:385` (head) | `__extractors[__h] = ...` menimpa tanpa syarat | Guard Dart `kBundledExtractorHosts` (skip seluruh extractor) + JS first-wins `if (__extractors[__h]) continue;` + test tabrakan | `93d359568` |
| P2-size | P2 | `lib/core/provider/repo_extractor.dart` | Hanya cek kosong | Tolak kosong dan >512 KiB (`kMaxRepoExtractorJsBytes`; bawaan 0,7-2,8 KB, IndexCache 16 MiB untuk katalog utuh) + test | `93d359568` |
| P2-runtime | P2 | EXT `providers/tailwind.js:238`, `toroflix.js:250`; APP `js_bootstrap.dart:118-127` | `res.text` fungsi Promise, `res.body` string | Test runtime APP via ProviderManager+Dio adapter: popular() mengembalikan 1 kartu "Judul Uji" untuk kedua provider | `e2c47f7e8` |
| P2-fixture | P2 | `test/fixtures/hutatsu_extensions_index.json` | Fixture bisa basi tanpa ketahuan | `tool/check_ext_fixture_sync.py` membandingkan index + tailwind/toroflix dengan EXT, cetak selisih, tanpa jaringan di suite | `e2c47f7e8` |
| P2-drama | P2 | `lib/core/models/provider_info.dart:9`, `lib/core/ui/source_switcher.dart:570,579` (head), `lib/core/mode/content_mode.dart:26` | `ProviderType` tanpa drama; `asNameMap()['drama']` null → fallback anime; bucket categorizedSources: drama masuk movies (else) | `providerTypeFromManifestType`: drama→movie eksplisit di kedua resolver + test | `9ae78f623` |
| P2-docs | P2 | `docs/`, EXT `README.md` | Belum ada | `docs/REPO-EXTENSION-BAWAAN.md`; README EXT kontrak `res.text()`/`res.body`, `extractors.json`, keadaan idmuvi | commit ini + EXT upstream `6c11a3f` (sudah ada saat rebase; commit lokal duplikat dibuang) |

## 3. File diubah

APP (`feat/connect-hutatsu-extensions`, dari head `743eeff`):
- `lib/core/di/injector.dart` — teruskan callback extractor.
- `lib/core/provider/default_repo_seed.dart` — parameter schedule,
  `syncDefaultRepoExtractors`, cache offline.
- `lib/core/provider/repo_extractor.dart` — host bawaan, batas
  ukuran, `skippedReserved`/`fromCache`, hook cache.
- `lib/core/provider/js_bootstrap.dart` — first-wins per host.
- `lib/core/ui/source_switcher.dart` — pemetaan drama→movie.
- Test: `default_repo_seed_test.dart`, `repo_extractor_test.dart`,
  `hutatsu_extensions_runtime_test.dart` (baru),
  `source_switcher_drama_test.dart` (baru), fixture
  `test/fixtures/providers/{tailwind,toroflix}.js`.
- `tool/check_ext_fixture_sync.py` (baru),
  `docs/REPO-EXTENSION-BAWAAN.md` (baru), laporan ini.

EXT (`main`): saat rebase, upstream `6c11a3f` ternyata sudah memuat
validasi `extractors.json` di `scripts/check-manifest.mjs` dan
dokumentasi kontrak host/idmuvi di `README.md` yang setara, jadi
commit EXT lokal dibuang sebagai duplikat dan tidak ada push EXT.
Fixture APP disinkronkan ulang ke EXT `6c11a3f` (versi provider naik).

Tidak ada perubahan format file: `index.json` tetap bare-array,
tidak ada skema baru selain sibling `extractors.json` yang disetujui.

## 4. Output verifikasi

Baseline head `743eeff`: analyze 4 file "No issues found";
test repo_extractor+default_repo_seed 13 passed.

Sesudah perubahan:
- `flutter analyze` 9 file terkait: **No issues found**.
- `flutter test --no-pub` 6 file terkait (default_repo_seed,
  repo_extractor, hutatsu_extensions_runtime,
  hutatsu_extensions_repo, source_switcher_drama,
  source_switcher_mihon): **All tests passed** (25).
- EXT `node scripts/check-manifest.mjs`:
  `Manifest check OK: 14 providers verified, 0 repo extractors.`
- EXT `node --test js_harness/contract.test.mjs`: pass 2, fail 0.
- Bukti negatif check-manifest: `extractors.json` sementara dengan
  hosts tidak cocok → FAILED hosts mismatch, exit 1 (file dihapus lagi).
- `python3 tool/check_ext_fixture_sync.py ../ext`:
  `Fixture sync OK: index.json + tailwind.js + toroflix.js identical.`
- `grep -rn onLoadExtractor lib` kini menunjukkan pemanggil nyata di
  `lib/core/di/injector.dart:2050` dan `scheduleDefaultRepoSeed`.

TIDAK TERVERIFIKASI: perilaku di perangkat fisik (boot ke-2 nyata,
offline nyata, pemutaran stream hasil extractor repo) — belum ada
extractor repo yang berfungsi untuk diuji; suite penuh APP tidak
dijalankan, hanya file terkait di atas.

## 5. Keputusan yang butuh owner

- `idmuvi`: pilihan (a) diambil karena bukti probe tidak cukup.
  Implementasi (b) butuh bukti endpoint AJAX player yang terbukti;
  jangan mengarang endpoint.
- Pemetaan `drama`→`movie` diambil sebagai perbaikan terkecil;
  bila owner ingin bucket/mode drama tersendiri, itu keputusan UI
  terpisah.

---

# Putaran fokus extension — 29 Des 2026 20:33 JST (dari head `70381cc`)

## 1. Ringkasan

1. Penghapusan repo "Hutatsu Extension" kini menghentikan sinkron
   extractor dan membersihkan cache JS-nya.
2. Sinkron dirantai sesudah seed repo kedua selesai, menutup balapan
   boot pertama; boot tetap tidak menunggu jaringan.
3. Instalasi baru (marker belum `done`) tetap mendapat sinkron.
4. `kBundledExtractorHosts` dikunci test paritas terhadap
   `extractors/*.js`, terbukti gagal pada percobaan negatif.
5. Repo `hutatsu-extensions` tidak disentuh; tidak ada push ke
   `main`; PR dibuka tanpa merge sendiri.

## 2. Tabel temuan

| ID | Prioritas | Path:baris | Bukti | Perbaikan | Commit |
|---|---|---|---|---|---|
| Q1-hapus | P1 | `lib/core/provider/default_repo_seed.dart:207-222,231` (head 70381cc) | `syncDefaultRepoExtractors` memakai `kSecondDefaultRepoUrl` tetap tanpa cek `repos.has(...)`/marker; sinkron paralel dengan seed | Cek marker `done` + repo absen ⇒ lewati sinkron, hapus cache, `skippedRemoved=true`; sinkron dirantai `.then` sesudah seed kedua | `69d98fa08` |
| Q2-host | P2 | `lib/core/provider/repo_extractor.dart:116-128` | Daftar host tertulis tangan tanpa pengunci; gabungan `hosts` 6 berkas `extractors/*.js` (grep) sama persis sesudah normalisasi | `bundled_extractor_hosts_test.dart`: baca semua `extractors/*.js` kecuali `_`, ekstrak array `hosts:` bracket-matched, himpunan harus sama persis, pesan gagal menyebut host+berkas | `4c204d593` |
| Q3-balapan | P2 | `lib/core/provider/default_repo_seed.dart:187-222` (head) | Seed dan sinkron sama-sama `unawaited` paralel | Rantai `.then` di Q1 menutupnya; test urutan: request `index.json` repo kedua sebelum `extractors.json`; kegagalan seed tertangkap `catchError`, boot tidak macet | `69d98fa08` |
| Q4-docs | P2 | `docs/REPO-EXTENSION-BAWAAN.md` | Aturan penghapusan/checklist belum ada | Bagian penghapusan, paritas host, dan "Uji manual di perangkat" 9 langkah | commit ini |

## 3. File diubah

- `lib/core/provider/default_repo_seed.dart` — konstanta marker,
  rantai seed→sinkron, cek penghapusan + bersihkan cache.
- `lib/core/provider/repo_extractor.dart` — `skippedRemoved` pada
  `ExtractorSyncResult`.
- `test/core/provider/default_repo_seed_test.dart` — 4 test baru
  (hapus+marker done, fresh install, offline repo ada, urutan
  seed→sinkron); test marker-done lama kini mendaftarkan repo
  (semantik baru: marker done + repo absen = dihapus pengguna).
- `test/core/provider/bundled_extractor_hosts_test.dart` (baru).
- `docs/REPO-EXTENSION-BAWAAN.md`, laporan ini.

Tidak ada perubahan format file; repo `hutatsu-extensions` tidak
disentuh sama sekali pada putaran ini.

## 4. Output verifikasi

Baseline head `70381cc`: analyze 4 file "No issues found";
`default_repo_seed_test.dart` 11 passed.

Sesudah perubahan:
- `flutter analyze` 4 file diubah: **No issues found**.
- `flutter test --no-pub` default_repo_seed (15) +
  bundled_extractor_hosts (1) + repo_extractor (8):
  **All tests passed (24)**.
- Bukti negatif paritas host: tambah sementara `'negatif.example'`
  ke `kBundledExtractorHosts` → test GAGAL dengan pesan "hosts in
  kBundledExtractorHosts with no bundled extractor file:
  negatif.example"; perubahan dikembalikan (`git checkout`),
  test hijau lagi pada run 24 di atas.

TIDAK TERVERIFIKASI: checklist uji manual di perangkat (Bagian 4
prompt owner) — dikerjakan manusia/owner; suite penuh APP tidak
dijalankan, hanya file terkait.

## 5. Keputusan yang butuh owner

- Merge PR branch ini ke `main` (agent dilarang merge sendiri).
- Hasil checklist uji manual perangkat.
