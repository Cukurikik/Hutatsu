/// Fondasi sistem plugin Hutatsu (disetujui owner
/// 18 Des 2026). Dart murni: manifest ketat, index
/// fail-closed, verifikasi hash SHA-256 artefak, dan gate
/// pasang/aktifkan/sideload. Plugin tanpa kredensial,
/// izin per kemampuan enum tertutup, Kids/incognito
/// fail-closed. Seam pemasangan (install manager generik
/// atas kind, provenance, pin hash, aktivasi per profil)
/// ada di install/; eksekusi kode plugin belum ada,
/// nol network/konten nyata.
/// fail-closed. Seam eksekusi deklaratif: entry terikat
/// entrySha256 di manifest, hash artefak+entry diverifikasi
/// saat install DAN load, runtime non-deklaratif ditolak —
/// kode pihak ketiga arbitrer tidak dijalankan.
/// Executor deklaratif (Tahap 3.1) menjalankan rencana
/// terverifikasi menjadi search/detail/episodes nyata
/// lewat fetch host ter-injeksi, dengan gate profil/
/// capability/NSFW dan cap timeout/respons/item.
///
/// Di atas fondasi: plugin reader (TTS, kamus, mode
/// baca) dengan kontrak data minimal — hanya teks
/// chapter/halaman yang disetujui eksplisit, tanpa
/// riwayat/profil — dan gate pemanggilan fail-closed.
/// Plugin sync (tracker/backup) dengan kontrak data
/// minimal per item yang disetujui + blob backup
/// terenkripsi saja, tanpa kredensial apa pun, dan
/// gate pemanggilan fail-closed pola yang sama.
/// Plugin player dan metadata (poster, rating, lirik,
/// rekomendasi) dengan registry + gate runtime
/// fail-closed pola yang sama. Update terkelola:
/// cek versi, pin hash entry, rollback satu versi,
/// changelog ekstensi, apply atomik fail-closed.
/// Plugin unduhan: kebijakan antrean/budget/konkurensi
/// deklaratif terikat pin hash entry; plugin hanya
/// bisa memperketat batas pengguna, host yang
/// menjalankan unduhan.
/// fail-closed pola yang sama. Profil rekomendasi
/// deklaratif (P10): plugin menyerahkan bobot/aturan
/// genre saja, host memeringkat kandidat lokalnya;
/// tidak ada data pengguna yang menyeberang ke plugin.

library;

export 'cast/hutatsu_plugin_cast.dart';
export 'extension/hutatsu_plugin_extension_catalog.dart';
export 'extension/hutatsu_plugin_extension_catalog_plan.dart';
export 'cast/hutatsu_plugin_cast_session.dart';
/// menjalankan unduhan. Plugin notifikasi: rencana
/// deklaratif pemicu rilis episode/bab, jam tenang,
/// dan cap frekuensi terikat pin hash entry, tanpa
/// network; judul dewasa tidak pernah masuk kontrak
/// dan selalu generik, opt-in per profil. Plugin
/// reader TTS deklaratif: profil suara (locale,
/// gender, laju, nada, cap ujaran) terikat pin hash
/// entry tanpa network; host memisah teks yang
/// disetujui menjadi ujaran dan mensintesis lokal,
/// profil hanya memperketat batas pengguna. Plugin
/// kamus reader deklaratif: leksikon offline terikat
/// pin hash entry, host melookup kata/frasa pilihan
/// secara lokal; mode online/offlineFirst hanya
/// menghasilkan rencana fetch atas izin eksplisit
/// per lookup + persetujuan networkFetch, tidak
/// pernah network diam-diam. Plugin mode baca
/// reader deklaratif: preset tema/tipografi terikat
/// pin hash entry dengan kontras WCAG AA wajib,
/// tanpa network dan tanpa teks bacaan menyeberang
/// ke plugin; batas pengguna menang atas preset dan
/// penyesuaiannya dilaporkan jujur. Capability gate
/// per hook (Ekstensi Terkelola 3.2): satu pintu
/// keputusan fail-closed sebelum host menafsirkan
/// hook deklaratif player/reader/metadata/sync/
/// extension, dengan pin entrySha256, opt-in per
/// profil, konten dewasa per panggilan, dan
/// Kids/incognito/identitas diperiksa paling dulu;
/// dispatch callback player/metadata memakai gate
/// yang sama cakupan wholeManifest. Kuota runtime
/// (Ekstensi Terkelola 3.3): timeout, cap respons
/// streaming, rate-limit per ekstensi, konkurensi,
/// circuit breaker half-open; komunitas belum
/// terverifikasi lebih ketat, ekstensi hanya bisa
/// memperketat plafon host.
/// memperketat plafon host. Registry interpreter:
/// penafsir hook deklaratif hanya fungsi host
/// terdaftar per hook enum tertutup, anti-overwrite,
/// dibekukan executor host, deskriptornya hanya
/// memperketat rencana (mode fetch/pendamping wajib/
/// cap parameter/opt-in dewasa); kode pihak ketiga
/// arbitrer tidak pernah didaftarkan/dijalankan.
/// Interpreter produksi: penafsir host nyata per hook
/// katalog deklaratif (catalog/search/metadata/
/// chapter/page/subtitle) atas respons JSON ketat
/// fetch ter-proxy, terdaftar di registry dengan
/// deskriptor memperketat, plus factory host produksi
/// (registry + transport Dio terisolasi); hook lain
/// jujur unsupported, kode arbitrer tetap tidak jalan.
/// Pemanggil UI deklaratif: layar menyerahkan record
/// install terverifikasi + maksud katalog/pencarian,
/// pemanggil membangun rencana immutable dari template
/// endpoint entry terverifikasi ke host produksi dan
/// mengekspos keadaan jujur tanpa query/URL; hasil
/// basi tidak menimpa layar, label komunitas wajib.
/// Rute hub interpreter: hub sumber menampilkan
/// record terverifikasi (resmi berlabel dikelola
/// otomatis, komunitas eksplisit berlabel belum
/// terverifikasi) dan ketukan entri membuka
/// katalog lewat factory host produksi; gate
/// diperiksa sebelum loader dan saat caller
/// dibuat, komunitas tidak dipasang otomatis.
/// Penyedia record terpasang: store device-local
/// (di luar backup/sync) yang diisi install
/// manager/index dan didaftarkan di DI sebagai
/// sumber loader record produksi; opt-in,
/// pilihan eksplisit komunitas, dan consent
/// per kunci profil, entri rusak dilewati
/// fail-closed, byte tidak ditafsirkan store.
/// Consent UI sensitif: izin sensitif manifest
/// ditampilkan jujur/spesifik dan disetujui
/// eksplisit per izin (nol terima-semua, nol
/// tercentang bawaan), terikat scope akun+profil
/// aktif dan manifest persis; Kids/identitas
/// belum termuat/NSFW tanpa toggle 18+ tidak
/// melihat nama/izin, incognito sesi-saja tidak
/// persist, komunitas berlabel belum
/// terverifikasi + karantina, cabut consent
/// langsung menonaktifkan profil aktif.
/// Penulis store install produksi: satu-satunya
/// jalan record masuk store sesudah pin sebelum
/// parse, loader deklaratif tertutup, gate
/// Kids/incognito/identitas/NSFW fail-closed,
/// scope profil aktif, komunitas eksplisit +
/// karantina, commit atomik staging dengan
/// rollback record lama, dan purge persetujuan
/// ganti profil/logout/flip gate.
/// Install manager: jalur pasang/aktifkan kandidat
/// ke penulis store dengan consent sensitif segar
/// di depan (tolak/batal/flip = nol pasang/aktif/
/// grant, grant sesi incognito tidak persist,
/// tanpa sensitif tidak dipaksa consent, komunitas
/// eksplisit+karantina berlabel belum terverifikasi,
/// resmi tidak melewati consent sensitif).

export 'capability/hutatsu_plugin_capability_gate.dart';
export 'runtime_quota/hutatsu_plugin_runtime_quota.dart';
export 'executor_host/hutatsu_plugin_executor_host.dart';
export 'executor_host/hutatsu_plugin_interpreter_registry.dart';
export 'executor_host/hutatsu_plugin_production_interpreters.dart';
export 'executor_host/hutatsu_plugin_declarative_ui_caller.dart';
export 'executor_host/hutatsu_plugin_declarative_hub_route.dart';
export 'executor_host/hutatsu_plugin_declarative_record_loader.dart';
export 'install/hutatsu_plugin_installed_record_store.dart';
export 'install/hutatsu_plugin_install_writer.dart';
export 'install/hutatsu_plugin_install_manager.dart';
export 'consent/hutatsu_plugin_sensitive_consent.dart';
export 'hutatsu_plugin_artifact.dart';
export 'install/hutatsu_plugin_install.dart';
export 'hutatsu_plugin_entry.dart';
export 'hutatsu_plugin_execution.dart';
export 'hutatsu_plugin_executor.dart';
export 'hutatsu_plugin_operations.dart';
export 'community/hutatsu_plugin_community_bytes_fetcher.dart';
export 'community/hutatsu_plugin_community_catalog_source.dart';
export 'community/hutatsu_plugin_community_hub_seam.dart';
export 'community/hutatsu_plugin_community_wiring.dart';
export 'hutatsu_plugin_gate.dart';
export 'install/hutatsu_plugin_install_wiring.dart';
export 'install/hutatsu_plugin_lifecycle.dart';
export 'hutatsu_plugin_index.dart';
export 'hutatsu_plugin_index_bundled.dart';
export 'hutatsu_plugin_index_cache.dart';
export 'hutatsu_plugin_index_fetch.dart';
export 'hutatsu_plugin_index_http_transport.dart';
export 'hutatsu_plugin_index_retry.dart';
export 'hutatsu_plugin_manifest.dart';
export 'hutatsu_plugin_reader.dart';
export 'hutatsu_plugin_sync.dart';
export 'metadata/hutatsu_plugin_metadata.dart';
export 'metadata/hutatsu_plugin_recommendation.dart';
export 'metadata/hutatsu_plugin_poster.dart';
export 'metadata/hutatsu_plugin_poster_plan.dart';
export 'metadata/hutatsu_plugin_rating.dart';
export 'metadata/hutatsu_plugin_rating_plan.dart';
export 'profile_security/hutatsu_plugin_profile_security.dart';
export 'profile_security/hutatsu_plugin_profile_security_plan.dart';
export 'player/hutatsu_plugin_player.dart';
export 'sideload/hutatsu_plugin_sideload.dart';
export 'download/hutatsu_plugin_download.dart';
export 'notification/hutatsu_plugin_notification.dart';
export 'reader/hutatsu_plugin_reader_tts.dart';
export 'reader/hutatsu_plugin_reader_dictionary.dart';
export 'reader/hutatsu_plugin_reader_mode.dart';
export 'update/hutatsu_plugin_update.dart';
export 'player/hutatsu_plugin_eq.dart';
export 'player/hutatsu_plugin_skip.dart';
export 'player/hutatsu_plugin_subtitle.dart';
export 'sandbox/hutatsu_plugin_sandbox.dart';
export 'search/hutatsu_plugin_search.dart';
export 'tracker/hutatsu_plugin_tracker.dart';
export 'hutatsu_plugin_strict_json.dart';
export 'hutatsu_plugin_url.dart';
