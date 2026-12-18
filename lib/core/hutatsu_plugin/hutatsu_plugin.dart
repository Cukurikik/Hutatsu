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
export 'cast/hutatsu_plugin_cast_session.dart';
export 'hutatsu_plugin_artifact.dart';
export 'install/hutatsu_plugin_install.dart';
export 'hutatsu_plugin_entry.dart';
export 'hutatsu_plugin_execution.dart';
export 'hutatsu_plugin_executor.dart';
export 'hutatsu_plugin_operations.dart';
export 'hutatsu_plugin_gate.dart';
export 'hutatsu_plugin_index.dart';
export 'hutatsu_plugin_manifest.dart';
export 'hutatsu_plugin_reader.dart';
export 'hutatsu_plugin_sync.dart';
export 'metadata/hutatsu_plugin_metadata.dart';
export 'metadata/hutatsu_plugin_recommendation.dart';
export 'player/hutatsu_plugin_player.dart';
export 'sideload/hutatsu_plugin_sideload.dart';
export 'download/hutatsu_plugin_download.dart';
export 'update/hutatsu_plugin_update.dart';
export 'search/hutatsu_plugin_search.dart';
export 'tracker/hutatsu_plugin_tracker.dart';
export 'hutatsu_plugin_strict_json.dart';
export 'hutatsu_plugin_url.dart';
