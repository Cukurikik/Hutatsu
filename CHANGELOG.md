# Changelog

Semua perubahan penting Hutatsu dicatat di file ini.

Format mengikuti [Keep a Changelog](https://keepachangelog.com/id/1.1.0/),
dan penomoran versi mengikuti
[Semantic Versioning](https://semver.org/lang/id/): **MAJOR** untuk
perubahan yang tidak kompatibel, **MINOR** untuk fitur baru yang
kompatibel, **PATCH** untuk perbaikan bug yang kompatibel.

Kategori yang dipakai: `Added` (fitur baru), `Changed` (perubahan
perilaku/tampilan), `Deprecated` (akan dihapus), `Removed` (dihapus),
`Fixed` (perbaikan bug), `Security` (penambalan keamanan). Kategori
kosong tidak ditampilkan.

## [Unreleased]
- Fix CI shard 0/12 2.3.36+23985: tabel README + pin total saran 90
- Fix CI shard 0 2.3.35+23984: hitungan saran 88→90 + README
- Fix CI shard 2 2.3.34+23983: pin clean Hutatsu Aniyomi (index 8 entri nsfw:0 terverifikasi)
- Fix CI shard 11/13 2.3.33+23982: pin signer history terakhir saja + dynamic ratchet turun
- Fix CI shard 7 2.3.32+23981: pin id string Aniyomi diperbarui (id string numerik kini sah)
- Extension siap pasang 2.3.31+23980: repo bawaan kedua Hutatsu Extension (hutatsu-extensions, index array polos kini terbaca) + repo Aniyomi bawaan Cukurikik/Extension ter-seed; signer APK single-signer fallback signingCertificateHistory terakhir (Mihon/Aniyomi tidak lagi ditolak signer kosong); id sumber Aniyomi string terbaca
- Bersihkan .monitor yang ikut ter-push 2.3.30+23979
- Fix CI shard 0 2.3.29+23978: unused_catch_stack st di fallback MediaKit
- Fix CI shard 13 2.3.28+23977: ErrorReporting count 56>55 dicabut logError boot, test Overview Hive openBox via runAsync (timeout fake-async CI)
- Fix CI shard 1 2.3.27+23976: empty-catch ratchet 516>515 dari try/catch baru di DetailSourceTransparency, dicabut (tipe Box<Map> sudah benar tanpa guard)
- Fix bukti HP owner 29 Des 2.3.26+23975: Overview Detail putih kosong (Hive.box<dynamic> pada box Box<Map> throw di DetailSourceTransparency initState, kini Box<Map> + try/catch); action row Detail overflow 440-616dp bergeser horizontal dan mencuri drag diagonal (kini FittedBox muat viewport, chip tabs sama, _FadePages tanpa recognizer horizontal); boot Pemutar media gagal tidak lagi menggerbang splash Retry/Lanjutkan (fallback basename libmpv, mediaKitAvailable=false, UI tetap naik); Musik UI hilang karena EchoPlayer membuat Player di konstruktor saat MediaKit belum init (kini lazy); Home rows kosong tampil empty-view; ErrorWidget kustom gelap Deep Ocean menggantikan kotak abu-putih bawaan; verify split APK/AAB mewajibkan libmpv.so per ABI
- Fix Official plugin index republish 2.3.25+23974: commit-index best-effort saat push github-actions ditolak ruleset main GH013 required checks build+sbom (run 52321587529, republish+verify live sukses, index live R2 otoritatif, salinan repo menyusul rotasi); validator R2_ACCOUNT_ID dinormalisasi aman menerima kutip pembungkus, huruf besar, dan bentuk endpoint r2.cloudflarestorage.com sebelum cek 32 hex (run 52319695645)
- Fix workflow terjadwal 2.3.24+23973: preflight R2 official plugin index menerima HeadObject 403 token write-only (run 52286312409, bukti kredensial di unggahan artifact pertama sebelum index); cron ext-index dimatikan sampai secret server + manifest resmi ada (run 52287709187, keyId diselaraskan pin aplikasi hutatsu-ext-2026-12-23); cron TestingBot dimatikan sesuai keputusan owner lewati TestingBot, kredit habis HTTP 402 (run 52287278915), dispatch manual tetap
- Fix CI shard 11 2.3.23+23972: pin patrol_e2e_config_test selaras perintah workflow patrol test --verbose (verbose ditambah 2.3.21 tanpa update pin, CI 52202314997 merah 1 test)
- Fix Patrol E2E nightly 2.3.22+23971: RemoteMediaSessionTest posisi playing diekstrapolasi sistem, asersi rentang 12000..13000 (bukan tepat 12000)
- Patrol nightly 2.3.21+23970: verbose + upload report androidTests saat gagal (test Patrol 2/2 lolos, Gradle execution masih merah tanpa detail)
- Fix Detail 2.3.20+23969: galeri artwork pindah dari header ke tab Overview agar tab bar terlihat di layar pertama (header hero+Putar+Auto Resolve+aksi+Galeri memenuhi layar, tab di bawah lipatan — laporan owner Detail Spirit Circle); body Overview/Episode AlwaysScrollable agar drag body pendek tetap meng-collapse header; test drag vertikal hero/aksi/Putar + tab layar pertama (node-b)
- Fix Patrol E2E nightly 2.3.19+23968: nama patrolTest tanpa karakter slash (Retry or Continue) agar eksekusi test diterima Patrol
- Fix Patrol E2E nightly 2.3.18+23967: RemoteMediaSessionTest null-safety metadata/playbackState (requireNotNull, asersi utuh) + serial SBOM deterministik
- Fix Patrol E2E nightly 2.3.17+23966: androidTest runner/ext-junit diselaraskan ke versi patrol 4.11.0 (1.5.1/1.1.5) agar consistent resolution AGP tidak menggagalkan checkDebugAndroidTestAarMetadata
- Fix Release verify 2.3.16+23965: README mark hutatsu-mark, scrim featured banner Deep Ocean selaras test, golden boot splash regenerasi UI baru, force-unwrap dan setState diturunkan di akar lib (baseline tidak naik) (node-b3)
- Fix Release verify 2.3.15+23964: gate README ke kebenaran rilis stabil signed split-ABI + 9 sumber manga bawaan + 12 bahasa antarmuka, nav_prefs foreign-typed fail-closed zero-write (label dock default ON via seed bootstrap), god file providers_hub/home/root_shell dipisah part-of di bawah ambang/baseline
- Fix default const gate uji perangkat 2.3.14+23963
- Fix const gate uji perangkat versi pubspec 2.3.13+23962
- Fix analyze gate test versi pubspec 2.3.12+23961
- Regenerasi SBOM + versi dibaca dari pubspec (tidak hardcode) 2.3.11+23960
- Wilayah C katalog 7491 metadata bersih 2.3.10+23959
- Wilayah C katalog 7491 metadata bersih 2.3.10+23959
- Wilayah B Pengaturan Ekstensi & Sumber satu pintu 2.3.9+23958
- Wilayah B Pengaturan Ekstensi & Sumber satu pintu 2.3.9+23958
- Wilayah A splash/home/nav/bahasa (ulasan video owner) 2.3.8+23957
- Extension komunitas vc23956: dialog peringatan wajib sebelum pasang (bukan resmi Hutatsu, risiko keamanan/konten, nama+penandatangan+repositori, Lanjut/Batal pilihan pengguna, Batal nol pasang) di katalog komunitas + Mihon/Aniyomi/IReader/Tsundoku, gerbang signer DEX R52 tetap (beda/tak terbaca ditolak, TOFU konfirmasi), pin vc gate 23955->23956 (node-b)
- Fix Release vc23955: escape unicode key.properties di release.yml (SyntaxError \u), pin vc gate 23954->23955

Usulan versi rilis berikutnya: **2.4.0** (MINOR — banyak fitur baru
yang kompatibel, tanpa perubahan yang memutus kompatibilitas).
Build internal saat ini: 2.3.7 (version code naik pada tiap
build internal; nomor final rilis mengikuti urutan merge).


### Added
- Rotasi TestingBot vc23954: retry UI source/screenshot/tap saat sesi UiAutomator2 kosong sesaat (run 52053785324 Home tampil tapi source blank), pin vc gate 23953->23954 (node-c3)
- Rotasi TestingBot vc23953: script uji perangkat nyata diperluas (splash logcat Firebase/MediaKit, Home, Detail, Play benar-benar diputar, dashboard Musik, pasang extension Mihon keiyoushi tanpa snackbar signer), perangkat nyata didahulukan dari emulator, pin vc gate 23952->23953 (node-c3)
- Rotasi RELEASE-GATE vc23952: musik EA2 seksi kosong tampil dengan empty state jujur (Lanjut dengar/Favorit/Playlist/Riwayat tidak disembunyikan), pin firebase_r60 ke decode raw-JSON-atau-base64 fail-hard release.yml, regenerasi golden p0 downloads sesudah token J Deep Ocean, pin vc gate 23951->23952 (node-b3)
- Rotasi RELEASE-GATE vc23951: pin vc final_release_gate+device_test_gate 23933->23951, testingbot.yml checkout persist-credentials dalam window gate AY5, platform-static 119->118 (tv_keyboard_bridge ke seam PlatformInfo), force-unwrap 2353->2350 (apple_tv/final_release_gate/watch_next_channel, baseline tidak naik) (node-b2)
- Rotasi RELEASE-GATE vc23950: tema/kontras Deep Ocean — detailMutedText sky #86ACC8 (5.56:1 di surface2, AA), poster_palette tint dari defaultBg #04121F, pill Connect to TV textPrimary #F0F9FF, golden history+detail-komik diregenerasi (box3)
- Rotasi Release vc23949: goldens diregenerasi di runner CI sesudah token warna J Deep Ocean vc23945 (95 PNG; workflow Regenerate goldens 52023248043 generate+verify hijau, push bot ditolak ruleset GH013, diteruskan via API)
- Rotasi P0 vc23948: Mihon signer keiyoushi tidak lagi diblokir — ApkTrust selalu minta GET_SIGNATURES+GET_SIGNING_CERTIFICATES untuk arsip APK (signingInfo null di Android 13/API28-29 tanpa itu), fallback signer lineage terakhir/signatures; signer beda tetap hard-reject (node-b)
- Rotasi Tema vc23945: token warna J Deep Ocean (bg/surface/surface2/teks/aksen sky) pilihan owner 27 Des 2026, hanya token (box3).
- Rotasi P0 vc23944: dialog plugin label sumber manusiawi tanpa host-path mentah (node-b3)
- Rotasi P0 vc23943: Musik tombol play radio, subjudul fallback, seksi kosong disembunyikan (node-b2)
- Rotasi P0 vc23941: boot splash tanpa dobel gagal, progress tidak mundur, google-services raw-base64 (node-b)
- Rotasi AY134 vc23939: LanAddress validasi oktet RFC1918 + Host header + batas port (node-b3).
- Rotasi AY126 vc23938: qualityHeight tidak membaca codec x264, formatApproxBytes promosi rounding (node-b2).
- Rotasi AY130 vc23937: backup payload tahan BOM UTF-8, version string, kunci bundle non-string (node-b).
- EXT-VIDEO vc23935 (mekanisme extension Hutatsu baru ke lama, perintah
  owner 27 Des 2026): extractor Blogger baru menyelesaikan embed
  blogger.com/video.g Samehadaku/Anoboy menjadi stream MP4 googlevideo
  langsung (dedupe first-per-itag, header Referer wajib); provider
  streaming bawaan tidak lagi menyerahkan halaman embed ke mpv
  (throw no playable sources, failover jujur); AllAnime stream langsung
  di-bundle+di-seed sebagai sumber streaming bawaan; preload QuickJS
  host Linux dari Hutatsu baru agar test JS jalan di fleet.
- Rotasi RB6 vc23918 (di atas CI-fix vc23916): stack lemon siklus131-346 digabung ke
  main, session_wipe gabungan timeout per wiper + paralel.
- Rotasi RB5 vc23915: stack plum+box1 siklus119-336 digabung ke
  main, termasuk perbaikan launch background (bitmap PNG
  foreground torii, bukan adaptive icon) agar aplikasi tidak
  crash saat dibuka.
- Rotasi RB4 vc23914: stack durian siklus103-264 + yuzu
  siklus103-308 (notify/privacy/session_wipe timeout per wiper,
  semantic reco, audio track kind, subtitle font guard) digabung
  ke main; pin version code diselaraskan ke 23914.
- Rotasi RB3 fix vc23913: hang guard step Test CI 60->90 min dan job
  guard 105->150 min (run 51735421697 timeout di suite sehat sesudah
  gate jarum295 masuk); pin version code diselaraskan ke 23913.
- Rotasi RB3 vc23912: stack plantain+luna siklus96-294 (airing
  partial fail-closed gap Cn/format, gate README jarum s.d.295)
  digabung ke main; pin version code diselaraskan ke 23912.
- Rotasi RB6 vc23901: stack lemon s.d. siklus130 (arsitektur
  modul, keamanan AY, cabut gate Kids seam plugin/Echo), reader
  siklus95, dan repositori bawaan Hutatsu digabung ke main.
- Repositori bawaan Hutatsu untuk anime/film/komik/novel kini
  ditanam sekali saat pertama jalan (label Hutatsu, sumber anime +
  film terpasang aktif); Stremio bukan lagi bawaan/default dan
  seed metadata bawaannya dicabut (instalasi manual tetap bisa).
- Pengaturan terjemahan satu pintu: instance translator milik
  pengguna, riwayat terjemahan per profil, terjemahan bab novel,
  dan OCR manga dengan confidence/urutan baca; metadata EPUB
  jujur dan katalog OPDS baca-saja.
- Impor font novel tervalidasi, tema AA kustom, pencarian dan
  scrub cepat daftar isi, serta lembar pilihan teks mode halaman.
- Layar dukungan kanonik tunggal dengan persetujuan yang persis
  payload kirimnya, dan lokalisasi auth/profil/settings/backup
  ke 12 bahasa.
- Echo hidup dari instalasi segar: radio bawaan Radio Browser
  (katalog, cari, filter, paging, fallback mirror, putar
  tamu) dan audiobook LibriVox (katalog, cari, paging, bab,
  unduh offline, putar, hapus) di dashboard, mini-player,
  dan player penuh; lirik LRCLIB cocok artis non-Latin,
  beraksen, dan judul bersufiks versi/remixer tanpa salah
  pasang; gate umur dihapus total dari Echo.
- Logo torii resmi di ikon aplikasi, iOS/tvOS, dan artefak
  IPA unsigned; sistem ikon lama dihapus.
- Penyimpanan lokal terverifikasi tulis/baca/hapus
  (Hive/prefs/secure/download) dengan tile kesehatan jujur;
  ekspor-impor backup lokal terverifikasi dan scrub kredensial
  ekspor diperkeras; unduhan offline terverifikasi
  tulis/baca/hapus dan pusat unduhan tanpa gate umur.
- Ekstensi komik bawaan hidup dari instalasi segar: katalog,
  detail, chapter, dan halaman nyata dari MangaDex, MangaKatana,
  MangaGoku, MangaPill, MangaSushi, MangaRead, MangaFreak,
  Mgeko, dan Comizy; unduh chapter offline, bookmark halaman,
  resume posisi baca, dan riwayat tersambung ujung-ke-ujung.
- Detail Streaming/Komik/Novel tidak lagi terblokir gate umur:
  profil tamu/belum termuat tetap melihat detail; gate umur
  dihapus total dari permukaan Detail.
- Ekstensi film bawaan hidup dari instalasi segar: katalog,
  cari, jelajah genre/negara/tahun, pagination, film terkait,
  dan metadata detail (sutradara/pemeran/durasi/negara) dari
  situs sumber nyata; server film tersambung ke player
  (embed WebView jujur, stream langsung player internal).
- Ekstensi novel bawaan NovelBin hidup dari instalasi segar:
  Home Novel langsung katalog, cari + pagination, jelajah
  genre, daftar urut + filter status, halaman penulis, detail
  + daftar chapter, baca offline unduh chapter, bookmark dan
  riwayat; katalog novel TV dengan fokus D-pad.
- Fitur layar Perpustakaan, Reader, Detail, dan Pusat Unduhan di
  bawah kini masuk build internal terbaru.
- Pilih massal Perpustakaan (ponsel) hidup lagi: tekan lama poster
  masuk mode pilih, ketuk untuk memilih, bilah massal pilih-semua/
  tambah ke kategori/hapus massal terkonfirmasi; daftar pintar
  (koleksi pintar) tetap, gate umur dihapus dari gate massal.
- Scrubber Reader + bookmark/catatan halaman kini berbahasa penuh
  12 bahasa dan tidak lagi diblokir gate umur; gate identitas/
  incognito (sesi saja) tetap.
- Matriks episode × sumber di Detail kini bisa diketuk pada sel
  episode tercek (ponsel) untuk membuka episode itu lewat jalur
  buka existing; TV tetap informasional tanpa fokus D-pad.
- Pusat Unduhan kini berbahasa penuh 12 bahasa (judul antrean, seret
  prioritas, perkiraan ruang, alasan gagal, pesan blokir) dan tidak
  lagi diblokir gate umur; gate identitas/incognito tetap fail-closed.
- MB10 pair-tv satu jalur resmi diperkeras: validasi kode/
  secret/blob sebelum query, consume atomik anti double-collect;
  betaseries-oauth menolak code ber-whitespace/kontrol, timeout
  tukar 10 detik, cap token. Deploy Edge Function = gerbang.
- MB2 katalog global: fallback lokal riwayat perangkat saat
  Algolia belum terkonfigurasi/tergerbang/gagal/kosong, label
  jujur "di perangkat ini", nol jaringan; Algolia live tetap
  menunggu provisioning index + search-only key owner.
- MB7 translator cache: fallback endpoint Google dihapus total
  (Google dilarang), terjemahan hanya lewat rantai translator
  owner + cache proxy bersama `TRANSLATOR_CACHE_PROXY_BASE_URL`
  (token tetap di proxy, kunci hash saja); tanpa konfigurasi
  gagal jujur dan baris subtitle asli dipertahankan.- Aturan state/DI dan inventaris Hive kini tertulis di
  `docs/STATE-DI-HIVE.md`: pola mana untuk apa (Cubit/Bloc vs
  `ChangeNotifier` vs `ValueNotifier` vs `setState`), GetIt hanya
  composition root/batas modul dengan constructor injection
  sebagai bawaan, dan inventaris 121 box Hive beserta pemilik
  deklaratifnya. Gate ratchet baru mengunci lookup GetIt,
  `setState`, dan akses `Hive.box` langsung di luar
  store/repository agar hanya turun, serta menggagalkan box baru
  tanpa inventaris atau deklarasi pemilik. Box `content_mode`
  kini punya konstanta pemilik `ContentModeCubit.boxName`.
- Test karakterisasi wilayah tipis: halaman orang (AniList/TMDB),
  opt-in presence watch-party, registry remote TV companion,
  tokenizer HTML novel untuk TTS, permukaan plugins tanpa
  override, serta ref/sanitizer/mapping/katalog adapter
  Hayase, IReader, Kotatsu, Nuvio, Seanime, Tsundoku, dan
  ekstensi klaster A/B — 61 test baru memin perilaku nyata
  termasuk input rusak dan kegagalan best-effort.
- CI Apple + native: workflow baru `apple-build.yml` membangun iOS
  release tanpa codesign di runner macos tiap malam + manual (probe
  tvOS manual sampai toolchain flutter-tvos dipin), dan
  `native-tests.yml` menjalankan unit test Android
  (`testDebugUnitTest`), harness JS (`js_harness/`), serta test
  Python `server/sync/` di tiap push/PR. Workflow
  `regenerate-goldens.yml` kini mencakup semua file pemilik golden
  (companion, logo, detail, matrix, Alchemist), dijaga gerbang
  `ci_apple_native_gate_test.dart`.
- Observability Worker kini sebagai kode: satu event terstruktur
  per request (kelas rute, status, transform, negara/colo/ASN,
  sidik jari IP ber-salt opsional; tanpa IP mentah, header, query
  string, atau path tak tervalidasi) ke Workers Logs dan, bila
  dikonfigurasi, dataset Axiom, lengkap dengan query/monitor
  dashboard Grafana dan runbook aktivasi. Tanpa konfigurasi =
  console-only, penyajian tidak berubah; anti-abuse rate-limit
  yang sudah ada tetap berjalan sebelum pekerjaan R2 apa pun.
- iOS share-target adoption foundation: rules for a possible
  future `receive_sharing_intent` adoption. Nothing is configured
  by default, so the native Share Extension keeps handling shares
  unchanged; an open gate without the exact pin, verified licence,
  offline resolve, value over the native extension, owner App
  Group, device test, or with both extensions live is refused
  whole, and the extension stays offline with capped payloads.
- Fondasi kebijakan efek shader UI: registry efek tertutup
  (backdrop hero, dissolve transisi, shimmer poster) dengan
  path aset fragment deterministik milik aplikasi, shader
  pengguna/ekstensi/server dan aset video existing ditolak,
  fallback statis wajib saat muat/kompilasi gagal atau
  perangkat lemah, reduced motion menurunkan efek beranimasi,
  konten sensitif yang diburamkan tidak disampling aslinya,
  loop ambient hanya saat terlihat/foreground dan berhenti
  saat hemat baterai, anggaran durasi dan skala resolusi
  sampler terbatas, uniform allowlist tanpa judul/URL/token/
  identitas, dan gerbang adopsi plugin shader tertutup sampai
  pin exact terbukti resolve, lisensi terverifikasi,
  pendaftaran aset ditinjau, fallback/reduced motion/golden
  teruji, serta uji perangkat kelas bawah/TV lolos.
- Fondasi kebijakan tugas latar terjadwal iOS: registry tugas
  tertutup yang sama dengan Android dengan identifier BGTask
  deterministik yang tidak menabrak identifier existing, tipe
  refresh hanya untuk fetch kecil dan processing wajib jaringan
  untuk update ekstensi, batas paling awal 15 menit–7 hari tanpa
  klaim jadwal tepat karena OS yang memutuskan, anggaran kerja
  per tipe dengan expiration handler wajib menyelesaikan tugas,
  input tugas allowlist tanpa URL/judul/token/identitas profil,
  gate identitas/incognito/opt-in menahan atau membatalkan
  jadwal, dan gerbang adopsi plugin penjadwal tertutup sampai
  pin exact yang sama dengan Android terbukti resolve, lisensi
  terverifikasi, identifier plist dan registrasi AppDelegate
  ditinjau, migrasi identifier existing dan callback headless
  ditinjau, serta uji perangkat iOS lolos.
- Fondasi kebijakan tugas latar terjadwal Android: registry tugas
  tertutup (cek episode, cek update ekstensi, sync cloud) dengan
  nama unik deterministik yang tidak menabrak worker native
  existing, periodik minimal 15 menit, update ekstensi periodik
  wajib jaringan unmetered, backoff dan percobaan ulang terbatas
  hanya kegagalan transien, input tugas allowlist tanpa
  URL/judul/token/identitas profil, gate identitas/incognito/
  opt-in menahan atau membatalkan jadwal, dan gerbang adopsi
  plugin penjadwal tertutup sampai pin exact terbukti resolve,
  lisensi terverifikasi, migrasi worker native dan callback
  headless ditinjau, serta APK universal utuh.
- Fondasi kontrak channel Cast/PiP: metode dan kontrol tertutup
  persis yang ada di tiga channel dua arah, handshake versi
  protokol menolak peer lebih tua/lebih baru, argumen muat media
  tervalidasi (URL tanpa kredensial tertanam, MIME dan format
  segmen tertutup, header tanpa CR/LF, subtitle hanya VTT, posisi
  dalam batas), judul/poster hanya menyeberang saat gate
  presentasi terbuka, event dan kontrol balik tervalidasi
  bentuknya, pesan error tanpa URL/nilai sensitif, dan gerbang
  adopsi generator kontrak bertipe tertutup sampai pin exact tiga
  sisi sama, resolve terbukti, dan hasil generate ditinjau.
- Fondasi kontrak channel loader ekstensi: metode dan kode error
  tertutup persis yang ada, handshake versi protokol menolak peer
  lebih tua/lebih baru, argumen tervalidasi (identity, path di
  bawah root internal tanpa kabur, nama kelas sah), pesan error
  tanpa path/hash/identity, dan gerbang adopsi generator kontrak
  bertipe tertutup sampai pin exact dua sisi sama, resolve
  terbukti, dan hasil generate ditinjau.
- Fondasi gerbang penerapan migrasi server produksi: rencana
  migrasi hanya boleh jalan dengan persetujuan pemilik yang terikat
  sidik jari rencana persis, backup segar yang restore-nya sudah
  diuji, dan dry-run lulus untuk rencana yang sama; versi ganda,
  urutan versi salah, dan checksum yang berubah dari yang sudah
  terpasang memblokir, migrasi destruktif butuh pengakuan eksplisit,
  dan verifikasi sesudah penerapan memutuskan selesai, rollback,
  atau perbaikan maju saja. Belum ada migrasi produksi yang
  diterapkan; penerapan tetap menunggu perintah pemilik.
- Fondasi antrean pekerjaan server (pgmq di Postgres/Supabase):
  kontrak jenis pekerjaan tertutup, amplop berplafon ukuran dengan
  kunci idempotensi berbentuk token buram (data pribadi tidak bisa
  menjadi kunci antrean), percobaan ulang ber-backoff deterministik,
  dead-letter sesudah anggaran percobaan habis, dan pernyataan SQL
  berparameter yang tidak pernah menyisipkan payload ke teks SQL.
  Belum ada migrasi atau pekerja produksi yang diaktifkan; itu
  tetap menunggu gerbang penerapan migrasi dan perintah pemilik.
- Sesi panjang (menonton/membaca/Echo berjam-jam) kini dipantau
  pertumbuhan memorinya secara lokal di perangkat: sampel berkala
  yang sangat terbatas ukurannya menilai apakah memori tumbuh
  terus-menerus seperti kebocoran atau tetap stabil, dan ringkasan
  angkanya ikut log diagnostik yang dibagikan pengguna sendiri
  saat melapor. Tidak ada judul, tautan, atau data akun yang
  dicatat, dan tidak ada yang dikirim ke server.
- Kanal dukungan dalam aplikasi (Pengaturan > Tentang > Dukungan):
  pilih kategori, tulis catatan, pratinjau konteks versi/perangkat
  yang akan dikirim, dan beri persetujuan eksplisit sebelum log
  diagnostik meninggalkan perangkat; tanpa persetujuan laporan hanya
  dibagikan sebagai teks oleh pengguna sendiri. Laporan crash kini
  juga punya saklar persetujuan di Pengaturan > Privasi yang
  menghentikan pengumpulan seketika dan dihormati saat boot.
  Tersedia dalam 12 bahasa.
- Pencarian semua sumber kini punya grup **Katalog global** di
  atas hasil per sumber, untuk judul yang mungkin terlewat semua
  sumber. Grup ini hanya tampil bila katalog global memang
  terkonfigurasi pada build; tanpa konfigurasi itu tidak ada
  grup, tidak ada panggilan jaringan, dan layar pencarian persis
  seperti sebelumnya. Mode incognito dan identitas yang belum
  termuat juga tidak pernah mengirim kueri ke katalog.
  Tersedia dalam 12 bahasa.
- Bila aplikasi mati di tengah menonton/membaca (mis. sistem
  membunuh proses), peluncuran berikutnya menawarkan melanjutkan
  sesi persis yang terputus: antrean episode/bab yang sama pada
  posisi/halaman yang sama. Menolak tawaran atau keluar sendiri
  dari pemutar/pembaca menghapus snapshot sesi; mode incognito
  tidak pernah menulis atau membacanya.
- Pengaturan Gaya Subtitle (Player > Subtitle > Gaya) kini
  pratinjaunya benar-benar langsung untuk semua kontrol: contoh
  teks bergerak mengikuti slider posisi (atas/tengah/bawah) dengan
  pemetaan yang sama persis seperti subtitle di video, selain
  ukuran, warna, dan latar yang sudah tampil apa adanya, dan
  pratinjau tetap terlihat saat daftar kontrol digulir. Untuk
  profil Anak, mode incognito, atau identitas yang belum termuat,
  gaya terkunci: pratinjau tetap menunjukkan gaya saat ini, tetapi
  tidak ada perubahan yang disimpan dan font tidak diunduh.
  Tersedia dalam 12 bahasa.
- Statistik kini punya lapisan visual: heatmap aktivitas 26
  minggu terakhir, bar durasi per minggu (12 minggu), dan bar
  genre teratas. Waktu tercatat dan perkiraan tetap terpisah dan
  berlabel di setiap angka (bar bertumpuk solid/pudar), datanya
  dari ledger lokal per profil yang sama dengan angka statistik
  lain — tanpa jaringan, tanpa judul apa pun di lapisan visual,
  jadi aman untuk profil Anak dan incognito.
- Tab Episode di Detail kini punya matriks ketersediaan episode ×
  sumber: baris episode yang sudah tercek, kolom sumber stream yang
  diketahui (termasuk kolom Unduhan untuk episode yang sudah
  terunduh), dan tiap sel menunjukkan tersedia atau tidak ada di
  hasil resolve beserta bahasa subtitle dan audio (jenis +
  bahasa) yang benar-benar dikirim sumber itu. Datanya hanya dari
  resolve prefetch dan unduhan selesai yang sudah ada — tanpa
  fetch/probe baru; episode yang belum dicek ditandai belum
  diketahui (bukan tidak tersedia), metadata yang tidak dikirim
  sumber tampil belum diketahui, dan matriks mengikuti gerbang
  yang sama dengan matriks subtitle (profil Anak, incognito,
  identitas belum termuat, dan saklar NSFW menutupnya). Berlaku
  di HP dan TV (TV membatasi jumlah kolom dan menghitung sisanya).
- Reader manga kini punya scrubber dengan pratinjau thumbnail
  halaman saat digeser, penanda titik halaman yang ditandai di
  jalur scrubber, serta bookmark dan catatan per halaman dari
  bilah bawah (daftar tanda bisa diketuk untuk melompat, catatan
  bisa diubah/dihapus). Bookmark dan catatan tersimpan per
  profil; profil Anak dan identitas yang belum termuat tidak
  bisa membaca atau menulis tanda (fail-closed), sedangkan mode
  incognito dan buka intip (peek) hanya menyimpan tanda selama
  sesi reader dan tidak pernah menulisnya ke disk. Catatan yang
  tersimpan tidak membawa judul, sampul, atau URL halaman.
- Pusat Unduhan di tab Unduhan: antrean tunggu tampil urut
  prioritas dan bisa diseret untuk mengatur urutan unduhan
  berikutnya (yang sedang berjalan tidak diinterupsi),
  perkiraan ruang yang masih dibutuhkan antrean dengan ukuran
  tak diketahui dinyatakan terpisah, grup judul yang belum
  selesai, serta alasan gagal dan tombol coba lagi per item
  tanpa membuka detail judul. Panel ini fail-closed untuk
  profil Anak, mode incognito, dan identitas belum termuat,
  dan unduhan milik profil lain tidak ditampilkan.
- Permukaan Plugins di Settings menyatukan 16 jenis plugin
  (player, reader, metadata, ekstensi, sync, tracker, lirik,
  rekomendasi, unduhan, cast, tema, aksesibilitas,
  backup/impor, notifikasi, pencarian, keamanan profil) dalam
  satu daftar deklaratif dengan status jujur per jenis: hanya
  inti deklaratif plugin ekstensi yang siap di build ini,
  jenis lain dinyatakan belum tersedia. Kode plugin tidak
  pernah dijalankan dan plugin tidak menerima kredensial;
  profil Anak, mode incognito, dan identitas belum termuat
  tidak melihat daftar plugin (fail-closed).
- Danmaku impor lokal kini tersambung ke payload channel player
  native TV (AVPlayer/nativeExo): item dari berkas user yang sama
  dikirim ke renderer native lewat channel perangkat yang sama,
  dengan gate fail-closed utuh dicek segar di Dart (identitas
  termuat, bukan profil Anak, incognito mati, opt-in + pengakuan
  hak tercatat, toggle 18+). Gate tertutup, ganti episode, atau
  ganti profil berarti nol komentar di native dan impor dibuang;
  tidak ada jaringan, unggahan, atau log teks, dan registry
  provider danmaku produksi tetap kosong.
- Danmaku impor lokal kini mengikuti sesi Cast: saat cast aktif
  komentar melayang mengikuti posisi receiver TV (interpolasi
  antar-event, beku saat pause/buffering/connecting, anti-burst
  sesudah seek di TV dan disconnect), bukan posisi lokal yang
  di-pause. Gate Anak/incognito/identitas/opt-in/pengakuan hak/
  toggle 18+ tetap fail-closed, ganti episode/pemilik atau
  receiver error membuang jam, dan tidak ada teks komentar yang
  dikirim ke receiver. Registry provider danmaku produksi tetap
  kosong; yang disinkronkan hanya berkas impor user sendiri.
- Picker impor danmaku lokal di sheet Audio/Subtitle: user memilih
  berkas `.xml`/`.json` miliknya sendiri sesudah opt-in dan
  pengakuan hak eksplisit; gate profil Anak/incognito/identitas/
  toggle 18+ fail-closed dicek sebelum picker dibuka dan sesudah
  picker kembali, berkas tetap di perangkat untuk sesi episode ini
  saja (tidak diunggah, tidak disimpan), dan impor terikat identitas
  pemilik sesi.
- Two-factor authentication (TOTP) through Supabase Auth:
  enroll from the account screen with a QR code and one-time
  secret, a code required at every sign-in (password,
  provider, TV pairing and reconnect included; cancelling
  signs the first-factor session out), and turning it off
  requires the password plus a current code. Kids profiles,
  incognito and unloaded identities cannot change factors.
  The feature stays honestly unavailable until TOTP is
  enabled in the Supabase dashboard.
- Auth guards for Supabase sign-in: Cloudflare Turnstile
  captcha wiring that stays off until the owner configures it
  (fail-closed, fresh single-use token per attempt), honest
  rate-limit messaging with a client-side attempt cooldown,
  and account actions to sign out other devices or everywhere.
  See `SUPABASE-S2.md`.
- Provider sign-in through Supabase Auth (Apple, Discord,
  GitHub, Twitch, X), config-driven and fail-closed: buttons
  appear only for providers the owner has enabled in the
  Supabase dashboard, returning through
  `hutatsu://auth-callback`. Email/password sign-in and TV
  pairing are unchanged. See `LOGIN-PROVIDER.md`.
- Android share-target adoption foundation: rules for a possible
  by default, so the native Android share target keeps handling
  shares unchanged; an open gate without the exact pin, verified
  licence, offline resolve, value over the native target, device
  test, or with both handlers live is refused whole, and payloads
  stay text/URL-only, capped, and never logged.
- Public-asset UI seam foundation: rules for a future wiring of
  placeholder covers, extension icons, and OG/share images to the
  public-assets Worker. Nothing is configured by default, so UI
  surfaces keep using bundled assets unchanged; an open gate with
  a bad origin (workers.dev only, no custom domain), a surface/key
  mismatch, or a bad cache window is refused whole, incognito
  never fetches remotely, and failure fallbacks are fixed.
- Managed-extension index publish foundation: rules for a future
  R2/KV index publish. Nothing is configured by default, so no
  publish is attempted and the bundled catalogue is unchanged
  until the owner provisions the server secrets and signing key;
  a half-finished activation is refused instead of publishing
  partially, secrets are referenced by name only, the origin is
  workers.dev only, an empty public-key pin registry refuses an
  open gate, community packages stay quarantined and unverified,
  publish is monotonic with rollback only to the exact previous
  manifest, and republish falls due before the signed index
  expires.
- Turnstile activation foundation: rules for a future Cloudflare
  Turnstile challenge on sign-in, sign-up, password reset and
  email resend. Nothing is configured by default, so no challenge
  is required and login is unchanged until the owner provisions
  the widget and server secret; a half-finished activation is
  refused instead of silently dropping the challenge, the secret
  is referenced by name only and never reaches the client, test
  keys and wildcard or IP hostnames are refused in production,
  tokens are single-use and short-lived with replay detected
  from hashes only, and a verification answer for another
  hostname or action is refused even when it says success.
- Transactional email foundation: rules for a future custom SMTP
  setup for verification and password-reset mail. No provider is
  approved by default, so nothing can send until the owner picks
  one; Resend and Google mail hosts are refused, sending must use
  a provider subdomain with SPF/DKIM/DMARC and TLS, credentials
  are referenced by secret name only, requests never reveal
  whether an account exists, action tokens are single-use and
  stored only as hashes, links keep tokens out of query strings,
  and templates cannot carry tracking pixels or leak account
  data.
- Semantic recommendation foundation: rules for a future
  vector-based recommendation rail. No embedding model is
  approved by default, so nothing can run until the owner picks
  one; only catalog metadata may ever be embedded (never history,
  reviews or queries), personal seeds need explicit opt-in and a
  signed-in non-incognito session, incognito blocks it entirely,
  vectors are validated and never returned to the client, ranking
  is deterministic with a per-franchise cap, and any block falls
  back to the existing non-semantic rails. No index, model, screen
  or production change yet.
- Postgres full-text catalog search foundation: query rules for a
  future catalog index. Raw user text is tokenized and rebuilt into
  a validated tsquery (typed operators are punctuation, never
  syntax), empty queries are blocked instead of falling back to a
  wildcard scan, field weights rank title above synopsis, ordering
  is deterministic with keyset pagination, and the raw query is
  never logged (nothing at all in incognito). No migration, screen
  or production change yet.
- On-device subtitle translation foundation: routing rules for
  translating subtitle cues locally once a language model is on
  the device. Cue text may leave the device only on the explicit
  online-fallback route (its own opt-in, never in incognito);
  model downloads need consent, are blocked in incognito, and
  defer on metered connections while data saver is on; a ready
  model works in every mode. No engine, dependency or screen
  uses it yet; activation waits for the owner ABI decision.
- Guest mode foundation: a signed-out guest session is local-only
  by construction (no sync, backup, social or account surfaces),
  upgrading into a real account never overwrites account data
  (colliding keys keep the account value and are reported), and
  abandoned guest buckets get a conservative orphan-cleanup plan
  that never deletes on doubt. No screen or sign-in flow uses it
  yet; activation waits for the owner decision.
- Personal API token foundation (read-only): tokens for reading
  your own library, history, favorites, collections and stats
  can be issued, verified, revoked and purged with the secret
  shown once and only its SHA-256 hash stored, a mandatory
  expiry of at most one year, and no write scope in existence.
  No server or screen uses them yet; that wiring waits for the
  owner security decision.
- Echo personal radio: one tap in the music library builds a
  local station from your favorites and listening history,
  widened with tracks already in your playlists. It is
  assembled on-device with no network and no randomness,
  keeps artists from repeating back to back, and never
  builds under incognito or without a favorite/history seed.
- Flake determinism gate for the test suite: CI can no longer
  mask flakes with retry, exclude or continue-on-error, unseeded
  Random stays at zero, and wall-clock dependence (DateTime.now,
  Stopwatch, real delays) is inventoried per file as an exact
  ratchet. Proven flakes stay running in a registry instead of
  being quarantined with skip.
- Incident runbook in the repository (docs/RUNBOOK-INSIDEN.md):
  severity levels, detection, per-component triage for Supabase
  Auth, the sync and keep-alive Workers, the extension index,
  the website and its landing mirror, plus communication,
  recovery and postmortem rules tied to the public status page
  and its seven monitors. A gate test keeps the status URL in
  step with site/README, the monitor list complete, and secret
  patterns and forbidden providers out of the runbook.
- Public documentation now matches the app it describes: the
  README one-tap source suggestion count is corrected from 79
  to the 88 curated suggestions actually bundled, and the
  extension ecosystem table now also lists Kotatsu, Shosetsu,
  Hayase and Echo. A new documentation-claims gate test keeps
  the README numbers (suggestions, interface languages, Stremio
  directory size), ecosystem names, Dart SDK claim, brand
  assets, project tree and license claim in step with the code,
  so the public page cannot silently drift again.
- Internal quality gate for oversized source files: the 35
  hand-written Dart files over 1,500 lines are now inventoried
  with a ratchet test, so none of them can grow further and no
  new oversized file can appear without an explicit decision.
  Generated localization and code-generation output are excluded;
  the already-queued splits of the largest files are unaffected.
- Open-format export in Backup & Restore: your selected data as a
  plain JSON file plus one CSV table per collection (My List,
  history, reading progress, list status), saved to
  Downloads/Hutatsu and readable by any spreadsheet or script
  without Hutatsu. Passwords, tokens and other credential fields
  are left out and counted, and spreadsheet formulas hidden in
  titles are neutralised so an exported file cannot run anything.
- Home rails are personal per profile: dragging or hiding a Home
  row now saves to the active profile's own arrangement for that
  layout, so one profile's Home no longer rearranges another's.
  The default profile keeps its existing arrangement untouched;
  other profiles start from the shipped arrangement and keep
  their own choices from there, and deleting a profile removes
  its arrangements with the rest of its data.
- Next-episode countdown widget: a home-screen widget answers
  "what airs next, and in how long" from the same gated
  snapshot rules as Continue Watching (title only on opt-in
  with a proven-safe source, never Kids, cleared on
  incognito or identity change; release subscriptions stay
  generic because they store no title). The countdown is
  recomputed natively from the stored release instant, so it
  stays honest while the app is closed.
- Apple native surfaces (iOS/tvOS) shed their remaining internal
  legacy naming: the tvOS asset-loader URL scheme prefix, the Up Next
  placeholder URL, subtitle-timing log tag, manga-translation OCR
  queue label and stale comments now say Hutatsu, and the companion
  QR scanner also accepts the current `hutatsu-remote` scheme.
  Channel, Bonjour and legacy deep-link names that Dart/Android
  still speak are unchanged until their paired rename lands.
- Push funnel + background receipt markers: broadcast push
  deliveries (foreground, tapped open, background/terminated)
  are now counted as one closed-enum Analytics event behind
  the same fail-closed gates as the Detail funnel — stage,
  outcome, route/image presence and a bucketed background
  count only, never title, body, message id or URLs. The
  background handler still stores no payload; it leaves a
  content-free receipt marker that the next gate-open sync
  counts or a definitively closed gate discards silently.
- One motion system (UR13): transition durations and curves now come
  from shared tokens, and one reduced-motion rule — platform reduced
  motion, the Appearance animation toggle, or TV — governs every
  animated surface. The home hero carousel no longer auto-advances,
  parallaxes, or depth-scales under reduced motion (manual swiping
  still works, artwork sits still), card entrances and poster/image
  fades honour platform reduced motion they previously ignored, and
  poster shared-element flights mount no Hero at all when motion is
  reduced.
- Spoiler shield (Settings > Appearance > Display, off by default): synopses of titles not started yet and stills/descriptions of unwatched episodes are blurred until tapped open, one item at a time; watched or in-progress items are never covered.
- Pratinjau fokus TV (UX23): membiarkan fokus D-pad beristirahat di
  kartu poster (Pencarian, Lihat Semua, Jelajahi Sumber, halaman
  orang, Daftar Saya) kini menampilkan pratinjau info senyap di atas
  poster — judul, tahun, skor, kualitas, dub, progres, dan genre yang
  sudah dibawa baris katalognya, tanpa suara, tanpa memuat trailer,
  dan tanpa mengambil detail dari sumber. Menahan OK pada kartu yang
  belum punya menu sendiri membuka menu konteks remote (Lihat Detail,
  Info untuk mematok pratinjau seketika, Tutup); menu bawaan layar
  seperti Daftar Saya tetap seperti sebelumnya, dan menutup menu
  mengembalikan fokus ke kartu yang membukanya.
- Ingatan fokus D-pad (UR15): menutup dialog dan lembar bawah inti
  (status daftar, info media, pelacak, kategori, bahasa, sumber,
  pemutar episode) serta kembali dari layar Detail kini mendarat
  tepat di kartu/ubin yang membukanya, bukan di elemen pertama di
  bawahnya. Hanya TV; posisi basi/tersembunyi/tertutup popup lain
  tidak pernah dipulihkan, dan telepon tidak berubah.
- Pesan kesalahan berbahasa manusia kini juga menutupi lobi
  Watch Party, lembar subtitle daring di pemutar, dan pemberitahuan
  layar sumber Hutatsu (pasang/perbarui/tambah/segarkan repositori,
  telepon + TV): kegagalan tidak lagi menampilkan teks mentah
  sistem/jaringan, melainkan kalimat terlokalisasi yang sama beserta
  tindakan pemulihannya. Pesan khusus subtitle (kunci API, kuota)
  dan profil utama tetap spesifik.
- Pesan kesalahan berbahasa manusia kini juga menutupi layar
  sumber (tab pembaruan), cadangan, dan daftar saya: kegagalan
  memperbarui sumber, memulihkan cadangan (awan, terenkripsi,
  dan berkas lama), otorisasi cadangan, dan menghapus dari
  daftar tidak lagi menampilkan teks mentah sistem/jaringan,
  melainkan kalimat terlokalisasi yang sama beserta tindakan
  pemulihannya. Pesan khusus kunci profil dan penolakan
  kepercayaan ekstensi tetap spesifik.
- Pesan kesalahan berbahasa manusia kini juga menutupi tab
  repositori Aniyomi/iReader/Mihon/Tsundoku/Kotatsu, layar
  sumber LNReader, dan Mangayomi (telepon + TV): kegagalan
  memuat repositori, memasang, dan menghapus tidak lagi
  menampilkan teks mentah sistem/jaringan atau kalimat
  Inggris tetap, melainkan kalimat terlokalisasi yang sama
  seperti CloudStream beserta tindakan pemulihannya.
- Pesan kesalahan kini berbahasa manusia: permukaan sumber
  CloudStream (telepon) tidak lagi menampilkan teks kesalahan mentah
  dari sistem/jaringan kepada pengguna. Kesalahan dipetakan ke
  kalimat terlokalisasi (12 bahasa) yang menyebut penyebab umum —
  luring, waktu habis, terlalu banyak permintaan, diblokir, tidak
  ditemukan, server bermasalah, data tak terbaca, penyimpanan, atau
  umum — beserta tindakan pemulihannya; teks mentah (yang bisa
  memuat URL/token) hanya tinggal di log.
- Inventaris kualitas kini dijaga gerbang ratchet: tiga test yang
  di-skip permanen (semuanya beralasan penanganan Cloudflare yang
  dimatikan owner), direktif penekan peringatan analyzer di kode
  aplikasi dan test, serta penanda TODO/FIXME yang saat ini nol,
  tercatat persis per berkas dan tidak boleh bertambah diam-diam.
  Daftar hanya boleh menyusut; penambahan apa pun menggagalkan
  suite sampai diputuskan secara eksplisit.
- Changelog dan kebijakan privasi kini ada di repo:
  `CHANGELOG.md` mengikuti Keep a Changelog + Semantic
  Versioning dengan bagian Unreleased teratas dan riwayat
  versi lama utuh di bawahnya, dan `PRIVACY.md` menjelaskan
  apa adanya data akun Supabase, layanan Firebase yang bukan
  auth (Analytics, Crashlytics, Remote Config, Messaging,
  App Check mode pantau, Performance) beserta sakelar
  opt-out-nya, data lokal, dan ekstensi pihak ketiga.
  Kontak privasi owner belum diisi dan ditandai jelas di
  dokumennya; aplikasi belum rilis stabil.
- Audit rilis akhir gagal tertutup: satu gerbang validator
  mengagregasi signing owner, APK universal tanpa ABI splits,
  uji perangkat, dan cutover platform menjadi verdict rilis
  stabil yang hanya lulus pada nol pemblokir untuk artefak
  persis — version code dan SemVer rilis yang sama, suite dan
  Analyze hijau pada head artefak, changelog bertanggal dengan
  riwayat utuh, workflow pin SHA, nol secret terlacak, klaim
  publik terverifikasi, artefak rollback dipertahankan, dan
  perintah owner eksplisit. Runbook audit menyertainya. Aplikasi
  belum siap rilis stabil: keystore owner, perangkat teruji,
  dan kanal rilis masih gerbang owner; debug-signed tidak
  pernah disebut rilis.
- Lirik sinkron LRCLIB kini tersambung ke pemutar penuh
  Echo: layar meminta lirik trek yang sedang diputar
  hanya saat gate profil/incognito/18+ terbuka
  (fail-closed, termasuk identitas belum termuat dan
  profil Kids — nol permintaan dan nol section saat gate
  tertutup), hasil terikat identitas trek sehingga lirik
  trek sebelumnya tidak pernah tampil di trek berikutnya,
  cache tidak hidup melewati ganti profil/incognito, dan
  keadaan memuat/tidak ditemukan/rate-limited/tidak
  tersedia ditampilkan apa adanya.
- Persiapan uji perangkat gagal tertutup: gerbang validator
  fakta-saja memastikan artefak yang diuji teridentifikasi persis
  (version code, satu aplikasi, APK universal tanpa ABI splits,
  signing debug yang tidak pernah diklaim rilis), aplikasi lama
  hanya hilang lewat uninstall manual, boot berhenti di ketukan
  Retry/Lanjutkan tanpa auto-Continue, dan gate
  Kids/incognito/NSFW tertutup rapat. Hasil uji dicatat per
  permukaan HP/TV/iOS dengan status jujur belum-diuji/gagal/lulus
  berbukti untuk version code yang sama; kegagalan tidak bisa
  dicuci jadi lulus dan suite server hijau tidak pernah cukup
  untuk menyebut perangkat lulus. Runbook urutan uji aman,
  rollback, dan gerbang owner menyertainya. Belum ada perangkat
  yang teruji.
- Panel cast AirPlay/DLNA/Chromecast jalur Dart murni kini
  tersambung ke pemutar (menu Lainnya → "Cast (AirPlay / DLNA /
  Chromecast)"), sebagai jalur tambahan terisolasi di samping
  cast bawaan yang tetap default: membuka panel tidak pernah
  memindai jaringan, discovery hanya atas ketukan eksplisit dan
  tidak pernah auto-connect, status perangkat ditemukan/tidak
  ditemukan/tidak diketahui dilaporkan apa adanya, sesi hanya
  dimulai dari pilihan perangkat eksplisit, dengan transport
  play/pause/seek ±10 detik dan disconnect. Perangkat fisik
  belum diuji.
- Persiapan cutover platform gagal tertutup: gerbang validator
  tanpa secret (fakta kehadiran saja) menolak cutover selama
  gerbang owner belum beres — login tetap Supabase dan Firebase
  bukan auth, signing rilis owner, domain + SMTP dengan flip
  konfirmasi email sebagai langkah terakhir, env vendor,
  Ekstensi Terkelola yang belum boleh disebut live selama rantai
  R2 dan index bertanda tangan belum segar, serta kebutuhan
  Apple. Runbook urutan cutover aman, rollback per permukaan,
  dan daftar gerbang owner menyertainya. Tidak ada konfigurasi
  live yang diubah dan tidak ada secret yang dipakai.
- Sumber lirik sinkron LRCLIB untuk Echo: klien fetch di
  hilir seam deklaratif yang ada, gate profil/incognito/18+
  fail-closed sebelum cache dan network (termasuk identitas
  belum termuat, profil Kids, dan trek eksplisit/unknown di
  bawah gate 18+), hanya lirik sinkron yang judul/artis/
  durasinya cocok (plain-only, instrumental, dan rekaman lain
  ditolak jujur), host resmi saja dengan redirect ditolak,
  timeout dan cap respons, 429 dihormati dengan cooldown
  tanpa retry, cache memori terbatas. Wiring ke pemutar
  belum disambungkan.
- Backup terenkripsi kini terhubung ujung ke ujung: ekspor meminta
  password dan menampilkan sidik jari SHA-256 berkas, restore
  mendekripsi menjadi kandidat belum teraplikasi yang hanya
  dipulihkan sesudah sidik jari persis diketik ulang di bawah cek
  profil segar non-Kids dan non-incognito. Ekspor plaintext turun
  menjadi opsi legacy berlabel eksplisit dengan konfirmasi
  peringatan; restore backup plaintext lama tetap bekerja di
  belakang gate profil yang sama. Password backup tidak pernah
  disimpan atau dilog, dan field berbentuk kredensial dikeluarkan
  di sumber saat ekspor terenkripsi.
- Widget layar utama: tile tambah widget Continue di Pengaturan
  kini menampilkan status widget terpasang yang jujur (memeriksa,
  tidak diketahui, atau jumlah terpasang — tidak diketahui tidak
  pernah ditampilkan sebagai nol), diperbarui saat kembali dari
  launcher, dan menyembunyikan tile di TV. Meminta pin tidak lagi
  diam: aplikasi menyatakan launcher sudah diminta dan widget
  belum terpasang sampai dikonfirmasi di sana. Profil Kids,
  incognito, dan pergantian identitas tetap fail-closed; iOS
  tetap memakai widget yang ada sampai provisioning App Group
  selesai.
- Lirik sinkron Echo tampil di pemutar penuh lewat seam
  `flutter_lyric` yang sudah ada: section hanya muncul
  bila resolusi lirik tervalidasi tersedia dan gate
  profil/incognito/18+ terbuka (fail-closed, termasuk
  identitas belum termuat dan profil Kids); tanpa sumber
  lirik section tidak ditampilkan sama sekali. Posisi
  mengikuti pemutar. Sumber lirik produksi belum
  disambungkan.
- Compile Kotlin native god file terbukti: skrip pemeriksaan
  compile mandiri untuk klaster pemutar Phone/TV/Main dan
  hampir seluruh kode native Android, plus perbaikan import
  anotasi media3 yang hilang di dua file induk pemutar.
  Perilaku aplikasi tidak berubah.
- Wiring planner Plugin Cast ke jalur cast Dart murni
  (`dart_cast`): profil target deklaratif (protokol
  Chromecast/AirPlay/DLNA, allowlist kontainer/subtitle, batas
  resolusi/fps/bitrate, HDR) kini dijalankan host lewat adapter
  cast yang sudah ada — discovery hanya untuk protokol yang
  dideklarasikan dan tidak pernah auto-connect, sesi hanya atas
  pilihan eksplisit ke perangkat hasil discovery yang cocok
  profil, transport play/pause/stop/seek lewat seam yang sama,
  dan label status melaporkan perangkat tak diketahui apa
  adanya. Cast bawaan tetap jalur default; permukaan UI player
  belum disambungkan dan perangkat fisik belum diuji.
- Persiapan compile Android loader ekstensi: skrip pemeriksaan
  compile Kotlin mandiri untuk gerbang kepercayaan DEX, agar
  loader terbukti tercompile dan ter-dex terhadap Android SDK
  36 bahkan di mesin yang tidak dapat menjalankan build Gradle
  penuh. Perilaku aplikasi tidak berubah.
- Katalog komunitas Mangayomi dan LNReader kini dapat disatukan
  menjadi satu daftar gabungan (Ekstensi Terkelola): entri kedua
  ekosistem terurut dalam satu model dengan jenis manga/anime/
  novel, duplikat persis digabung versi tertinggi, identitas
  ganda berkas kode berbeda ditolak keduanya, dan hitungan entri
  terbuang jujur per alasan. Label selalu belum terverifikasi,
  pasang hanya dari pilihan eksplisit pengguna, LNReader tanpa
  sinyal NSFW tetap di balik toggle 18+, dan mode Anak/
  incognito/identitas belum termuat melihat nol entri. Lapisan
  katalog saja: tidak ada kode ekstensi diunduh atau dijalankan,
  dan permukaan aplikasi belum disambungkan.
- Golden test Alchemist 0.15.0 (MIT, dev-only, dipin exact dan
  terverifikasi resolve): konfigurasi CI saja dengan font Ahem,
  teks ter-obscure, dan bayangan mati agar golden identik di semua
  mesin, plus golden pertama pill Up Next pemutar dalam dua
  keadaan hitung mundur. Tidak masuk aplikasi, perilaku aplikasi
  tidak berubah.
- Plugin TV remote/D-pad deklaratif: dokumen data saja yang
  dapat memetakan tombol remote ekstra (media/channel/warna/guide/
  info/page) ke daftar aksi host tertutup, meminta repeat tombol
  yang lebih lambat, dan meminta memori fokus/wrap tepi/highlight
  fokus yang lebih besar. Tombol inti OK/Back/panah tidak dapat
  di-remap atau dimatikan plugin, tidak ada aksi keluar/hapus/
  beli/buka-URL, repeat tidak pernah lebih cepat dari setelan
  pengguna, dan mode Anak/incognito/identitas belum termuat
  menutupnya sepenuhnya. Seam belum disambungkan ke handler
  tombol aplikasi, jadi perilaku aplikasi belum berubah.
- Uji E2E Patrol 4.11.0 (Apache-2.0, dev-only, dipin exact dan
  terverifikasi resolve) dengan smoke test gerbang boot di
  emulator: progres splash 0%→100% dan stage gagal yang berhenti
  menunggu ketukan Retry/Continue tanpa auto-continue, tanpa
  kredensial/konten/data pengguna. Workflow nightly emulator
  (schedule + manual, tanpa secret) dan runner native Android
  disiapkan; target UI-test iOS masih perlu dibuat sekali di
  Xcode, dan run emulator pertama menunggu merge/push.
- Angka badge ikon aplikasi (launcher) dari paket
  `app_badge_plus` 1.4.0 (MIT) yang dipin exact, di belakang
  seam host fail-closed: angkanya hanya dari total notifikasi
  yang belum dilihat yang sama dengan lonceng di dalam
  aplikasi, dibatasi 99. Permukaan aplikasi belum
  disambungkan, jadi perilaku aplikasi belum berubah dan badge
  belum muncul di perangkat.
- Overlay danmaku (komentar melayang) di player kini memakai paket
  `canvas_danmaku` 0.3.4 (MIT) yang dipin exact dan terverifikasi
  resolve, di belakang seam fail-closed: mati secara default dan
  hanya tampil setelah opt-in eksplisit, mode Anak/incognito dan
  identitas yang belum termuat menutupnya sepenuhnya, judul dewasa
  atau yang statusnya tidak diketahui hanya tampil dengan toggle
  18+, jumlah komentar aktif dibatasi, teks dibersihkan dan tidak
  pernah dicatat ke log, dan lapisannya ikut pause bersama player.
  Wiring provider kini tersambung ke identitas episode, posisi,
  pause, dan seek player dengan failover serta batas output yang
  fail-closed; registry produksi masih kosong sampai sumber nyata
  dipilih. Tombol pengaktifnya kini ada di Pengaturan → Pemutaran
  dan sebagai tombol cepat di player (panel Lainnya, serta kontrol
  yang bisa diatur posisinya di bar player; default mati dan
  tersembunyi dari bar sampai ditempatkan sendiri, tidak bisa
  diaktifkan dari profil Anak, mode incognito, atau sebelum
  identitas termuat, dan selalu bisa dimatikan). Di TV, tombol
  danmaku kini ada di bar kontrol D-pad player Flutter dan overlay
  yang sama terpasang di player TV ExoPlayer (jalur platform-view),
  dengan gerbang Anak/incognito/identitas/18+ yang sama; player TV
  native dan Apple TV belum mendapat overlay ini.
- Refresh rate Android kini meminta mode tercepat pada resolusi
  aktif yang sama (`flutter_displaymode` 0.7.0, MIT, dipin exact
  dan terverifikasi resolve) untuk ponsel/tablet non-TV, tanpa
  pernah mengganti resolusi. Mode rusak/bertentangan ditolak,
  kegagalan plugin tidak mengganggu boot, dan Android tetap
  bebas menolak preferensi demi baterai/termal. Panel fisik
  90/120/144 Hz dan LTPO belum diuji.
- Shortcut home screen Android/iOS (paket resmi `quick_actions`
  1.1.1, BSD-3-Clause, dipin exact dan terverifikasi resolve):
  Continue Watching dan Search generik dari ikon aplikasi, tanpa
  judul tontonan apa pun di home screen. Shortcut hanya tampil
  untuk profil dewasa yang identitasnya sudah termuat dengan
  incognito mati; profil Anak, incognito, dan pergantian akun
  menghapusnya, dan ketukan tetap melewati gerbang yang sama.
  Perangkat fisik belum diuji.
- Lirik sinkron Echo kini dirender memakai paket
  `flutter_lyric` 4.1.0 (MIT) yang dipin exact dan
  terverifikasi resolve, di belakang seam fail-closed yang
  sama: profil Anak, incognito, identitas yang belum termuat,
  serta lirik dewasa atau yang statusnya tidak diketahui
  tanpa toggle 18+ tidak pernah ditampilkan, dan menutup gate
  di tengah pemutaran membersihkan lirik dari layar.
  Permukaan pemutar belum disambungkan ke tampilan lirik ini.
- Transisi layar Material (shared-axis/fade-through) dari paket
  `animations` 2.2.0 (BSD-3-Clause, dipin exact) di belakang
  `MotionSwitcher` yang menghormati reduced-motion dan preferensi
  animasi pengguna, dipakai transisi onboarding intro ke akun.
  Tanpa animasi saat pengguna mematikannya.
- Catatan rilis kini dirender sebagai markdown tersanitasi
  (`flutter_markdown_plus` 1.1.0, BSD-3-Clause, dipin exact):
  HTML mentah dan gambar tidak pernah dimuat, hanya tautan https
  yang bisa diketuk, dan gate profil Anak/incognito menutupnya
  fail-closed menggantikan parser tangan sebelumnya.
- Harness aksesibilitas dev-only (`accessibility_tools` 2.8.0,
  MIT, dipin exact) memeriksa label, area ketuk, input, dan
  gambar pada permukaan TV/D-pad di test; tidak masuk aplikasi
  dan tidak pernah diimpor dari kode produksi.
- Anime release filenames from downloads/extensions can now be
  parsed into title, episode (including fractional specials and
  ranges), season, year, resolution, and release group
  (`anitomy_dart` 1.0.1, MPL-2.0, pinned exact). Unknown
  fields stay unknown instead of being guessed, and adult-marked
  or Kids/incognito titles are never shown or logged from a
  filename alone.
- Cache HTTP katalog publik jalur Dart murni
  (`dio_cache_interceptor` 4.1.0) di belakang seam host
  fail-closed, terpisah dari klien jaringan bersama yang
  menyuntikkan kredensial: hanya GET HTTPS publik yang disimpan
  di memori volatil terbatas mengikuti direktif HTTP, dengan
  partisi per profil. Permukaan katalog belum disambungkan,
  jadi perilaku aplikasi belum berubah.
- Katalog anime Kitsu kini memakai paket `kitsumon` 0.3.0 (MIT)
  yang dipin exact dan terverifikasi resolve, lewat seam
  fail-closed: mode Anak/incognito dan identitas yang belum
  termuat menutup pencarian sepenuhnya, item dewasa atau yang
  ratingnya tidak diketahui hanya tampil dengan toggle 18+,
  tanpa kredensial dan dengan batas ukuran respons serta
  timeout. Metadata MyAnimeList memakai model parsing
  `jikan_api` 3.0.0 (MIT) atas data berbatas; klien network
  paket itu tidak dipakai karena mengulang permintaan tanpa
  batas saat kena rate limit. Keduanya belum dihubungkan ke
  permukaan katalog.
- Parser subtitle SRT/VTT/TTML kini memakai paket `subtitle`
  0.1.4 (MIT) yang dipin exact dan terverifikasi resolve,
  lewat seam fail-closed dengan batas ukuran; format ASS tetap
  memakai jalur libass lama. Paket hash OpenSubtitles ditunda
  jujur karena menuntut versi file picker lama yang bertabrakan
  dengan aplikasi.
- TV "See all" grids now remember D-pad focus: leaving the poster
  grid for the header (back/search/filter) and pressing back down
  returns to the poster that was focused instead of the nearest
  one, with region-based directional traversal inside the grid
  (`dpad` 3.3.0, MIT, adopted region-only so existing TV focus
  visuals, keys and rail/tab focus memory are unchanged).
- Artwork gallery on the detail page: tap the gallery button on the
  hero to enlarge the poster and banner with pinch/double-tap zoom,
  pan, and swipe between images. Adult or unknown-status artwork stays
  behind the existing 18+ toggle, Kids profiles, and incognito.
- Cast AirPlay/DLNA/Chromecast jalur Dart murni (`dart_cast` 0.8.1)
  di belakang seam host fail-closed, sebagai jalur tambahan di
  samping cast bawaan: discovery berbatas yang tidak pernah
  auto-connect dan melaporkan target tak diketahui apa adanya,
  sesi hanya atas pilihan eksplisit pengguna. Permukaan UI player
  belum disambungkan dan perangkat fisik belum diuji.
- Merge gelombang 4 mengintegrasikan tujuh stack yang sudah lolos
  review ke satu build internal: katalog komunitas
  Mangayomi/LNReader ketat, cast AirPlay/DLNA/Chromecast jalur
  Dart murni dan cache HTTP katalog publik yang fail-closed,
  pin Remote Config + connectivity, self-heal provider
  deklaratif, chart genre dan jadwal mingguan, galeri artwork
  zoom di halaman detail, parser nama rilis anime dan gerbang
  egress terjemahan, memori fokus D-pad TV dan redaksi log,
  serta registry per-situs resmi, katalog anime Kitsu/MyAnimeList
  dan seam parser subtitle. Ekstensi komunitas tetap tidak
  pernah terpasang otomatis; mode Kids/incognito dan konten
  dewasa tanpa toggle 18+ tetap menutup jalur plugin/ekstensi
  (fail-closed).
- Merge gelombang 3 mengintegrasikan tujuh stack yang sudah lolos
  review ke satu build internal: Unduh Pintar v2 dengan budget
  penyimpanan, plugin rekomendasi/lirik Echo/sync/aksesibilitas/
  backup-import/notifikasi/reader (TTS, kamus, mode baca)/keamanan
  profil/poster/rating/subtitle/skip-intro/EQ yang deklaratif dan
  fail-closed, katalog Ekstensi Terkelola resmi vs komunitas di
  ponsel dan TV (detail sumber + peringatan izin), adapter katalog
  Aniyomi/Mihon dan CloudStream, index plugin resmi schema v2 dengan
  pin hash entry, install manager + lifecycle + sandbox deklaratif,
  capability gate per hook, kuota runtime ekstensi, matriks bahasa
  subtitle per episode, dan pipeline/publish/loader/offline
  Ekstensi Terkelola. Ekstensi komunitas tetap tidak pernah terpasang
  otomatis; mode Kids/incognito dan konten dewasa tanpa toggle 18+
  tetap menutup jalur plugin/ekstensi (fail-closed).
- Perkakas test pub.dev dipin exact di dependensi
  pengembangan saja: `mocktail` 1.0.4 (mock tanpa codegen) dan
  `bloc_test` 10.0.0 (harness Bloc/Cubit; 9.1.7 ditolak karena
  menuntut bloc 8, sedangkan aplikasi memakai bloc 9, dan
  10.x terbaru menuntut Dart lebih baru dari baseline).
  Keduanya berlisensi MIT dan tidak masuk aplikasi rilis;
  dibuktikan test cubit sumber aktif dengan penyimpanan
  di-mock.
- Dependensi pub.dev dipin exact dan terverifikasi
  resolve di baseline Flutter/Dart aplikasi: Remote Config
  `firebase_remote_config` 6.5.5 (pin F3 yang sama, default
  OFF/fail-closed, bukan auth; 7.2.0 ditunda karena menuntut
  keluarga Firebase core 5) dan `connectivity_plus` 7.3.1
  (7.3.2 tabrakan `dbus` dengan notifikasi lokal). Keduanya
  berlisensi BSD-3-Clause; connectivity belum dihubungkan ke
  gate unduh, jadi perilaku aplikasi tidak berubah.
- Statistik dan Jadwal dari pub.dev: chart genre `fl_chart`
  1.3.2 (MIT) menampilkan waktu tercatat vs estimasi per genre
  sebagai batang terpisah dari data ledger nyata — tidak dijumlah,
  durasi tidak diketahui tidak diplot — dengan ringkasan pembaca
  layar dan fokus D-pad TV; kalender minggu `table_calendar`
  3.2.1 (Apache-2.0; 3.3.0 ditunda karena menuntut intl lebih baru
  dari pin SDK) menggantikan strip hari Jadwal ponsel dengan
  penanda jumlah nyata per hari, hanya sejauh data seminggu yang
  termuat. Keduanya dipin exact dan terverifikasi resolve di
  baseline Flutter/Dart aplikasi.
- Self-heal provider Ekstensi Terkelola: provider resmi per-situs
  yang pecah kini terdeteksi jujur (sehat/terdegradasi/pecah/tidak
  diketahui) dari sinyal health dan fixture regresi terstruktur
  tanpa konten nyata, lalu disusunkan usulan bump versi semver
  untuk disetujui host — aplikasi tidak menerbitkan apa pun
  sendiri, 429/403 tidak disebut mati, anggaran heal habis masuk
  karantina, dan ekstensi komunitas tetap manual oleh pengguna.
  Mode Kids/incognito, identitas belum termuat, dan konten dewasa
  tanpa toggle 18+ menutup penilaian sepenuhnya (fail-closed),
  dan host daftar hitam ditolak.
- Ketahanan offline Ekstensi Terkelola: katalog ekstensi tetap
  tampil dari index terakhir yang terbukti sah saat jaringan
  mati, dengan cermin cadangan dan index bawaan aplikasi sebagai
  lapis berikutnya; index yang lebih tua atau rusak tidak pernah
  menimpa yang terakhir bagus, dan kegagalan total dinyatakan
  jujur di status, bukan layar kosong. Migrasi koleksi paket ke
  penyimpanan objek kini direncanakan bertahap per batch dengan
  verifikasi hash — paket yang sudah ada dilewati, yang berbeda
  isi tidak pernah ditimpa diam-diam.
- Loader Ekstensi Terkelola: paket ekstensi resmi kini dimuat
  langsung di dalam aplikasi tanpa dipasang ke sistem, sesudah
  ukuran dan hash-nya cocok persis dengan index bertanda
  tangan dan lolos gerbang kepercayaan DEX (penandatangan
  konsisten, tanpa downgrade); gagal muat mengembalikan versi
  sebelumnya utuh. Ekstensi komunitas tetap tidak pernah
  otomatis — hanya atas pilihan pengguna sendiri sesudah
  karantina, dengan konfirmasi eksplisit pada instal pertama
  dan setiap perubahan isi. Profil Anak, mode incognito, dan
  identitas yang belum termuat memblokir pemuatan sepenuhnya.
- Pipeline publish Ekstensi Terkelola: paket ekstensi resmi kini
  diterbitkan apa adanya dengan index bertanda tangan yang
  diverifikasi aplikasi sebelum dipercaya, index basi ditolak,
  dan paket komunitas masuk karantina belum terverifikasi sampai
  dipromosikan — pengguna tetap memilih sendiri memasangnya.
  Kredensial server dan kunci penandatangan hanya ada di CI,
  tidak pernah di aplikasi.
- Index resmi plugin v2: manifest kini mengikat dokumen entry dengan
  `entrySha256` (menutup pin TOFU saat install pada index v1), seed +
  generator fail-closed menghitung hash artefak dan entry dari byte
  persis, dan republish index terjadwal mingguan disiapkan agar
  `generatedAt` tidak pernah melewati batas 30 hari aplikasi —
  publikasi live v2 menunggu parser v2 ter-merge dan secret R2
  terpasang, dinyatakan apa adanya.
- Pipeline paket Ekstensi Terkelola: index dan paket ekstensi
  resmi kini punya jalur distribusi read-only lewat penyimpanan
  objek privat dengan cache index, unduhan paket dapat dilanjutkan
  (resume), dan aplikasi hanya memegang alamat publik tanpa
  kredensial server apa pun. Ekstensi komunitas tetap hanya
  dipasang bila pengguna memilihnya sendiri dari aplikasi.
- Katalog Ekstensi Terkelola kini punya layar phone + TV di
  Providers: ekstensi resmi per-situs ditandai dikelola otomatis
  tanpa isian pengguna, sedangkan ekstensi komunitas berlabel
  belum terverifikasi dan hanya dipasang bila pengguna memilihnya
  dari aplikasi. Pencarian serta filter Semua/Resmi/Komunitas
  tersedia dalam 12 bahasa; selama index terkelola belum
  diterbitkan, layar menyatakan status itu apa adanya dan tidak
  memasang apa pun otomatis.
- Plugin Sync deklaratif: plugin terverifikasi dapat menyatakan
  koleksi host mana yang disinkronkan (daftar saya, riwayat
  tonton/baca, kategori, grup seri, langganan), arah, aturan
  konflik, dan kadencenya, yang divalidasi ketat dan
  fail-closed — persetujuan per koleksi, aturan konflik yang
  bisa membuang edit lokal butuh persetujuan terpisah, tanpa
  kredensial atau URL, dan kode pihak ketiga tidak pernah
  dijalankan.
- Extension catalog plugins (declarative only): a verified
  extension plugin can declare its catalog categories, sort
  orders, languages, and page size, and the host builds an
  immutable catalog plan locally. The catalog entry is pinned
  by hash at install and re-verified at load, bound to the
  exact plugin manifest, and blocked for Kids/incognito
  profiles; no plugin code is run and no network request is
  made by the planner.
- Detail kini menampilkan matriks bahasa subtitle per
  episode sebelum play: ringkasan bahasa yang diketahui,
  chip bahasa per episode, dan filter bahasa favorit yang
  diingat per akun dan profil. Episode yang bahasanya belum
  diketahui ditandai apa adanya — tidak ada bahasa tebakan
  dari nama sumber.
- Subtitle plugins (declarative only): verified player plugins
  can offer subtitle presets — text style, timing offset, and
  preferred sources (embedded track, your file, or the app's
  official online service) — and the host builds an immutable
  subtitle plan locally. No plugin code is run and presets
  carry no URLs, file paths, or credentials; online subtitle
  keys stay with you in the app.
- TTS reader plugins: a declarative plugin can now propose
  a voice profile (supported locales, voice gender, speech
  rate and pitch, utterance caps and sentence splitting)
  that the host validates and applies per profile opt-in
  when reading approved chapter text aloud locally.
- Poster/artwork metadata plugin (declarative): verified
  entries declare artwork sources (artwork/media kinds,
  exact image-host allowlist, raster formats, preferred
  languages, decode/cache caps), and a planner filters
  host artwork candidates into one immutable selection per
  artwork kind with bounded decode size and a stable cache
  key. The plugin never fetches images or supplies URLs,
  templates, headers, or credentials; third-party code is
  still never run.
- Plugin lirik sinkron deklaratif untuk pemutar musik: plugin
  metadata terverifikasi dapat menawarkan lirik berstempel
  waktu yang divalidasi ketat (stempel monoton, batas ukuran,
  tanpa kredensial atau URL bebas) dan hanya mengalahkan
  lirik bawaan bila prioritasnya dinyatakan lebih tinggi.
  Kode plugin tidak pernah dijalankan dan tidak ada jaringan
  yang disentuh lapisan ini.
- Unduh Pintar kini punya budget storage: tetapkan batas total
  unduhan, lihat pemakaian dan sisa, dan unduhan pintar yang
  melewati batas ditahan dengan alasan jelas — unduhan manual
  tidak pernah ditahan atau dihapus oleh budget.
- Plugin Backup/Import deklaratif: dokumen data-saja dapat
  menyatakan ekspor/impor bundle backup dalam format terenkripsi
  tertutup dengan batas ukuran, yang divalidasi ketat dan
  fail-closed — tanpa kredensial, izin per kemampuan, persetujuan
  data per operasi, dan kode pihak ketiga tidak pernah dijalankan.
- Pemutar musik kini punya sleep timer (15/30/45/60 menit
  atau akhir trek) dengan sisa waktu di layar penuh dan
  mini-bar; saat habis pemutaran berhenti bersih dan bisa
  dilanjutkan manual dari posisi yang sama. Kecepatan
  putar kini diingat per akun dan profil, dipulihkan
  dalam keadaan berhenti tanpa memutar sendiri.
- Search plugins (declarative only): verified plugins can offer
  search presets — filter/sort combinations and closed query
  transforms — that the host applies locally. No plugin code is
  run and presets carry no credentials.
- Download policy plugins: a declarative plugin can now
  propose download queue, budget and concurrency policy
  (parallel downloads, connections, per-item and total
  byte budgets, Wi-Fi/charging rules, retries and queue
  order) that the host validates and applies.
- Cast plugin (declarative): verified cast entries declare
  target profiles (protocol, resolution/fps/bitrate caps,
  containers, subtitle formats, HDR), and a session planner
  turns a verified plan plus host discovery into a validated
  cast session request for the built-in cast path. Unknown
  discovery is reported honestly, never claimed available.
  Third-party code is still never run.
- Plugin tema deklaratif: dokumen tema data-saja (aksen, latar,
  permukaan, skala teks, radius sudut) divalidasi ketat dan
  fail-closed — tanpa kredensial, izin per kemampuan, profil
  anak/incognito ditolak, kontras warna dijaga, dan kode pihak
  ketiga tidak pernah dijalankan.
- Plugin aksesibilitas deklaratif: dokumen data-saja dapat meminta
  lantai skala teks, level kontras WCAG AA/AAA, dan perilaku
  semantics (pengumuman rute, label verbose, pengurangan node
  dekoratif) yang divalidasi ketat dan fail-closed — tanpa
  kredensial, izin per kemampuan, dan kode pihak ketiga tidak
  pernah dijalankan.
- Pencarian Pengaturan kini menemukan pengaturan meski urutan
  kata dibalik, memakai tanda diakritik atau huruf fullwidth,
  atau salah ketik satu huruf pada kata yang cukup panjang;
  kata pendek tetap dicocokkan apa adanya agar tidak tertukar
  dengan pengaturan lain.
- Ekstensi per Situs: katalog resmi 28 situs anime, donghua,
  film, dan drakor di Providers (phone + TV) dengan status
  per situs dan alur pasang/aktifkan/nonaktifkan/hapus.
  Index ekstensi resmi belum diterbitkan, jadi pemasangan
  saat ini ditahan dengan pesan jujur.
- Offline plugin sideload: a plugin bundle file picked from
  storage is validated end to end (manifest, artifact and
  entry hashes, declarative entry identity) and prepared
  only after explicit warning, consent and hash confirmation.
- Android TV now remembers where you were on each tab: switching away
  from Home, My List, Downloads, Schedule or Settings and coming back
  (including pressing Back to Home) returns focus to the item you left
  instead of jumping to the first item. Search still opens ready to type.
- Halaman Profil dan editor profil kini tersedia penuh dalam
  12 bahasa, termasuk kunci profil dan penjelasan profil
  anak yang sebelumnya hanya berbahasa Inggris. Angka
  statistik di Profil (tersimpan, sedang berjalan, selesai)
  kini bisa diketuk untuk membuka Daftar Saya dengan filter
  status yang sesuai, dan grid fitur Profil bertambah
  pintasan Daftar Saya dan Riwayat. Area ketuk bio dan
  label pembaca layar untuk ganti profil, avatar, dan
  statistik diperbaiki.
- Pencarian kini punya filter rating minimum (6.0+/7.0+/8.0+/
  9.0+) dan sortir rating tertinggi berdasarkan skor katalog
  yang sebenarnya; hasil tanpa rating tidak dikarang nilainya
  — mereka tersisih saat filter aktif (dengan keterangan di
  lembar filter) dan tenggelam ke bawah saat disortir, dan
  kedua kontrol hanya muncul bila ada hasil berating.
  Pencarian juga lebih memaafkan salah ketik satu huruf dan
  tanda diakritik, jadi judul tetap ketemu meski ejaannya
  meleset sedikit. Riwayat pencarian kini tidak dicatat dan
  tidak ditampilkan untuk profil anak, mode tamu terisolasi,
  identitas yang belum termuat, mode incognito, maupun
  pencarian mode dewasa. Tersedia dalam 12 bahasa.
- Aturan tahun Koleksi Cerdas kini benar-benar bisa menilai
  judul tersimpan: tahun rilis dicatat saat judul disimpan
  dari katalog atau detail yang memang menerbitkannya, dan
  judul lama tanpa tahun terisi sendiri saat detailnya
  dibuka lagi, disimpan ulang, dipulihkan dari backup,
  ditransfer, atau disinkronkan. Judul yang tahunnya memang
  belum diketahui tetap dihitung tidak diketahui — tahun
  tidak pernah ditebak — dan tahun yang sudah terbukti
  tidak pernah ditimpa data parsial. Penjelasan di editor
  Koleksi Cerdas diperbarui dalam 12 bahasa.
- Continue dari Siri, widget iOS, dan widget Android kini
  langsung membuka pemutar di episode dan posisi
  tersimpan, bukan berhenti di halaman Detail. Bila
  judul tidak terbukti bisa diputar langsung (klasifikasi
  belum diketahui, sumber hilang, episode tidak tersedia,
  atau data gagal dimuat), aplikasi membuka Detail apa
  adanya tanpa menebak sumber atau episode.
- Echo kini punya pemutar penuh: ketuk mini-bar membuka layar
  now-playing dengan sampul, judul/artis/album, posisi antrean,
  slider seek berlabel waktu, shuffle/repeat, sebelumnya/
  berikutnya, mundur/maju 10 detik, kecepatan putar 0,5–2×,
  favorit, stop, dan daftar Up Next yang bisa dilompati,
  diurutkan, dihapus, atau dibersihkan. Keadaan memuat dan
  error kini terlihat dengan tombol coba lagi/lagu berikutnya,
  dan semua kontrol bisa dijangkau remote D-pad di TV.
  Tersedia dalam 12 bahasa.
- Pengukuran funnel Detail kini mencatat tahap lihat, putar,
  unduh, dan favorit di ponsel dan TV hanya sebagai label
  tetap (aksi, hasil, kategori konten, permukaan, asal) —
  tanpa judul, identitas judul, alamat, kata pencarian, nama
  profil, atau token. Hasil putar dicatat saat pemutar
  benar-benar menerima sumbernya, bukan saat sesi selesai,
  dan pembatalan serta kegagalan dibedakan apa adanya.
  Penjelasan privasi analitik dalam 12 bahasa diperbarui
  menyebut pengukuran ini dan jejak crash label-tetapnya.
- Detail kini menghangatkan episode/chapter berikutnya di
  latar: saat halaman Detail dibuka, episode resume dan satu
  episode tersedia berikutnya (atau satu chapter berikutnya
  untuk manga) disiapkan lebih dulu di ponsel dan TV, jadi
  Play terasa lebih instan. Persiapan ini dibatalkan bersih
  saat pengguna pindah judul atau menutup Detail, tidak
  pernah melompati episode yang tidak tersedia, dan novel
  tidak dihangatkan.
- Detail kini menampilkan jadwal rilis episode berikutnya
  bila sumber metadata memang menerbitkannya: tanggal dan
  jam dalam zona waktu perangkat (dengan label zonanya),
  hitung mundur, nama sumbernya, dan peringatan bila data
  jadwal sudah basi. Bila sumber tidak punya jadwal
  terkonfirmasi, Detail mengatakannya apa adanya — tidak ada
  jadwal tebakan dari pola mingguan. Pengguna yang masuk
  dengan profil non-Anak (mode penyamaran mati) bisa memilih
  diberi tahu saat episode rilis; pilihan itu lokal per akun
  dan profil di perangkat ini, bisa dibatalkan, dan judul
  dewasa tidak pernah dinamai di notifikasi. Tersedia dalam
  12 bahasa di ponsel dan TV (di TV tanpa sakelar notifikasi).
- Detail kini bisa dilanjutkan persis di perangkat lain: posisi
  halaman Detail dan episode/chapter terpilih di HP ditawarkan
  di TV (dan sebaliknya) lewat sinkronisasi yang sudah ada,
  lengkap dengan tab, musim, dan pilihan sub/dub. Tawaran tidak
  pernah membuka apa pun sendiri — pengguna memilih membuka
  atau mengabaikannya di perangkat penerima — dan bila kedua
  perangkat menyimpan posisi berbeda, pengguna memilih mana
  yang dipakai, tidak ada yang ditimpa diam-diam. Tersedia
  dalam 12 bahasa.
- Detail kini jauh lebih aksesibel di ponsel dan TV: pembaca
  layar mendengar judul, aksi utama, tab, dan status tiap
  episode/chapter (sudah/belum, progres, penanda, ketersediaan)
  dengan nama dan peran yang benar, elemen dekoratif tidak lagi
  mengganggu, teks redup dan badge memenuhi kontras AA pada
  tampilan bawaan, dan target sentuh aksi Detail minimal 48dp
  termasuk pada teks besar. Tersedia dalam 12 bahasa.
- Detail kini menggabungkan metadata dari beberapa sumber:
  sinopsis, skor, tahun, status, jumlah episode, genre, dan
  pemeran yang kosong di katalog diisi sumber lain, asal tiap
  field terlihat (provenance), perbedaan antar sumber tampil
  sebagai konflik yang jujur alih-alih ditimpa diam-diam, dan
  field yang memang tidak ada tetap dinyatakan belum diketahui.
  Berlaku di ponsel dan TV dalam 12 bahasa, termasuk nama
  pemeran dan genre beraksara non-Latin.
- Domain kustom web kini punya runbook dan validator rencana
  siap pakai: pilihan alamat utama (apex atau www), record DNS
  persis dari kartu domain Vercel, redirect satu mekanisme,
  TLS otomatis, pembaruan tautan masuk/reset email, dan
  rollback. Belum live — aktivasi menunggu domain milik owner
  beserta akses DNS di akun yang benar; alamat
  hutatsu.vercel.app tetap dipertahankan selama transisi.
- Rekomendasi "Karena Kamu" kini lebih jujur dan seimbang:
  alasan membedakan selesai, sedang ditonton/dibaca, dan
  pernah ditonton/dibaca; judul yang ditinggalkan (dropped)
  mengurangi rekomendasi genre yang sama dan tidak disarankan
  balik; sinyal lama melemah sesudah 180 hari; dan baris tidak
  lagi didominasi satu judul atau genre. Tersedia dalam
  12 bahasa di ponsel dan TV.
- Panel admin web owner-only (read-only) kini tersedia sebagai
  paket siap merge: ringkasan, pengguna/profil termasking,
  pairing tanpa secret, dan audit terbaru. Panel belum live —
  aktivasi menunggu enroll MFA owner, migrasi database, dan
  secret khusus Production.
- Plugin kini bisa dipasang dari Pengaturan → Plugin: tambah
  dari indeks komunitas atau pasang manual dengan peringatan dan
  hash SHA-256 eksplisit, izin per kemampuan disetujui satu per
  satu dengan identitas sumber (penulis, asal, indeks, host dan
  path artefak/entry, homepage) terlihat sebelum persetujuan,
  dan sakelar aktif terpisah untuk tiap profil. Plugin terpasang
  belum dijalankan; eksekusinya menyusul bertahap.
- Repo resmi plugin Hutatsu kini terbit: tile "Repo resmi
  Hutatsu" di Pengaturan → Plugin membuka indeks resmi satu
  ketuk lewat jalur persetujuan yang sama dengan indeks
  komunitas. Indeks publik berisi plugin seed deklaratif
  "Metadata Dasar Hutatsu" (poster, rating, lirik,
  rekomendasi); plugin terpasang tetap belum dijalankan.
- Detail: rating pribadi 1–10, catatan per judul dan per
  episode/chapter, serta tag pribadi kini bisa disimpan langsung
  dari halaman Detail di ponsel dan TV, terpisah jelas dari skor
  katalog dan skor tracker eksternal. Semuanya lokal per akun
  dan profil di perangkat ini saja — tidak disinkronkan, tidak
  dikirim ke tracker, tidak ikut backup, dan tidak masuk teks
  Wrapped. Statistik menampilkan agregat personal profil aktif
  (jumlah dirating, rata-rata, jumlah catatan, tag teratas).
  Judul dewasa mengikuti gerbang konten dewasa yang sama dengan
  trailer dan pemeran, dan mode penyamaran menyembunyikan
  seksi ini sepenuhnya.
- Detail: daftar sumber kini transparan — sumber yang sehat,
  kualitas dan subtitle yang tersedia, serta sumber terakhir yang
  berhasil terlihat sebelum memutar. Pemeriksaan sumber hemat
  (cache, batas serentak, jeda saat sumber membatasi permintaan),
  dan sumber dewasa tidak pernah dinamai atau diperiksa saat
  sakelar konten dewasa mati, profil anak aktif, mode penyamaran
  menyala, atau belum masuk.
- Statistik dan Wrapped kini lebih dalam: hari tersibuk, hari
  favorit, rata-rata per hari aktif, tren enam bulan terakhir,
  lima judul dan genre teratas, serta perbandingan jujur dengan
  rentang yang sama di periode sebelumnya. Semua tetap dihitung
  lokal di perangkat; waktu tercatat dan estimasi selalu berlabel
  terpisah, dan teks Wrapped yang dibagikan tetap tanpa nama
  profil.
- Detail: pemeran/karakter dan judul terkait kini bersih dari
  duplikat dan nama kosong, kru pembuat tampil sebagai baris
  sendiri, dan relasi franchise (sekuel, prekuel, sumber, cerita
  sampingan) selalu tampil sebelum rekomendasi dengan label yang
  terbaca manusia. Untuk judul dewasa, pemeran, relasi, musim,
  dan kredit sutradara/penulis disembunyikan sepenuhnya saat
  sakelar konten dewasa mati, profil anak aktif, atau mode
  penyamaran menyala — di ponsel maupun TV.
- Detail: daftar episode/chapter kini bisa difilter hanya yang
  belum ditonton/dibaca, diurutkan naik atau turun, dilompati antar
  musim, dan ditandai selesai secara massal dengan konfirmasi
  jumlah persis serta tombol urungkan yang memulihkan progres
  setengah jalan apa adanya. Persen progres tiap episode/chapter
  kini tampil eksplisit dari posisi tersimpan asli.
- Detail: hero kini menampilkan rating, tahun, dan genre langsung di
  banner ponsel dan TV, dengan tulisan jujur "belum diketahui" bila
  datanya memang tidak ada, dan tombol Lanjut/Putar, Unduh, serta
  Favorit terlihat dalam satu layar tanpa scroll. Judul dewasa — dan
  judul yang klasifikasinya tidak diketahui — kini tertutup penuh di
  profil Anak, termasuk art dan judulnya.
- Detail: tombol Trailer yang hanya muncul bila trailer resmi memang
  tersedia dari metadata, dan galeri poster/backdrop yang bisa dibuka
  layar penuh dengan cubit-zoom. Untuk judul dewasa, trailer dan
  galeri disembunyikan sepenuhnya saat sakelar konten dewasa mati,
  profil anak aktif, atau mode penyamaran menyala.
- Statistik menonton/membaca lokal per profil, termasuk ringkasan
  Wrapped bulanan, tahunan, dan keseluruhan yang bisa dibagikan
  sebagai teks. Semua perhitungan di perangkat, tanpa kirim keluar.
- Unduh Pintar: unduh otomatis episode/chapter berikutnya
  (opt-in per profil, Wi-Fi saja secara bawaan, batas penyimpanan
  GB, pin agar tidak terhapus otomatis).
- Pindah Perangkat HP ⇄ TV lewat jaringan lokal dan kode QR, dua
  arah, tanpa server baru: pustaka, riwayat, status, profil
  terpilih, dan pengaturan pilihan.
- Koleksi Cerdas: koleksi otomatis berbasis aturan (genre, status,
  skor, sumber, belum dimulai, terbengkalai) per profil, dengan
  editor dan pratinjau di ponsel dan TV.
- Koleksi Cerdas kini bisa menilai aturan tahun rilis: judul yang
  disimpan dari katalog atau halaman Detail membawa tahun rilisnya
  bila sumber memang menyediakannya, dan judul lama ikut terisi
  saat dibuka atau disimpan ulang. Judul yang tahunnya memang
  tidak diketahui tetap dinyatakan belum bisa dinilai, tidak
  ditebak dari judulnya. Tahun dan penanda dewasa ikut tersinkron
  antarperangkat dan ikut pindah perangkat.
- Baris rekomendasi "Karena Kamu…" yang sepenuhnya lokal dan
  transparan: setiap item menyebut alasan rekomendasinya, bisa
  dimatikan, dan kosong secara jujur bila data belum cukup.
- iOS: Live Activity dan Dynamic Island untuk unduhan dan
  pemutaran, dengan judul generik/aman di Lock Screen.
- iOS: pintasan Siri/Shortcuts "lanjut menonton" dan "cari judul",
  serta indeks Spotlight untuk pustaka profil aktif.
- iOS: tugas latar belakang untuk cek episode/chapter baru dan
  melanjutkan unduhan (opt-in, menghormati mode hemat daya dan
  Wi-Fi).
- iOS: widget "Lanjut Nonton" di Home Screen dan Lock Screen,
  serta Share Extension untuk menyimpan tautan yang dibagikan dari
  aplikasi lain.
- Echo: lirik sinkron mengikuti lagu yang sedang diputar
  (baris per baris dan kata per kata bila tersedia dari sumber).
- Echo: katalog musik dan Radio untuk menemukan dan memutar
  lagu, dengan gerbang profil anak dan mode penyamaran yang sama
  seperti permukaan lain.
- Analitik yang jujur: sakelar opt-out di Pengaturan → Privasi
  dengan penjelasan 12 bahasa tentang data apa yang dikirim.
- Laporan kerusakan yang jujur: sakelar opt-out terpisah di
  Pengaturan → Privasi dengan penjelasan 12 bahasa; hanya jenis
  error dan jejak tumpukannya yang dikirim, tanpa pesan bebas,
  judul, pencarian, alamat, atau identitas akun/profil.
- Situs resmi Hutatsu di hutatsu.vercel.app: halaman utama
  Indonesia/Inggris, FAQ, halaman unduh dan privasi, serta tautan
  status layanan. Halaman unduh menyatakan jujur bahwa belum ada
  rilis stabil yang diterbitkan.
- Layanan latar belakang menjaga basis data akun tetap aktif
  dengan pemeriksaan berkala beberapa kali sehari, lengkap dengan
  pemantauan status publik.
- Fondasi proxy terjemahan subtitle di situs resmi: kontrak API
  per segmen dengan status jujur (terjemah/cache/belum), login
  wajib, batas pemakaian per pengguna, dan sakelar mati darurat.
  Belum diaktifkan untuk pengguna sampai konfigurasi produksi
  dan verifikasi langsung selesai.
- Pemantauan keaslian aplikasi (App Check) dalam mode pantau:
  statusnya terlihat di Pengaturan → Privasi dengan penjelasan
  12 bahasa. Mode ini hanya mengamati dan tidak pernah
  memblokir fitur apa pun.
- Kunci sewa profil untuk sinkronisasi: satu perangkat memegang
  hak eksklusif atas profil dalam waktu singkat, perangkat lain
  menunggu giliran, dan perangkat yang tertidur terlalu lama
  tidak bisa menimpa perubahan perangkat yang mengambil alih.
- Mesin sinkronisasi server: perubahan dari perangkat diterima
  dengan nomor urut server, pengiriman ulang tidak menggandakan,
  konflik antarperangkat dilaporkan eksplisit (tidak pernah
  menimpa diam-diam), dan penghapusan menyebar sebagai penanda
  hapus ke perangkat lain. Pintu sinkronisasi sudah tersambung
  dan kini dipakai aplikasi (lihat entri klien sinkronisasi).
- Klien sinkronisasi hidup: daftar saya, riwayat tonton/baca,
  profil, kategori, grup seri, langganan, notifikasi, dan
  cadangan kini tersinkron antarperangkat lewat pintu
  sinkronisasi terautentikasi. Perubahan mengantre persisten di
  perangkat saat offline dan terkirim otomatis; konflik
  antarperangkat dilaporkan eksplisit dan tidak pernah menimpa
  diam-diam; mode anak, mode penyamaran, dan tamu tidak pernah
  menyinkronkan. Cadangan yang melebihi batas ukuran sinkronisasi
  ditolak dengan pesan jelas, tidak dipotong diam-diam.
- Pemantauan performa (Performance Monitoring) dengan jejak waktu
  bernama statis saja (startup dan render layar); statusnya
  terlihat di Pengaturan → Privasi dengan penjelasan 12 bahasa,
  dan sakelar opt-out yang sama dengan Analitik mengontrolnya.
- Konfigurasi jarak jauh (Remote Config): feature flag dan
  kill switch non-personal dari Firebase dengan sakelar opt-out
  di Pengaturan → Privasi, status live, dan penjelasan 12
  bahasa. Tanpa parameter dari konsol, aplikasi memakai nilai
  bawaan lokal yang aman.
- Notifikasi siaran (Cloud Messaging) dengan sakelar opt-out
  sendiri di Pengaturan → Privasi, status live, dan penjelasan
  12 bahasa. Sakelar ini hanya mengatur notifikasi siaran,
  bukan pengingat episode, laporan kerusakan, atau konfigurasi
  jarak jauh.
- Fondasi ekstensi resmi Hutatsu untuk katalog film dan drama
  Korea: katalog sumber tervalidasi, indeks ekstensi dengan
  verifikasi hash SHA-256, dan parser daftar/detail/episode/sumber
  yang teruji fixture. Ekstensi per-situsnya menyusul bertahap;
  belum ada yang aktif untuk pengguna.
- Fondasi ekstensi resmi Hutatsu untuk katalog anime dan donghua:
  katalog sumber tervalidasi, indeks fail-closed, verifikasi hash
  SHA-256, dan parser daftar/detail/episode/sumber teruji fixture.
  Sumber yang belum terbukti ditahan dan belum ada yang aktif
  untuk pengguna.
- Fondasi ekstensi resmi Hutatsu untuk katalog film dan drama
  Korea gelombang kedua: katalog delapan sumber tersisa dengan
  status validasi jujur per sumber, indeks fail-closed, verifikasi
  hash SHA-256, dan parser daftar/detail/episode/sumber teruji
  fixture. Sumber yang belum terbukti ditahan dan belum ada yang
  aktif untuk pengguna.
- Fondasi sistem plugin: manifest plugin dengan izin per
  kemampuan (ekstensi, pemutar, pembaca, metadata, sinkron),
  indeks plugin resmi/komunitas dengan verifikasi hash SHA-256,
  dan jalur pemasangan manual yang aman. Plugin belum bisa
  dipasang pengguna; permukaan pemasangannya menyusul bertahap.
- Plugin pembaca: kontrak plugin untuk suara baca (TTS),
  kamus, dan mode baca dengan izin per kemampuan yang wajib
  disetujui eksplisit. Plugin pembaca hanya menerima teks
  chapter/halaman yang disetujui pengguna, tanpa riwayat,
  profil, atau progres bacaan. Belum aktif untuk pengguna;
  permukaan pemasangan dan pemakaiannya menyusul bertahap.
- Plugin pemutar: kontrak hook subtitle, lewati intro/kredit,
  dan equalizer di atas fondasi plugin, dengan urutan
  prioritas deterministik dan validasi hasil yang ketat.
  Plugin pemutar belum aktif untuk pengguna; penyambungan ke
  pemutar menyusul bertahap.
- Plugin metadata: kontrak hook poster, rating, lirik, dan
  rekomendasi di atas fondasi plugin, dengan urutan prioritas
  deterministik dan validasi hasil yang ketat. Plugin
  metadata belum aktif untuk pengguna; penyambungan ke
  permukaan metadata menyusul bertahap.
- Plugin sinkron: kontrak plugin untuk sinkronisasi tracker
  dan cadangan (backup) opt-in di atas fondasi plugin, dengan
  izin per kemampuan yang wajib disetujui eksplisit. Plugin
  sinkron hanya menerima status per judul yang disetujui
  pengguna dan blob cadangan terenkripsi yang tidak bisa
  dibacanya, tanpa kredensial, riwayat, atau profil. Belum
  aktif untuk pengguna; permukaan pemasangan dan
  penyambungannya menyusul bertahap.
- Plugin ekstensi: kontrak plugin ekstensi situs dengan izin
  per kemampuan (katalog, pencarian, detail, episode, sumber,
  subtitle) yang wajib disetujui eksplisit, indeks ekstensi
  dengan verifikasi hash SHA-256, dan jalur pemasangan manual
  yang aman. Plugin ekstensi hanya bekerja pada situs yang
  dideklarasikan manifestnya, tanpa kredensial, riwayat, atau
  profil. Belum aktif untuk pengguna; permukaan pemasangan dan
  penyambungannya menyusul bertahap.
- Situs cermin resmi di Cloudflare Pages sebagai cadangan halaman
  perkenalan: tanpa JavaScript dan tanpa pelacak, semua tautan
  unduhan/privasi/masuk akun diarahkan ke situs utama, dan mesin
  pencari diarahkan ke alamat utama.
- Pintu sinkronisasi terautentikasi: layanan tepi yang memeriksa
  token masuk pengguna dan meneruskannya apa adanya ke basis data
  akun, dengan batas batch kecil per kiriman. Sinkronisasi itu
  sendiri belum hidup — sampai fungsi penggabungan di basis data
  dan sambungan aplikasi selesai, layanan ini menjawab jujur
  bahwa sinkronisasi belum tersedia dan tidak ada data yang
  diterima, diantrekan, atau digabungkan di sana.
- Pemantauan situs resmi: monitor ketersediaan publik untuk
  hutatsu.vercel.app di halaman status, paket health statis,
  dan penjaga analitik web yang hanya boleh memuat pengukuran
  kunjungan anonim-terbatas di halaman publik. Analitik web
  belum diaktifkan sampai pemilik menyalakannya di dashboard
  dan penjaganya terpasang saat penggabungan situs.
- Halaman pairing TV di situs resmi: masuk dengan akun yang
  sama, masukkan kode yang tampil di TV, periksa nama
  perangkatnya, lalu setujui secara eksplisit. Kode dari
  tautan/QR hanya mengisi kolom dan tidak pernah menyetujui
  apa pun sendiri. Belum aktif untuk pengguna sampai
  penggabungan situs dan verifikasi langsung selesai.
- Halaman reset kata sandi dan konfirmasi email di situs
  resmi: tautan email dibuka di perangkat mana pun, tombol
  lanjut ditekan eksplisit sebelum tautan dipakai (pemindai
  email tidak bisa menghabiskan tautan), kata sandi baru
  diatur di web, lalu pengguna masuk lagi di aplikasi.
  Belum aktif untuk pengguna sampai pengirim email milik
  pemilik, penggabungan situs, dan verifikasi langsung
  selesai.
- Layanan aset publik Hutatsu: gambar pratinjau, ikon, indeks
  ekstensi, dan placeholder kini disajikan dari penyimpanan
  publik milik Hutatsu sendiri dengan dua ukuran gambar tetap
  dan cadangan otomatis ke berkas asli bila pengubahan ukuran
  gagal. Sampul dari sumber eksternal tidak disalin massal dan
  avatar pengguna tetap di rumahnya semula. Belum ada permukaan
  aplikasi yang memakainya; fondasinya siap disambungkan.

### Changed
- APK Android kini per ABI terpisah (armeabi-v7a, arm64-v8a, x86_64),
  masing-masing diverifikasi sendiri (isi lib, badging, tanda tangan
  rilis); tidak ada lagi APK universal. AAB tetap untuk Play.

- Dokumentasi publik disinkronkan dengan keadaan nyata: angka test
  README diperbarui ke hitungan suite penuh terakhir (14.646 lulus)
  dan dipin gate klaim README supaya tidak basi diam-diam, bagian
  build README kini memuat perintah APK universal beserta peringatan
  fallback debug signing tanpa keystore rilis, klaim penyaring
  toggle 18+ dan profil Anak dicabut dari README/PRIVACY (sumber
  18+ dilabeli, pilihan tetap di pengguna), rujukan Emuly dihapus
  dari dokumen dukungan, path lama di catatan lisensi adaptive
  palette diperbarui ke path sekarang, dan description pubspec
  bukan lagi teks template.
- Analyzer strict bertahap mulai: sebelas modul kecil terisolasi
  (announce, app_icon, async, error, power, schedule, shader,
  store_review, support, time, types) kini menyalakan
  strict-casts, strict-inference, dan strict-raw-types lewat opsi
  bersarang per modul dan bersih dari peringatan strict, tanpa
  mengubah perilaku. Pemakaian `dynamic` global turun 2.270 menjadi
  2.261 dan dikunci gate ratchet baru bersama baseline late,
  force-unwrap, dan catch kosong yang hanya boleh turun.
- Registrasi Z Mode dan konvensi header Simkl dipindah
  dari file injector utama ke file pendamping di modul
  yang sama, tanpa perubahan perilaku, urutan registrasi,
  atau lifetime layanan; baseline ratchet god-file untuk
  injector diturunkan mengikuti ukuran barunya.
- Seluruh jejak nama proyek lama dihapus dari repo (kode, channel,
  deep link tracker kini skema `hutatsu`, l10n, test), kecuali
  server yang atas keputusan owner tetap memakai nama layanan
  lama apa adanya: dependensi bridge sumber kini paket lokal
  `packages/hutatsu_source_bridge`, dan host backend lama
  dimatikan jujur (`.invalid`) sampai host Hutatsu diprovisikan
  — basis situs kini `hutatsu.vercel.app`. Deteksi aplikasi lama
  dinonaktifkan. Atribusi GPL/Apache terpisah tetap.
- CI diperkeras: action GitHub v4 yang deprecated (Node 20) naik ke
  checkout v5.1.0, setup-java v5.7.0, setup-node v5.0.0,
  upload-artifact v6.0.0 (v5 masih Node 20) dan
  action-gh-release v3.0.6, semuanya tetap dipin SHA penuh.
  Temuan info analyzer kini dijaga ratchet baseline 0 (terukur
  "No issues found!"), tidak lagi bebas bertambah lewat
  `--no-fatal-infos`. Timeout job/step CI dan rilis dinaikkan
  mengikuti suite >13 ribu test, dan workflow republish indeks
  ekstensi yang belum punya timeout kini dibatasi 20 menit.
- Urutan daftar di seluruh aplikasi kini stabil dan deterministik:
  item yang seri tidak lagi bertukar posisi secara acak.
- Judul duplikat dari sumber berbeda kini digabung dengan kunci
  identitas kanonik, tanpa menghilangkan field yang sudah ada.
- Riwayat tonton/baca dan notifikasi cloud kini dimuat dengan
  pagination keyset: memuat halaman berikutnya tidak lagi
  melewatkan atau menggandakan item saat data berubah.
- Urutan manual yang sudah disimpan pengguna kini "lengket":
  item baru menyisip tanpa mengacak urutan yang sudah diatur.
- Identitas aplikasi diseragamkan sepenuhnya atas nama Hutatsu di
  halaman Tentang, tim, keamanan, kontribusi, dan komunitas.
- Analitik kini mati secara bawaan dan hanya menyala untuk profil
  dewasa yang masuk dan tidak menolak; hanya nama layar statis
  yang dicatat, tanpa judul, pencarian, atau identitas akun.
- Struktur internal layar Cari, Beranda, Pengaturan, dan Profil
  dirapikan menjadi modul-modul yang lebih kecil agar lebih mudah
  dirawat; tampilan dan perilaku tidak berubah.
- Struktur internal layar Detail (episode, tab, dan lembar unduhan)
  dirapikan menjadi modul-modul yang lebih kecil agar lebih mudah
  dirawat; tampilan dan perilaku tidak berubah.
- Struktur internal pembaca manga dan novel (navigasi halaman,
  terjemahan, dan pengaturan baca) dirapikan menjadi modul-modul
  yang lebih kecil agar lebih mudah dirawat; tampilan dan perilaku
  tidak berubah.
- Struktur internal pemutar video (layar pemutar, kontrol, lembar
  audio/subtitle, pemutar TV, dan peluncuran pemutar bawaan)
  dirapikan menjadi modul-modul yang lebih kecil agar lebih mudah
  dirawat; tampilan dan perilaku tidak berubah.
- Struktur internal pemutar bawaan Android dan TV serta registrasi
  kanal aplikasi utama dirapikan menjadi modul-modul yang lebih
  kecil agar lebih mudah dirawat; tampilan dan perilaku tidak
  berubah.
- Struktur internal layar Detail TV dirapikan menjadi modul-modul
  yang lebih kecil agar lebih mudah dirawat; tampilan tidak
  berubah.
- Keadaan layar Detail (memuat, gagal, atau konten tampil) kini
  dimodelkan sebagai fase yang tegas di ponsel dan TV, termasuk
  alasan kegagalan yang selalu tunggal (koneksi/penyedia atau
  tantangan verifikasi sumber); tampilan dan perilaku tidak
  berubah.

### Deprecated
- Kontrak backend 5 permukaan kini terinventaris jujur di
  `docs/BACKEND-CONTRACT.md` (Supabase functions/migrations, 7 Worker
  Cloudflare + pustaka observability, paket Vercel yang belum
  terintegrasi ke `site/`, server/sync lama, situs) dengan gate test
  drift: kontrak client tanpa lawanan server atau permukaan baru
  tanpa inventaris menggagalkan test. `migrate-account` (tanpa
  pemanggil client) dan paket domain kustom ditandai deprecated;
  klaim basi "branch situs belum merge" di README paket Vercel
  dikoreksi.

### Removed
- Mode Anak dihapus: Hutatsu adalah aplikasi untuk remaja.
  Profil lama bertipe anak diperlakukan sebagai profil remaja
  biasa dan tidak terkunci. Konten/ekstensi 18+ hanya aktif
  bila pengguna menyalakan toggle 18+ (default mati); sumber
  yang belum dinilai tidak terkunci permanen.
- Jejak nama lama terakhir di wilayah Android dibersihkan: path
  builder lama yang tertanam sebagai string debug di pustaka native
  thumbnail seek (4 ABI) diganti nama builder Hutatsu dengan panjang
  sama, sehingga tidak ada lagi nama lama di teks maupun binary
  Android; label aplikasi, applicationId, skema tautan, dan nama
  channel semuanya Hutatsu.
- Tautan komunitas dan donasi lama yang tidak lagi berlaku.
- API pencatatan analitik bebas (custom event) dihapus; hanya
  pencatatan nama layar statis yang tersisa.

### Fixed
- Rotasi CI-fix vc23933: mirror Maven Central Google-hosted
  sebelum mavenCentral di settings+root gradle (Native CI
  a01e12a2 gagal 429 repo.maven.apache.org POM kotlin).
- Rotasi CI vc23932: test playback_resolver invalidateWinner pump sampai kedua sweep in-flight (flake shard12 vc23930).
- Rotasi vc23932: build.gradle.kts versi owner diterapkan persis di atas main vc23930 (komentar abiFilters/splits dirapikan owner, tanpa abiFilters konfigurasi), bump 23932.
- Rotasi CI-fix vc23930: hapus ndk abiFilters yang konflik dengan
  splits --split-per-abi (build CI vc23927 gagal konfigurasi AGP).
- Rotasi P0/CI vc23927: gate workflow split ABI diselaraskan (apksigner --print-certs per APK rilis, verifikasi+checksum debug per ABI di CI/nightly, urutan kategori changelog), suite fleet 16 shard di atas vc23926 (mock path_provider poster_card main).
- Rotasi CI-fix vc23926: mock path_provider per-file poster_card agar CachedNetworkImage tidak MissingPlugin di shard baru.
- Rotasi P0/CI vc23925: built-in tidak lagi di-purge sesudah seed
  di boot (ekstensi bawaan tetap tampil fresh-install), suite
  16 shard + APK split per ABI digabung di atas vc23924.
- Rotasi CI-fix vc23924: shard7 CI senyap 99 menit oleh satu test
  sinkron notify_write_deadline (pola regex handler-name 1,19 MB
  backtracking eksponensial pada literal bersarang; kini scanner
  linear + memo, 2:09 -> 0:03), suite dipecah 16 shard seimbang
  (maks ~2.127 test/shard, estimasi 46-55m, guard 150m tetap),
  grup bloc search_v2 init Hive sendiri (irisan shard), golden
  boot precache artwork torii sebelum capture.
- Rotasi CI-fix vc23924: grup bloc search_v2 menginisialisasi Hive
  sendiri (shard bisa menjalankannya tanpa grup history), dan golden
  boot memuat artwork torii sebelum capture.
- Rotasi CI-fix vc23923: mock path_provider global dicabut (widget
  binding global memasang mock HTTP 400 yang mematahkan suite test()
  polos berserver HTTP lokal); mock dipindah per-file ke home_screen_tv.
- Rotasi CI-fix vc23922: zona ketuk oversized satu sumbu dipertahankan
  sesuai pin siklus273 (dua sumbu/wholly offscreen tetap ditolak),
  mock path_provider global di flutter_test_config agar cache gambar
  tidak melempar MissingPluginException ke test pertama-per-shard,
  home_screen kembali ke baseline god-file, dan test jadwal Sabtu
  kembali ke tab Anime sesudah fling minggu menggeser tab view,
  kata late vc23921 dihapus (ratchet analyzer), dan suite CI/Release
  dipecah 8 shard sesudah shard 3 timeout dua run berturut.
- Rotasi CI-fix vc23921: zona ketuk di luar layar (0..1) ditolak utuh
  (jarum171), timer cek update saat launch dibatalkan bersama layar
  Home yang ditutup (pending-timer shell pertama-per-shard),
  MatchStore box tertutup membaca kosong/menulis no-op bukan
  HiveError, tunggu log sweep playback deterministik, dan golden
  onboarding memuat logo+wordmark sebelum capture.
- Rotasi RB6 vc23920: TapZone finite out-of-range utuh, banner
  Box<String> sah (siklus248), pin animasi/detail siklus126/127
  diselaraskan in-memory, gate umur dihapus dari host gate
  sync/mfa/account/metered/download/local-library, pin219
  tracker retry StateError; pin version code ke 23920.
- Rotasi CI-fix vc23919: pin animasi/detail siklus151/165 diselaraskan
  ke semantik siklus126 (in-memory berlaku, box asing zero-write),
  urutan kategori Unreleased dipulihkan, ratchet dynamic diturunkan;
  pin version code diselaraskan ke 23919.
- Rotasi CI-fix vc23916: whitelist Hive box Object/Object? di semua
  store (akar 80 fail CI vc23915) + timeout per test 120s, perbaikan
  33 unit test native Phone/Tv/Torrent, workflow Apple (pool Intel +
  cron jam sepi) + Patrol (Java zulu) + Podfile guard, dan republish
  index R2 (region auto, checksum when_required, transfer classic,
  dispatch dry-run default); pin version code diselaraskan ke 23916.
- Rotasi RB2 vc23911: stack lime siklus79-163 (box/junk
  fail-closed, hero tag) digabung ke main di atas vc23910;
  pin version code diselaraskan ke 23911.
- Rotasi CI vc23910: verifikasi dependensi Gradle untuk
  onesignal_flutter 5.5.2 diperbaiki (classpath AGP 7.0.0 plugin,
  SDK OneSignal 5.8.0 + transitifnya, trusted-key penandatangan
  sempit per komponen/versi) dan dependency lockfile Android
  diselaraskan (write-locks) sesudah OneSignal masuk vc23906 tanpa
  keduanya membuat konfigurasi Gradle CI/Native gagal; pin version
  code diselaraskan ke 23910.
- Rotasi RB1 vc23909: distribusi Java CI dan Native tests
  diganti Temurin ke Zulu sesudah API Adoptium offline membuat
  Java setup gagal; pin version code diselaraskan ke 23909.
- Rotasi RB1 vc23908: pin version code gate rilis/perangkat
  diselaraskan ke build internal saat ini sesudah CI vc23907
  (17.396 lulus, 2 gagal pin basi, 3 skip).
- Rotasi RB1 vc23907: baris Katalog Paket Hutatsu (pin Ed25519) tidak
  lagi mendorong baris Hutatsu keluar layar hub Providers (phone+TV);
  pembacaan tanggal rilis tanpa force-unwrap; baseline ratchet kualitas
  diukur ulang persis sesudah stack RB1 siklus248 mendarat dan SBOM
  diregenerasi dari lockfile saat ini.
- Rotasi RB1 vc23906: stack guava s.d. siklus248 mendarat di atas
  vc23905 — lokalisasi onboarding/settings/auth/backup 12 bahasa,
  gate umur dihapus dari sync/backup, tracker AniList/MAL/Simkl/
  BetaSeries/MangaBaka fail-closed (generation, label/avatar,
  cast/id kanonik), sync/notify/auth/reading/zmode/torrent
  payload korup fail-closed, redaksi log, OneSignal init
  non-blokir, katalog index Cloudflare + pin Ed25519/UI katalog.
- Rotasi RB6 vc23905: verifikasi dependensi Gradle di runner
  bersih diperbaiki (keyserver ubuntu/openpgp terdaftar,
  trusted-keys plugin Kotlin/AGP/error_prone ter-embed,
  checksum guava-parent/groovy) — Build debug APK CI vc23901 merah
  karena kunci tak terunduh dari keyserver bawaan.
- Rotasi RB5 vc23900: stack plum+box1 s.d. siklus118 mendarat —
  backup library/sources terbaca saat box terbuka sebagai
  Box<Object?>/dynamic/Map, string l10n yatim dicabut 12 bahasa,
  pesan terkunci sumber terlokalisasi, pin ratchet/parity/backup
  rules diukur ulang persis dengan alasan rotasi.
- Rotasi RB4 vc23899: layout preview widget episode berikut
  diperbaiki (ImageView mark torii di dalam root horizontal,
  XML sah) sesudah build debug APK CI gagal parse resource.
- Rotasi RB4 vc23898: pin gate CI hardening diselaraskan ke
  hang guard baru (job 105, Test 60 menit).
- Rotasi RB4 vc23897: hang guard step Test CI 45 -> 60 menit
  (suite 16.340 test sehat melewati 45 menit di runner 2-vCPU;
  bukan gagal test) dan guard job 90 -> 105 menit.
- Rotasi RB4 vc23896: stack durian+yuzu siklus43-102 mendarat di
  atas vc23895 (deadline/busy/Retry settings-home-notify, scanner
  needle/deadline, ikon torii satu mark); gate umur dan Google
  tidak kembali, nama lama grep nol, l10n dan SBOM regenerasi
  nol diff.
- Rotasi RB3 vc23895: stack plantain+luna siklus75-95 mendarat di
  atas vc23894 (detail/sync tanpa gate umur, gate CSS fail-closed,
  jadwal airing partial fail-closed) + sapuan nama lama main+server
  sampai grep nol; gate umur dan Google tidak kembali, l10n dan
  SBOM regenerasi nol diff.
- vc23894: entri allowlist LICENSE basi terakhir dihapus (sisa 1 hit-line sesuai LICENSE aktual).
- vc23893: allowlist legacy-trace diselaraskan ke LICENSE hasil Update LICENSE (2 baris nama lama hilang, ratchet root 6 ke 4, pengetatan).
- Rotasi RB2 vc23892: perbaikan build debug APK CI — regex
  host IPv4-mapped IPv6 pada fetch novel native memakai escape
  Kotlin yang sah (`\\d`, `\\.`), semantik pemeriksaan host
  privat tidak berubah.
- Rotasi RB2 vc23891: CI hijau lagi sesudah stack gabungan —
  inventaris sapuan profil mencakup riwayat terjemahan, mute
  chat party, dan progres EPUB (purge per identitas saat profil
  dihapus), preset filter pencarian ikut backup pengaturan,
  tags/creators baris tersimpan ikut transfer antarperangkat,
  workflow regenerasi golden mencakup semua pemilik golden dan
  workflow regenerasi ikon peluncur torii kembali dengan job
  generate read / commit write terpisah, pengaturan pemutaran
  tidak lagi crash saat registry Danmaku belum terdaftar, dan
  baseline ratchet diukur ulang persis dengan alasan tertulis.
- Rotasi RB2: reader komik sheet chapter/pengaturan, autoWebtoon,
  sumber bawaan streaming/novel, dan detail film/novel kembali
  utuh tanpa duplikat union.
- Gerbang interaksi stack: pencarian pengaturan menemukan
  bagian terjemahan manga, pesan error instalasi sumber tidak
  lagi memakai status/jumlah palsu, purge riwayat terjemahan
  tercatat di log error, dan inventaris ratchet diukur ulang.
- Gate ratchet analyzer CI hijau lagi tanpa menaikkan baseline:
  penulisan durable dan single-flight box penyimpanan lokal
  kini bertipe generik eksplisit.
- Boot dan penyimpanan lokal lebih tahan: inisialisasi storage
  single-flight dengan batas waktu, flag selesai onboarding
  ditulis durable (flush) tetap berbatas waktu, jadi restart
  tidak mengembalikan tamu ke login dan Skip tidak menggantung.
- Ikon peluncur resmi gerbang torii vermilion: alias dan
  resource ikon lama dihapus, favicon landing memakai torii.
- Instalasi segar nol input langsung ke Home berisi konten:
  layar masuk menampilkan penyedia login yang terkonfigurasi,
  lewati onboarding tidak lagi menggantung, dan tamu tidak
  kehilangan sesi saat aplikasi dibuka ulang.
- Gate CI/SBOM hijau lagi sesudah stack Echo: SBOM diregenerasi
  sesudah dependensi ikon lama dicabut, golden boot torii
  diregenerasi, pemilik golden backup masuk workflow regen,
  inventaris registrasi DI + indeks pencarian pengaturan
  disinkronkan, dan ratchet dynamic/catch kosong/god file/
  setState diturunkan dari akar (controller rak musik).
- Gate CI hijau lagi sesudah stack komik bawaan: seeding
  sembilan sumber manga pindah ke berkasnya sendiri,
  workflow regenerasi golden mencakup pemilik golden
  komik/perpustakaan lokal, dan test hapus buku lokal
  menunggu rantai IO selesai, bukan settle tetap.
- Peta hitungan situs logging disinkronkan dengan empat
  situs warning baru dari catch kosong yang kini mencatat
  kegagalannya, sehingga gate observability kembali hijau.
- Gate kualitas CI hijau lagi tanpa menaikkan baseline:
  layar katalog film/novel/embed memakai ValueNotifier
  (setState kembali ke baseline), State baru membuang
  resource-nya, lookup GetIt berulang dikonsolidasi,
  dynamic/late/force-unwrap dan catch kosong diturunkan
  di akar, file pencarian menyusut di bawah ratchet,
  workflow regenerasi golden mencakup semua pemilik
  golden, dan player embed film terdaftar sebagai
  pengecualian JS kedua dengan allowlist navigasinya.
- CI hijau lagi sesudah fitur layar Perpustakaan/Reader/Detail/Pusat
  Unduhan: pilih massal Perpustakaan kini hidup di berkasnya sendiri
  (controller + bilah massal + overlay centang poster), keadaan
  kosong Perpustakaan dan tab jenis (Anime/Manga/Novel) ikut
  dipisah, dan lookup store yang berulang diganti satu resolusi
  yang dipakai ulang — perilaku layar tidak berubah, gate ratchet
  god-file/setState/GetIt/force-unwrap kembali di bawah baseline
  tanpa menaikkan baseline mana pun (baseline god-file dan GetIt
  justru turun mengikuti angka baru).
- Onboarding tidak lagi mengklaim aplikasi datang tanpa sumber
  bawaan: teks TV ditulis ulang di 12 bahasa (sumber bawaan siap,
  tambah repositori kapan saja) dan layar setup personal kini
  berbahasa Indonesia/Inggris penuh, bukan hardcode Inggris.
- Vektor uji AES-CTR harness JS dihitung ulang untuk plaintext
  Hutatsu, jadi harness provider native tidak lagi merah karena
  vektor basi.
- Tombol login X tidak lagi hilang: proyek Supabase tidak
  mencantumkan kunci `x` di settings auth padahal provider X
  aktif, jadi aplikasi kini memprobe endpoint authorize untuk
  provider yang kuncinya absen dari settings (302 = aktif,
  400 = mati, hasil tak pasti = error jujur bisa dicoba lagi)
  alih-alih menyembunyikan tombolnya selamanya.
- Gate unduhan berbasis identitas dipindah keluar dari file
  injector utama ke modul DI tersendiri tanpa mengubah perilaku
  fail-closed-nya, sehingga injector kembali di bawah batas
  ukuran file yang dijaga gate arsitektur.
- Gabungan enam klaster fix39: tiga `late` baru dari dialog auth dan
  overlay koneksi dihilangkan di akar (controller dibuat di initState, listenable overlay jadi getter) supaya
  hitungan `late` global kembali ke baseline ratchet 503 tanpa
  menaikkan baseline.
- Dialog lompat-ke-episode di halaman tonton tidak lagi merusak
  tampilan sesudah ditutup: controller teksnya kini dimiliki dialog
  itu sendiri dan dibuang sesudah animasi keluar selesai, bukan
  tepat saat dialog ditutup ketika kolom teksnya masih digambar.
- Gerbang CI/native kembali selaras: workflow regenerasi golden
  kini mencakup seluruh file pemilik golden (regenerasi lalu
  verifikasi polos, commit hanya direktori golden), kontrak
  `abiFilters` universal tiga ABI dipin pada sintaks blok
  tunggalnya, dan gate izin mikrofon menunjuk lokasi sheet
  pencarian suara yang baru.
- Dialog edit nama akun dan lupa kata sandi tidak lagi memakai
  `TextEditingController` yang sudah di-dispose saat animasi keluar
  dialog berjalan: kedua dialog kini memiliki controller-nya sendiri
  dan men-dispose di `State.dispose()`. Golden boot bahasa Arab
  (phone/fold/TV) diperbarui mengikuti terjemahan permukaan boot yang
  masuk sebelumnya; tidak ada perubahan layout atau perilaku boot.
- Toast gagal menghapus entri tracker kini lewat jalur error yang
  sama dengan toast kegagalan lain, peta hitungan logging/
  observability disinkronkan dengan situs sah ronde audit
  (kegagalan adapter berkode, catch yang kini tercatat tipenya,
  watchdog boot), rute video lokal di test analitik rute memakai
  registrasi builder yang sama seperti boot, dan kegagalan tulis
  AniList terkunci sebagai pengecualian tracker bertipe transient
  untuk antrean retry.
- Empat gerbang kualitas yang tertinggal sesudah gabungan audit
  kembali hijau di akar tanpa melonggarkan test: antrean retry
  tracker terklasifikasi tidak pernah di-restore dari backup
  (tulisan tertunda terikat akun), entri allowlist host font
  yang sudah mati dibuang, fixture auth memakai tenggat tetap
  alih-alih jam dinding, dan hitungan dynamic/late/force-unwrap
  diturunkan lagi ke baseline ratchet.
- Gate state/DI/Hive hijau lagi tanpa menaikkan baseline:
  lookup GetIt turun ke 2.708 (pemicu sync resume lewat callback
  konstruktor, hub tracker terselesaikan sekali di batas sheet,
  lookup profil injector dikonsolidasi), `setState` kembali ke
  baseline (status fetching repo dan tombol lanjut overlay auth
  jadi `ValueNotifier`, reset busy/saving tracker didedupe), dan
  box antrean retry tracker kini dimiliki
  `tracker_retry_store.dart` serta masuk inventaris Hive.
  Pin registrasi DI mengakui `SyncTriggerController` dan definisi
  `sl` di `injector_init_once.dart`.
- Gabungan ronde audit: kategori changelog diurutkan ulang dan file besar yang tumbuh karena ronde lain dipecah (state auth, tag sumber, init DI, tipe playback) supaya ratchet god-file kembali hijau tanpa melonggarkan baseline.
- Boot tidak lagi bisa berhenti di splash mati: tahap boot yang macet
  atau melempar error kini ditandai gagal dan menawarkan
  Retry/Lanjutkan (tanpa lanjut otomatis), rute login yang rusak
  jatuh ke rute cloud, kotak splash menunggu deteksi Apple TV, dan
  Try again tidak lagi balapan dengan boot lama.
- Pilihan font subtitle/UI non-bundled (Poppins, Roboto, Open Sans, Lato,
  Montserrat, Rubik, Source Sans 3) kini benar-benar bisa diunduh: sumber
  unduhannya diarahkan ke `assets/fonts/` di repo publik Hutatsu sendiri,
  bukan lagi host placeholder yang tidak akan pernah ter-resolve. Nunito
  yang memang ter-bundle di APK juga tidak lagi diperlakukan sebagai
  unduhan.
- Semua ekosistem ekstensi kini berbagi satu kontrak kegagalan yang
  sama: error dari adapter mana pun terklasifikasi ke kode stabil yang
  sama (tidak termuat, timeout, terblokir Cloudflare, offline, batas
  laju, jaringan, parse, ditolak gerbang kepercayaan, kegagalan
  provider), kesehatan sumber mencatat timeout/blokir dari kode itu
  bukan dari tebakan teks, dan baris Beranda cadangan yang gagal tidak
  lagi hilang diam-diam melainkan tercatat dengan kodenya. Pemuatan
  DEX tetap satu pola verifikasi hash/tanda tangan sebelum classloader
  dibuat, kini digerbang test per adapter.
- Mode penyamaran kini gagal-tertutup: kotak penyimpanan privasi yang
  rusak, nilai tersimpan yang tidak valid, atau kegagalan membaca
  tidak lagi diam-diam melanjutkan perekaman riwayat/pelacakan dan
  tidak lagi memblokir aplikasi saat dibuka — perekaman dijeda dan
  aplikasi tetap bisa lanjut secara lokal sampai pengguna mematikan
  mode penyamaran secara eksplisit. Lapisan pemeriksaan koneksi akun
  lama juga tidak lagi menahan fokus tanpa batas: sesudah masa tenggang
  ada tombol Lanjut, dan layar "siap" selalu bisa dilewati.
- Login provider tidak lagi hilang seumur aplikasi sesudah satu
  kegagalan jaringan saat memuat pengaturan provider: kegagalan
  dilaporkan jujur dengan tombol coba lagi dan tidak di-cache,
  jadi tombol provider pulih tanpa restart begitu jaringan
  kembali. Retry inisialisasi Supabase sesudah timeout tidak
  lagi mengaku sukses palsu, identitas tersimpan tetap tampil
  (dengan tanda sambung ulang) bila Supabase belum terinisialisasi,
  dan sesi dari tautan callback yang tidak diminta tidak lagi
  diadopsi saat aplikasi baru diluncurkan oleh tautan itu.
- Siklus modul dua arah diputus sembilan pasangan: tipe/fungsi bersama (filter dan musim episode, jadwal rilis) turun ke core/models, widget TV dan sheet pencarian suara ke core/ui, transisi rute pengaturan ke core/routing, pembaca gambar CBZ ke core/reading, sheet tautan episode dan pemilih sumber TV ke player, layar lokasi unduhan ke downloads, dan dua import tak terpakai dihapus. Pasangan modul bidirectional turun 112 menjadi 103 dan ratchet gate arsitektur diperketat.
- Kebocoran lapisan core ke features diputus: tipe/fungsi bersama (kunci URL repo saran, entri My List, kunci layout Home, pipeline gambar Detail) pindah ke core, sheet status daftar dan layanan tautan terbuka naik ke features, rute video lokal didaftarkan composition root. Gate arsitektur baru mengunci core hanya boleh mengimpor features dari boot/routing/di, dengan ratchet total dan pasangan modul dua arah yang hanya boleh turun.
- Retry boot tidak lagi menumpuk listener: semua listener dan
  subscription yang dipasang saat inisialisasi tercatat dan
  dilepas sebelum run ulang/saat gagal, jadi satu perubahan
  memicu tepat satu sinkronisasi sesudah retry berapa kali pun.
  Inisialisasi preferensi streak yang ganda dihapus, dan
  pembersihan kunci profil saat profil dihapus kini ter-guard
  seperti pembersihan lain.
- Host `.invalid` disapu dari kode produksi: artwork pencarian suara
  tidak lagi merotasi GIF dari host yang tidak akan pernah ter-resolve,
  manifest backdrop pemilih profil kosong jujur sampai bucket artwork
  diterbitkan (tanpa fetch sia-sia tiap picker dibuka), dan default
  endpoint VPS menunjuk Worker sinkronisasi yang hidup supaya probe
  konektivitas boot tidak selalu menyimpulkan offline dan melewatkan
  sinkronisasi cloud — fitur VPS sendiri tetap mati sampai
  `VPS_SYNC_URL` diatur eksplisit. Gate test baru menolak host
  `.invalid` baru di `lib/` dan `cloudflare/` di luar allowlist
  eksplisit beralasan.
- Catch kosong kini jujur di download manager, echo player,
  backup sumber, Kotatsu, cast, media cache, provider,
  remote session, dan push: kegagalan yang dulu ditelan
  diam-diam kini tercatat sebagai warning diagnosable
  (jenis error + operasi + konteks, tanpa isi error), catch
  JS hardening membawa komentar bukti kenapa aman ditelan,
  dan gate ratchet baru mengunci total catch kosong agar
  hanya turun. `dispose()` DownloadManager kini terdaftar
  di injector sehingga reset/dispose GetIt benar-benar
  membatalkan subscription-nya.
- Duplikat intent-filter `hutatsu-remote://remote` di AndroidManifest
  dihapus (tersisa satu pendaftaran), dan ketiadaan skema URL di
  tvOS kini terdokumentasi sebagai keputusan disengaja di Info.plist:
  QR pairing dipindai HP (skema terdaftar di iOS/Android), TV
  menerima pairing lewat LAN Bonjour, dan app_links belum punya
  implementasi tvOS sehingga mendaftarkan skema hanya akan membuang
  tautan sesudah app terbuka.
- Deep link Android tidak lagi melempar unknown-route: handler
  deep-link bawaan Flutter dimatikan di AndroidManifest (sejajar
  iOS) supaya tautan ber-path seperti `hutatsu://room/CODE` dan
  callback tracker hanya ditangani sekali oleh app_links, dan
  callback login `hutatsu://auth-callback` tidak lagi memicu
  toast "blocked" palsu sesudah login provider berhasil.
- Kebocoran resource ditutup: controller teks dialog (nama akun,
  daftar AniList, kategori, lompat episode, pref sumber, kode
  ruang nonton bareng) kini di-dispose sesudah dialog tutup;
  sheet pilihan mirror dan layar detail musik tidak lagi membuat
  ValueNotifier baru yang tidak pernah di-dispose pada tiap
  repaint; widget Turnstile melepas channel JavaScript dan
  menghentikan halamannya saat dilepas; watch registry provider
  bisa di-cancel saat shutdown/reset; helper coroutine Kotlin
  yang meluncur tanpa pemilik (GlobalScope) dihapus, toast
  peringatan WebView kini diposting ke main looper. Gerbang test
  menjaga State pemegang resource tetap punya dispose dan
  GlobalScope tetap nol.
- Layar pertama tidak lagi campur bahasa Inggris: 12 kunci boot
  (tahap, gagal, coba lagi, lanjut) plus tab Jelajah/Untukmu, judul
  luring, dan status akun kini diterjemahkan di seluruh 12 bahasa,
  termasuk nilai Inggris yang tersisa di bahasa Indonesia. Gerbang
  test menjaga 16 kunci itu tetap terjemah di semua bahasa dan
  hitungan kunci belum terjemah tetap persis sama dengan baseline.
- Tidak ada lagi tombol mati: seluruh handler UI kosong di aplikasi
  kini nol. Baris Default audio yang sudah aktif, pill pindah di ujung
  daftar, tombol danmaku/refresh yang nonaktif, dan baris Close menu
  TV menjadi non-interaktif yang jujur; pull-to-refresh tab repositori
  ekstensi benar-benar memuat ulang indeks, Enter di kolom pemulihan
  PIN berpindah ke kolom berikutnya, dan tab pada miniatur navigasi
  kaca memilih tab awal. Gerbang test menjaga handler kosong tetap
  nol tanpa daftar pengecualian.
- Home tidak lagi tertinggal di skeleton selamanya bila profil
  berganti (purge cache) di tengah load: hasil profil lama dibuang
  dan Home memuat ulang untuk profil baru. State awal Home juga
  kini menampilkan skeleton, bukan panel kosong, selagi load
  pertama belum berjalan.
- Tracker jujur + retry: kegagalan tulis tracker tidak lagi ditelan —
  Apply menampilkan hasil per-tracker (gagal/antre retry), dan kegagalan
  transient (offline/timeout/429/5xx) masuk antrean retry persisten yang
  diputar ulang saat koneksi kembali, bukan hilang diam-diam.
- Verdict CI tidak lagi hilang di tengah jalan: run push main antre
  (cancel-in-progress hanya untuk pull request), semua workflow
  memakai `flutter pub get --enforce-lockfile` supaya dependensi
  persis lockfile yang diaudit SBOM, artefak debug CI/nightly
  dibuktikan memuat ABI armeabi-v7a + arm64-v8a + x86_64 tanpa
  folder x86, fallback unduhan QuickJS untuk test dipin sha256
  (bukan hanya cek ukuran), dan blok `abiFilters` ganda di
  build.gradle.kts dihapus.
- Gerbang SBOM CI tidak lagi gagal hanya karena version code naik:
  metadata SBOM memakai version name rilis tanpa nomor build, dan
  lisensi paket SDK Flutter ditemukan juga tanpa `FLUTTER_ROOT`.
- Pemicu sync: antrean sinkronisasi kini ter-flush otomatis saat
  konektivitas kembali dan saat aplikasi resume (ter-debounce jadi
  satu flush, tetap menghormati mode incognito, tamu, dan lease
  perangkat lain), bukan hanya saat enqueue/baca/manual. Respons
  429 kini menghormati header `Retry-After` server (detik maupun
  tanggal HTTP, dibatasi 1–300 detik) alih-alih menunggu tetap
  30 detik.
- Gerbang rilis: workflow release kini wajib lolos verifikasi pada
  SHA yang sama sebelum membangun artefak — tag harus cocok dengan
  versi pubspec, `flutter analyze` (ratchet info 0), suite test
  penuh, serta kesegaran SBOM + audit lisensi/OSV. Draft rilis
  melampirkan SBOM dan `SHA256SUMS.txt` di samping AAB/APK, dan
  catatan rilis diambil dari CHANGELOG, bukan dibuat otomatis.
  Gerbang Paket 5 owner (keystore + secret signing) tidak berubah.
- Boot tidak lagi berhenti di layar error sesudah memilih Lanjutkan
  pada tahap non-kritis yang gagal (mis. Firebase tidak tersedia):
  registrasi ganda penyimpanan preferensi judul yang membuat
  inisialisasi dependensi selalu gagal dihapus, inisialisasi kini
  aman dipanggil ulang sesudah kegagalan parsial (percobaan ulang
  mulai dari wadah kosong, bukan menabrak registrasi sisa), dan
  percobaan ulang Firebase memakai aplikasi yang sudah terinisialisasi
  alih-alih menginisialisasi ulang. Aplikasi lanjut ke beranda dalam
  mode degradasi dengan fitur Firebase mati sampai tahap itu berhasil.
- Deklarasi ganda penerusan tombol native TV di Android
  dihapus; satu set tombol dan satu kanal yang tersisa.
- Baris transfer kini memakai tipe peta `Object?` pada jalur
  pengisian tahun rilis dan pemulihan jurnal, sehingga ratchet
  `dynamic` tetap pada baseline tanpa mengubah perilaku.
- Golden boot kini menampilkan logo kanonis bulan sabit + katana
  di semua ukuran layar; golden detail dan pratinjau remote
  diselaraskan dengan tipografi aplikasi saat ini.
- Gerbang dokumen dan hitungan terkunci diselaraskan dengan keadaan
  repo: dokumen kebijakan, cutover, model ancaman, audit danmaku,
  dan rencana merge dibaca dari folder dokumen; konfigurasi paket
  ekstensi dinyatakan apa adanya (namespace penyimpanan asli sudah
  terpasang, layanan tetap belum live selama konfirmasi billing
  belum ada); baris audio bawaan tunggal dan tombol pekan jadwal
  TV yang mentok kini tampil nonaktif jujur, bukan tombol kosong.
- Tile Remote di profil kini mengikuti bahasa aplikasi (sebelumnya
  labelnya selalu bahasa Inggris), dan snapshot Detail offline kini
  benar-benar dikecualikan dari Auto Backup serta transfer perangkat
  (sebelumnya domain backup-nya salah dan bagian cloud-backup
  kehilangan pengecualian itu, jadi salinannya bisa ikut pindah
  perangkat).
- Riwayat pencarian tidak lagi melempar error bila penyimpanan lokal
  belum terbuka; pencarian dan saran ketik tetap jalan dengan riwayat
  kosong sampai penyimpanan siap.
- Daftar episode Detail tidak lagi tersendat pada serial panjang
  yang episodenya tanpa nomor: peta posisi episode semusim kini
  dibangun sekali per tampilan, bukan sekali per baris yang
  terlihat. Pada musim 1.100 episode, biaya resolusi nomor untuk
  50 baris turun dari terukur 3,2 ms menjadi 0,07 ms per frame,
  dan gerbang anggaran frame menjaga pola lama tidak kembali;
  baris Home juga dijaga tetap dibangun malas sebatas jendela
  layar ditambah cache gulir terbatas.
- Sleep timer Echo kini menghitung sisa waktu dari jam monotonik,
  bukan jam dinding: perubahan jam perangkat (koreksi NTP, ganti
  jam manual, pindah zona waktu) tidak lagi memperpanjang atau
  memperpendek hitung mundur, dan sisa waktu tidak pernah terbaca
  melebihi durasi yang dipasang.
- APK universal kini benar-benar universal: satu paket tanpa ABI
  splits berisi armeabi-v7a, arm64-v8a, dan x86_64 (sebelumnya
  x86_64 ikut dibuang sehingga build "universal" sebenarnya
  arm-only). Torrent dan mesin suara Piper juga bekerja di x86_64.
  x86 32-bit tetap tidak didukung karena Flutter tidak menyediakan
  engine rilis untuknya.
- Daftar Saya di atas 500 baris tidak lagi menggandakan item dan
  menghilangkan item tertua saat dimuat dari cloud.
- Rekomendasi, widget, Spotlight, Live Activity, dan lirik tidak
  lagi bisa menampilkan konten dewasa ke profil anak, mode
  penyamaran, atau layar terkunci.
- Nama file unduhan pada notifikasi dan judul remote TV kini
  mengikuti gerbang privasi yang sama dengan permukaan lain.
- Indikator memuat pemeran/relasi di Detail kini benar-benar
  menyala selama data tambahan itu diambil, dan tantangan
  verifikasi sumber yang muncul saat menyegarkan halaman Detail
  selalu ditampilkan, tidak lagi bisa tersembunyi di balik
  indikator memuat.
- Navigasi remote D-pad di Detail TV tidak lagi melompat diagonal
  melewati kartu pemeran/relasi atau mengganti section sendiri:
  kiri/kanan kini bergerak sebaris, bawah masuk ke baris terdekat,
  dan atas kembali ke pill section yang sedang terpilih.

### Security
- Backend yang tampak ganda ditegaskan satu jalur resmi: pairing TV
  resmi adalah Edge Function Supabase `pair-tv` yang dipanggil langsung
  aplikasi; paket web Vercel adalah front-end belum terintegrasi yang
  hanya meneruskan ke fungsi itu, bukan implementasi pairing kedua.
  Login BetaSeries kini terikat nonce `state` acak per connect —
  callback yang state-nya hilang atau tidak cocok ditolak — dan empat
  titik CORS wildcard (pair-tv, betaseries-oauth, r2-assets, log-intake)
  dibuktikan aman tertulis tanpa kredensial cookie, dikunci gate baru
  supaya wildcard berikutnya tidak muncul diam-diam.
- Pengerasan native: service latar unduhan dan receiver watchdog
  plugin tidak lagi diekspor ke aplikasi lain (semua start-nya
  intent eksplisit se-aplikasi), receiver Watch Next hanya
  menanggapi broadcast sistem yang sah, WebView Turnstile hanya
  boleh menavigasi ke origin tantangan Cloudflare via HTTPS
  (skema `data:`/HTTP/host lain ditolak sebelum menyentuh bridge),
  channel native mati tanpa pemanggil Dart dihapus, listener
  Bluetooth receiver gagal dengan status izin bernama saat
  Nearby devices belum diizinkan, dan penolakan akses galeri
  untuk screenshot berhenti eksplisit. Gerbang test baru memin
  daftar izin runtime + titik request-nya, komponen exported,
  dan kontrak nama channel Dart↔native.
- Seluruh GitHub Actions workflow kini pin SHA commit penuh:
  24 titik `uses:` di 7 workflow (checkout, setup-java,
  flutter-action, upload-artifact, setup-node, action-gh-release,
  android-emulator-runner) tidak lagi memakai tag mayor yang bisa
  berpindah, melainkan SHA 40 karakter terverifikasi dari repo
  resmi masing-masing action dengan komentar versi rilisnya.
  Test penjaga gagal tertutup bila tag/branch/SHA pendek kembali
  masuk workflow mana pun, dan pembaruan pin wajib verifikasi
  ulang atau lewat PR Dependabot yang direview manual. Pin ini
  bukan bukti workflow pernah berjalan hijau di GitHub — itu
  tetap menunggu push dan run nyata.
- Panel cast jalur Dart murni tertutup untuk profil Anak, mode
  incognito, identitas yang belum termuat, dan media 18+ tanpa
  toggle dewasa — sebelum discovery, sesi, atau metadata
  disentuh, dan gate yang menutup di tengah sesi memutus sesi.
  UI tidak pernah mengirim judul, poster, atau label subtitle
  ke perangkat cast; header rahasia tetap di proxy lokal
  aplikasi dan tidak pernah diteruskan ke target, URL
  berkredensial ditolak, dan jalur ini menolak berjalan selama
  cast bawaan aktif agar proxy bersama tidak diganggu.
- Persiapan signing rilis (Paket 5) gagal tertutup: build rilis
  yang diwajibkan bertanda tangan kini menolak jalan tanpa
  `key.properties` alih-alih diam-diam memakai kunci debug,
  file signing yang tidak lengkap/placeholder ditolak dengan
  menyebut nama kunci saja (nilai tidak pernah dicetak), dan
  workflow rilis menulis keystore + `key.properties` mode 0600
  dengan escaping properties yang benar, membuktikan alias
  keystore ada sebelum build, dan membuktikan sertifikat
  penanda tangan APK adalah kunci owner (bukan kunci debug)
  sesudah build. Keystore owner sendiri belum ada; tidak ada
  secret yang dibuat atau dikarang untuk itu.
- Planner cast tertutup untuk profil Anak, mode incognito,
  identitas yang belum termuat, persetujuan cast yang belum
  diberikan, serta plugin/media 18+ tanpa toggle dewasa —
  sebelum discovery, sesi, transport, atau metadata disentuh;
  penolakan di tengah sesi membuang sesi dan melupakan
  perangkat hasil discovery. Profil target tidak dapat membawa
  alamat atau kredensial, batas kemampuan ditegakkan sebelum
  connect (fakta tak diketahui tidak pernah diklaim cocok), dan
  judul/poster konten dewasa tidak pernah dikirim ke perangkat
  cast atau log.
- Audit adversarial sandbox ekstensi terkelola: URL
  entry/artefak/homepage plugin kini menolak port eksplisit
  non-443 serta karakter bidi/zero-width/surrogate tunggal
  (mentah maupun ter-encode berlapis) tanpa crash parser;
  pin hash `entrySha256` dapat dinyatakan di manifest,
  divalidasi, dan terikat persetujuan gate (executor tetap
  wajib memverifikasinya sebelum entry ditafsirkan, kode
  arbitrer tetap tidak dijalankan); index menolak
  entry/artefak/hash duplikat antar-id; nama kredensial
  csrf/xsrf/nonce/verificationCode tertangkap; gate
  memutuskan NSFW sebelum URL ditafsirkan dan menolak
  downgrade/rebuild versi sama bila versi terpasang
  dinyatakan; pin kepercayaan DEX dan info signer yang
  korup gagal tertutup utuh.
- Badge ikon aplikasi tertutup total untuk identitas yang
  belum termuat, profil Anak, mode incognito, dan notifikasi
  yang mungkin berisi konten dewasa tanpa toggle 18+ — badge
  dibersihkan, bukan ditampilkan sebagian. Seam badge tidak
  pernah menerima judul atau isi notifikasi (hanya angka),
  tidak meminta izin notifikasi/badge, membersihkan badge
  saat ganti profil/akun dan logout, dan melaporkan platform
  tak didukung (termasuk tvOS) apa adanya tanpa mengklaim
  sukses.
- Log redaction now covers `Authorization: Basic/Bearer` credentials,
  whole `Cookie`/`Set-Cookie` headers, `access_token`/`client_secret`
  style keys, URL userinfo and signed-URL query parameters, and
  quoted `title=`/`query=` values, across the in-app log, log
  export/upload and crash reports. Kids and incognito sessions drop
  log bodies fail-closed (static tag only) and clear the previous
  log, so titles and searches from those sessions never reach a log
  file, share sheet, upload or crash dashboard. (`talker_flutter`
  5.3.0 was audited and not adopted: it duplicates the existing
  logger/crash sinks and stores raw unredacted history.)
- Background refresh Android kini fail-closed: langganan CloudStream
  hanya dimirror ke worker latar untuk profil dewasa yang termuat,
  tidak pernah saat mode Anak/incognito, sumber dewasa hanya di
  belakang toggle 18+, dan ganti profil langsung menonaktifkan
  worker beserta judul yang tersimpan. Worker juga mencoba ulang
  kegagalan tak terduga dengan backoff eksponensial terbatas.
  (`background_fetch` 2.0.2 diaudit dan tidak dipasang: duplikat
  BGTask iOS + WorkManager Android yang sudah hidup.)
- Cache katalog tertutup untuk identitas yang belum termuat dan
  media 18+ tanpa toggle dewasa, serta di-bypass total untuk
  profil Anak, mode incognito, media dewasa, dan query
  pencarian — tanpa membaca atau menulis cache. Request
  ber-auth/cookie/API key dan URL berkredensial ditolak seam
  ini, respons `private`/`no-store`/`Set-Cookie` tidak pernah
  disimpan, kunci cache berupa hash tanpa judul atau token,
  dan entri tidak pernah disajikan lintas profil atau melewati
  umur maksimum tujuh hari.
- Manga page translation now fails closed for anything that leaves
  the device: online translation and model downloads are blocked
  under Kids profiles, incognito mode, or before the profile
  identity has loaded. On-device OCR and offline translation keep
  working locally, and page text is never logged.
- Cast jalur baru tertutup untuk profil Anak, mode incognito, dan
  identitas yang belum termuat, serta media 18+ tanpa toggle dewasa
  — sebelum discovery dimulai. Judul, poster, dan label subtitle
  konten dewasa tidak pernah dikirim ke perangkat cast atau log,
  URL berkredensial ditolak, header rahasia tidak pernah diteruskan
  ke target (tetap di proxy lokal aplikasi), dan logger paket
  dipaksa diam agar URL tidak bocor ke log.
- Katalog Ekstensi Terkelola fail-closed untuk profil Anak,
  mode samaran, dan identitas yang belum termuat; entri dewasa
  hanya tampil saat toggle sumber 18+ aktif. ID katalog ganda
  dibuang seluruhnya agar entri komunitas tidak dapat menyamar
  sebagai entri resmi, dan aksi pasang komunitas memeriksa ulang
  gate pada saat diketuk.
- Matriks subtitle Detail fail-closed untuk profil anak,
  mode samaran, dan profil yang belum termuat: tidak tampil
  dan tidak membaca data unduhan/favorit saat terblokir,
  bahasa tidak pernah dikarang dari nama sumber, host, atau
  region locale, dan favorit tersimpan terpisah per akun
  dan profil.
- Subtitle presets are strictly validated (closed source,
  format, font, and outline enums, capped style ranges and
  ±60s offset, no credential fields, no duplicate JSON keys),
  presets naming the official online source require explicit
  network consent plus your opt-in and your own online-subtitle
  setting before any plan is made, and adult items only use
  adult presets on NSFW plugins with the 18+ toggle on;
  Kids/incognito/unloaded profiles are blocked first.
- TTS voice profile entries are hash-pinned, strictly
  validated and fail closed for Kids/incognito profiles;
  the declarative path gets no network, storage, download
  or notification access, chapter text never leaves the
  device through it, adult content needs the 18+ toggle,
  and a profile can only tighten the user's own rate and
  utterance limits. No third-party code is run.
- Poster profiles require the single metadata capability
  with explicit approval, fail-closed for
  Kids/incognito/unloaded profiles. Extra hooks, credential
  fields, wildcard/private/blacklisted/punycode hosts, and
  provides claims beyond the declared artwork are rejected.
  NSFW candidates and NSFW sources are filtered unless the
  host 18+ toggle is on, so NSFW posters cannot leak into
  Kids through this path, and profile caps can only tighten
  host decode/cache limits.
- Lirik plugin diblokir total untuk profil anak, mode samaran,
  dan sebelum identitas profil termuat; trek atau lirik
  eksplisit tidak tampil saat pengaturan 18+ mati, dan hasil
  yang diblokir tidak membawa teks lirik maupun metadata trek.
- Plugin Backup/Import tidak dapat meminta format plaintext atau
  asing, bundle di luar deklarasinya, atau nama berkas traversal;
  impor wajib pin sha256 persis yang dikonfirmasi pengguna dan ack
  wajib sama persis hash/ukuran/format/bundle, dengan profil
  anak/incognito/identitas belum termuat ditolak sebelum data
  dibaca dan tanpa jalur network/kredensial untuk plugin.
- Plugin aksesibilitas tidak dapat mengecilkan teks di bawah skala
  sistem, menurunkan kontras di bawah AA, atau mengganti label
  kontrol screen reader; profil anak/incognito ditolak.
- Kecepatan putar musik tidak pernah bocor antar akun atau
  profil, termasuk saat backend gagal atau menggantung:
  pemutaran berhenti jujur dengan posisi tersimpan, bukan
  berbunyi di kecepatan profil lain. Mode samaran tidak
  membaca maupun menulis kecepatan tersimpan, dan hanya
  angka kecepatan yang disimpan — tanpa judul, URL, atau
  header.
- The search capability is now sensitive: it requires explicit
  per-capability consent bound to the exact manifest. Presets
  are strictly validated (genre allowlist, closed enums, size
  caps, no credential fields, no duplicate JSON keys), adult
  presets only work on NSFW plugins with the 18+ toggle on, and
  Kids/incognito/unloaded profiles are blocked before the user
  query is touched; queries are never logged by the plugin
  layer.
- Download policy entries are hash-pinned, strictly
  validated and fail closed for Kids/incognito profiles;
  a policy can only tighten the user's own download
  limits, never loosen them, unknown-size downloads
  reserve the full per-item budget, and queue planning
  is scoped so another profile's downloads are never
  planned or revealed. No third-party code is run and
  the plugin itself cannot write downloads.
- Cast is a sensitive per-capability permission, fail-closed
  for Kids/incognito/unloaded profiles and for 18+ plugins
  or media without the adult toggle. Adult titles and
  posters never reach the cast target or logs, target
  declarations cannot carry addresses or credentials, and
  media URLs must be clean HTTPS or a private-LAN host proxy.
- Menyalakan sumber 18+, katalog dewasa, atau sumber Aniyomi
  18+ di Pengaturan Privasi kini fail-closed: hanya profil
  dewasa yang sudah termuat dan masuk dengan sehat di luar
  mode penyamaran yang bisa menyalakannya, termasuk bila
  keadaan berubah saat dialog konfirmasi terbuka. Mematikan
  ketiganya selalu bisa dilakukan siapa pun.
- Gate ekstensi per-situs fail-closed: profil Anak, mode
  samaran, identitas belum termuat, sumber belum terbukti,
  dan konten belum dinilai/18+ tanpa toggle 18+ profil dewasa
  menolak pemasangan/aktivasi; entri 18+ disembunyikan dari
  profil Anak; hash artefak diverifikasi sebelum tercatat.
- Sideload bundles are size-capped before reading/decoding,
  reject path traversal, duplicate JSON keys, credential
  fields and non-canonical base64, and are blocked before
  parsing for Kids/incognito/unloaded profiles. A
  trust-on-first-use pin records manifest/artifact/entry
  hashes; a changed pin is rejected unless re-pinning is
  explicitly approved. No third-party code is run.
- Pengisian tahun rilis otomatis dari halaman Detail bersifat
  fail-closed saat mode penyamaran menyala (tidak menulis dan
  tidak menyinkronkan apa pun), terikat profil yang sedang
  aktif, dan tidak pernah mendorong baris profil lama ke akun
  baru bila akun atau profil berganti di tengah proses.
  Tahun tidak valid dari katalog, backup, transfer, atau
  sinkronisasi diperlakukan sebagai tidak diketahui, bukan
  ditebak atau dipaksakan ke rentang terdekat.
- Gerbang profil Anak pada Koleksi Cerdas kini fail-closed
  lintas salinan: bila satu salinan judul terbukti dewasa,
  semua salinan judul yang sama dari sumber atau katalog lain
  ikut disembunyikan dari profil Anak, termasuk lewat rantai
  identitas perantara. Profil yang belum termuat diperlakukan
  sebagai profil Anak sampai terbukti sebaliknya.
- Continue eksternal (Siri/widget/tautan) bersifat
  fail-closed: profil Anak, mode penyamaran, dan
  identitas belum termuat tidak membuka apa pun dan tidak
  menamai judul; judul dewasa hanya diputar langsung bila
  izin konten dewasa ekosistem sumbernya menyala, sumber
  berflag dewasa ikut diveto, dan membalik profil, mode
  penyamaran, izin, atau flag sumber di tengah proses
  membatalkan bukaan sepenuhnya.
- Pemutar penuh Echo bersifat fail-closed: lagu dewasa tidak
  menampilkan metadata atau transport apa pun saat sakelar
  konten dewasa mati, profil Anak aktif, mode penyamaran
  menyala, atau identitas belum termuat, termasuk bila
  gerbang menutup di tengah pemutaran. Sampul hanya dimuat
  dari alamat HTTPS publik tanpa kredensial dan tidak
  disimpan ke cache disk; mode penyamaran tidak memuat
  sampul sama sekali. Alamat stream dan header tidak pernah
  ditampilkan atau disimpan, dan antrean yang dipulihkan
  tetap berhenti sampai pengguna memutarnya lagi.
- Funnel Detail bersifat fail-closed: tamu, identitas belum
  termuat, profil Anak, mode penyamaran, dan mematikan
  analitik atau laporan crash masing-masing menghentikan
  seluruh pengukuran termasuk jejak crash-nya, peristiwa yang
  sudah antre dibuang saat sakelar dibalik, dan tidak ada
  judul mentah yang bisa ikut terkirim karena parameternya
  hanya label tetap.
- Prefetch Detail bersifat fail-closed: mode penyamaran
  memblokir semua persiapan spekulatif, profil Anak hanya
  judul yang terbukti aman, judul dewasa butuh izin konten
  dewasa untuk ekosistem sumbernya, dan sumber yang baru
  terbukti mati tidak dihubungi. Membalik profil, mode
  penyamaran, atau izin konten dewasa membatalkan persiapan
  beserta cache tebakannya, dan alamat stream tebakan tidak
  pernah disimpan ke disk.
- Langganan notifikasi jadwal rilis disimpan lokal per akun
  dan profil tanpa teks judul, dikecualikan dari backup
  otomatis dan transfer perangkat, dan ikut terhapus beserta
  alert terjadwalnya saat profil dihapus. Jadwal judul
  dewasa mengikuti gerbang konten dewasa yang sama dan
  tersembunyi untuk tamu, profil Anak, dan mode penyamaran.
- Handoff Detail lintas perangkat bersifat fail-closed: profil
  anak, mode penyamaran, tamu, dan identitas yang belum termuat
  tidak menulis dan tidak membaca posisi perangkat lain, judul
  dewasa tidak pernah ditawarkan ke profil anak, dan yang
  disinkronkan hanya identitas judul/episode serta posisi
  halaman — tanpa alamat stream, kredensial, token, atau
  riwayat mentah.
- Merge metadata Detail bersifat fail-closed: profil anak,
  tamu, mode penyamaran, dan identitas yang belum termuat tidak
  melihat sinopsis, pemeran, sampul, atau nama sumber lemah
  kecuali judul terbukti bukan dewasa oleh katalog yang
  benar-benar melaporkan tanda dewasanya; bukti dewasa dari
  sumber mana pun memveto dan tidak bisa dilonggarkan data
  susulan, dan asal/konflik metadata tidak pernah mengutip
  nilai yang ditutup gerbang.
- Baris rekomendasi "Karena Kamu" fail-closed: profil anak,
  mode penyamaran, dan identitas profil yang belum termuat
  tidak menerima rekomendasi dari riwayat profil lain, dan
  judul dewasa yang ditinggalkan tetap memveto salinan
  bersihnya saat konten dewasa mati.
- Panel admin fail-closed berlapis: MFA tingkat kedua wajib,
  allowlist pemilik dicek dengan sesi pengguna sendiri sebelum
  kunci server disentuh, kunci server hanya di Production
  (Preview mati), data termasking, dan setiap percobaan
  ditolak tercatat di audit log tanpa token, password, atau
  IP mentah.
- Pemasangan plugin bersifat fail-closed: gate berjalan sebelum
  artefak/entry diunduh, artefak dan entry diverifikasi/di-pin
  hash SHA-256 sebelum tercatat, sumber wajib HTTPS publik
  bukan blacklist, dan profil anak, mode penyamaran, identitas
  yang belum termuat, konten 18+ tanpa sakelar dewasa, atau
  kemampuan sensitif tanpa persetujuan eksplisit yang terikat
  manifest persis ditolak. Nama plugin 18+ tidak tampil di
  profil anak/penyamaran. Pembaruan plugin wajib persetujuan
  baru dan menonaktifkan plugin di semua profil; catatan
  pemasangan dan persetujuan tidak ikut cadangan dan tidak bisa
  dipulihkan ke perangkat lain. Dokumen pemasangan yang rusak
  tidak pernah ditimpa diam-diam: pasang/perbarui/aktifkan
  dijeda, sedangkan menonaktifkan dan menghapus plugin yang
  sah tetap bisa.
- Provenance plugin resmi tidak bisa diklaim pengguna: hanya
  URL indeks resmi bawaan aplikasi yang memberi label resmi,
  indeks dari pengguna selalu komunitas, dan catatan resmi
  dari indeks lain dibuang saat dimuat. Indeks resmi
  dihasilkan generator fail-closed dari registry repo (hash
  artefak dihitung dari byte persis, alamat dasar ter-pin,
  symlink dan traversal ditolak) dan diterbitkan ke penyimpanan
  aset publik; indeks yang basi lebih dari 30 hari ditolak
  aplikasi.
- Catatan, rating, dan tag pribadi bersifat fail-closed per
  akun dan profil: kunci penyimpanan diikat pemilik akun
  sehingga profil bawaan akun lain tidak pernah melihatnya,
  editor yang terbuka menarik drafnya bila profil atau akun
  berganti, tulisan yang gerbangnya menutup di tengah jalan
  digulung balik termasuk saat dua tulisan berjalan bersamaan,
  dan berkas catatannya dikecualikan dari backup sistem
  Android serta transfer perangkat.
- Statistik profil Anak bersifat fail-closed: hanya judul yang
  terbukti bukan dewasa yang dihitung, dan bukti dewasa dari
  baris, episode, tanggal, atau sumber mana pun memveto seluruh
  judul yang sama. Berbagi Wrapped mati di profil Anak dan mode
  penyamaran.
- Parser halaman ekstensi film/drakor dibatasi anggaran biaya
  dan kedalaman yang setia pada perilaku parser: halaman jahat
  bersarang dalam, berkomentar massal, atau memancing
  foster-parenting tabel ditolak sebelum parse mahal, tanpa
  menolak halaman sah berskala besar.
- Metadata pemeran, relasi, dan kredit judul dewasa bersifat
  fail-closed: saat gerbang konten dewasa tertutup, data itu
  tidak ditampilkan dan tidak diminta ke layanan metadata sama
  sekali, termasuk bila penanda dewasa hanya ada pada item yang
  membuka halaman.
- Pindah Perangkat memakai rahasia QR sekali pakai 256-bit,
  pertukaran kunci ECDH P-256, kode konfirmasi 6 digit di kedua
  perangkat, dan enkripsi AES-256-GCM anti-replay. Tidak ada
  kredensial, token, atau PIN yang ikut berpindah.
- Analitik, widget, Spotlight, dan tugas latar belakang bersifat
  fail-closed: profil anak, tamu, dan mode penyamaran selalu
  tertutup, dan mematikan sakelar membersihkan antrean lokal.
- Laporan kerusakan bersifat fail-closed: mati secara bawaan di
  semua platform dan hanya menyala untuk profil dewasa yang
  masuk dan tidak menolak; profil anak, tamu, mode penyamaran,
  dan opt-out tidak pernah melapor, mematikan sakelar menghapus
  laporan yang belum terkirim, dan hanya jenis error beserta
  jejak tumpukannya yang dikirim — tanpa pesan bebas.
- Notifikasi siaran bersifat fail-closed: mati secara bawaan di
  semua platform dan hanya berlangganan untuk profil dewasa yang
  masuk dan tidak menolak; profil anak, tamu, mode penyamaran,
  dan opt-out tidak pernah diminta izin, berlangganan lama
  dibersihkan, dan token perangkat dihapus saat gerbang tertutup.
  Isi siaran dibatasi daftar putih: teks dibersihkan dari karakter
  pengecoh arah, gambar hanya dari alamat HTTPS publik, dan
  tautan bebas dari payload tidak pernah disimpan atau dibuka.
- Konten dewasa tidak pernah masuk indeks Spotlight, widget,
  rekomendasi profil anak, atau transfer ke profil anak tanpa
  penanda aman yang eksplisit.
- Situs resmi memakai Content Security Policy ketat dan header
  keamanan lain yang terverifikasi aktif, tanpa JavaScript.
- Pemeriksaan berkala basis data memakai token rahasia yang hanya
  disimpan sebagai hash; tanpa token tidak ada yang bisa ditulis,
  dan penulisan dibatasi paling sering sekali per jam.
- Pemantauan keaslian aplikasi bersifat fail-closed untuk
  privasi: profil anak, tamu, dan mode penyamaran tidak pernah
  memulai attestation, dan tidak ada data profil, akun, judul,
  atau pencarian yang dikirim ke layanan attestation.
- Kunci sewa profil memakai token pagar yang selalu naik setiap
  pengambilalihan, sehingga perangkat lama yang terbangun
  terlambat ditolak server; tabel kuncinya tidak bisa dibaca
  atau ditulis langsung oleh aplikasi, hanya lewat fungsi
  server yang memeriksa identitas akun.
- Pemantauan performa bersifat fail-closed untuk privasi: profil
  anak, tamu, mode penyamaran, dan opt-out tidak pernah memulai
  pengumpulan; instrumentasi jaringan otomatis dimatikan sehingga
  tidak ada jejak URL, dan tidak ada judul, pencarian, atau ID
  akun/profil yang dikirim.
- Konfigurasi jarak jauh bersifat fail-closed untuk privasi:
  profil anak, tamu, mode penyamaran, dan opt-out tidak pernah
  mengunduh konfigurasi; hanya parameter non-personal dari
  daftar tetap yang bisa dibaca aplikasi, tanpa data akun,
  profil, judul, atau pencarian yang dikirim dan tanpa
  penargetan personal.
- Indeks ekstensi resmi bersifat fail-closed: field tak dikenal,
  URL non-https, hash rusak, dan domain blacklist ditolak seluruh
  indeksnya, dan pemasangan ekstensi ditolak untuk profil anak,
  mode penyamaran, identitas yang belum termuat, konten 18+ tanpa
  toggle eksplisit, atau hash artefak yang belum cocok.
- Fondasi plugin bersifat fail-closed dan tanpa kredensial:
  plugin tidak pernah menerima kata sandi, token, atau data
  profil mentah; manifest yang membawa kredensial (termasuk
  tersembunyi di alamat unduhan), field tak dikenal, hash yang
  tidak cocok, atau domain blacklist ditolak. Pemasangan
  ditolak untuk profil anak, mode penyamaran, dan identitas
  yang belum termuat; kemampuan sensitif dan pemasangan manual
  wajib persetujuan eksplisit yang terikat pada manifest persis
  yang ditampilkan.
- Plugin pembaca bersifat fail-closed: profil anak, mode
  penyamaran, dan identitas yang belum termuat tidak pernah
  memanggil plugin; alamat audio/sumber dari plugin hanya
  boleh menuju host yang sama persis dengan manifest yang
  disetujui dan hanya bila izin akses jaringan disetujui
  eksplisit, sehingga teks yang disetujui tidak bisa
  diselundupkan keluar lewat alamat unduhan. Teks hasil
  plugin ditolak bila membawa karakter penyembunyi/bidi.
- Plugin pemutar bersifat fail-closed: hanya plugin pemutar
  yang lolos gerbang fondasi yang bisa terdaftar, hook tanpa
  izin kemampuan di manifest ditolak, dan profil anak, mode
  penyamaran, identitas yang belum termuat, konten 18+ tanpa
  toggle, atau persetujuan yang dicabut langsung mematikan
  hook. Hook hanya menerima waktu, bahasa subtitle, dan
  parameter equalizer — tidak pernah judul, alamat media,
  kredensial, token, atau data profil mentah; hasil hook yang
  rusak dibuang tanpa menjatuhkan pemutar.
- Plugin metadata bersifat fail-closed: hanya plugin metadata
  yang lolos gerbang fondasi yang bisa terdaftar, hook tanpa
  izin kemampuan di manifest ditolak, dan profil anak, mode
  penyamaran, identitas yang belum termuat, konten 18+ tanpa
  toggle, atau persetujuan yang dicabut langsung mematikan
  hook. Hook hanya menerima jenis media, judul, tahun, artis,
  bahasa, dan genre benih — tidak pernah kredensial, token,
  atau data profil mentah; alamat poster wajib HTTPS bersih
  tanpa kredensial tersembunyi, dan hasil yang rusak dibuang
  tanpa menjatuhkan permukaan metadata.
- Plugin sinkron bersifat fail-closed: profil anak, mode
  penyamaran, dan identitas yang belum termuat tidak pernah
  memanggil plugin; plugin tidak pernah menerima kredensial,
  token, kata sandi, judul bebas, riwayat, atau profil
  mentah, dan data yang tidak diminta dalam respons ditolak.
  Cadangan hanya boleh berupa blob terenkripsi dengan hash
  SHA-256 yang cocok persis, dan alamat jarak jauh dari
  plugin hanya boleh menuju host yang sama persis dengan
  manifest yang disetujui bila izin akses jaringan disetujui
  eksplisit.
- Plugin ekstensi bersifat fail-closed: profil anak, mode
  penyamaran, dan identitas yang belum termuat tidak pernah
  memanggil plugin; persetujuan izin terikat manifest persis
  termasuk daftar situsnya, pemasangan manual wajib peringatan
  dan hash artefak yang diverifikasi dari byte aslinya, dan
  hasil plugin hanya boleh menuju host situs yang dideklarasikan
  atau host sematan yang disetujui. Manifest atau hasil yang
  membawa kredensial tersembunyi, domain blacklist, atau
  karakter penyembunyi ditolak.
- Pintu sinkronisasi bersifat fail-closed: hanya token bertanda
  tangan asimetris (ES256/RS256) dari proyek akun resmi yang
  diterima — token HS256 lama dan token tanpa tanda tangan
  ditolak — dengan pemeriksaan penerbit, audiens, peran, masa
  berlaku, dan identitas pengguna; identitas di isi kiriman yang
  berbeda dari token ditolak. Layanan ini tidak memegang kunci
  rahasia/service-role apa pun (konfigurasi berkunci rahasia
  ditolak), token pengguna tidak pernah dicatat, dan keputusan
  akses data tetap di aturan basis data atas nama pengguna itu
  sendiri.
- Penjaga analitik web bersifat fail-closed: halaman masuk
  akun, reset kata sandi, konfirmasi email, pairing, admin,
  API, pratinjau, localhost/jaringan lokal, sinyal Do Not
  Track/Global Privacy Control, dan halaman noindex tidak
  pernah memuat analitik, termasuk lewat alamat yang
  disandikan berlapis atau disamarkan huruf mirip. Penjaga
  tidak menulis cookie/penyimpanan, dan pemeriksa paketnya
  menolak mutasi penjaga, pola rahasia, serta alias
  cookie/penyimpanan yang disandikan.
- Pairing TV web bersifat fail-closed: persetujuan hanya dari
  klik eksplisit sesudah nama perangkat tampil, rahasia TV
  tidak pernah sampai ke browser, token masuk hanya di cookie
  httpOnly server, tebakan kode dibatasi per pengguna dan
  alamat, kode salah/kedaluwarsa/sudah dipakai menjawab
  generik yang sama, dan keluar dari sesi web tidak mencabut
  sesi ponsel/TV lain. Halaman pairing tanpa pelacak dan
  tanpa skrip pihak ketiga.
- Reset kata sandi dan konfirmasi email web bersifat
  fail-closed: tautan sekali-pakai hanya diverifikasi di
  server sesudah klik eksplisit, tujuan sesudah verifikasi
  tetap dan tidak bisa diarahkan ke situs lain, permintaan
  tautan menjawab generik yang sama ada/tidak ada akun
  (termasuk waktu jawabnya), tebakan dibatasi per alamat
  dan email, sesi pemulihan hanya cookie httpOnly berumur
  pendek, sesi perangkat lain dicabut sesudah kata sandi
  berubah — dan bila pencabutan itu gagal, pengguna diberi
  tahu jujur, bukan diklaim berhasil. Halaman tanpa
  pelacak dan tanpa skrip pihak ketiga.
- Layanan aset publik bersifat fail-closed: hanya berkas milik
  Hutatsu di folder yang diizinkan yang bisa diambil, avatar
  dan data pengguna tidak pernah bisa lewat sana, alamat
  menyimpang/traversal ditolak, isi berkas yang tidak cocok
  dengan jenisnya ditolak, dan layanan menjawab belum
  terkonfigurasi bila peringatan tagihan belum terkonfirmasi.

## [2.3.7] - 2026-12

Versi berjalan saat ini (build internal 2.3.7). Rincian
perubahan versi ini akan dilengkapi dari catatan rilis resmi saat
2.4.0 diterbitkan; perubahan yang belum dirilis tercatat di
bagian Unreleased di atas.

Tautan perbandingan/tag versi ditambahkan saat tag rilis
pertama benar-benar dibuat; sampai itu ada, tidak ada tautan
rilis yang diklaim di sini.
All notable changes to Hutatsu are documented here, following
Keep a Changelog and Semantic Versioning. The newest entries
are on top; history is kept.
- Watch-party realtime broadcast privacy: the room channel is
  private (host and joined members only), broadcast payloads
  follow an allowlist with size caps and forbidden credential
  keys, chat is strictly validated, sender-stamped, rate-limited
  and deduplicated, and Kids profiles, incognito, guests and
  unloaded identities can neither send nor receive room
  broadcast. The realtime authorization migration delta still
  needs the safe production apply path.
