/// Fondasi sistem plugin Hutatsu (disetujui owner
/// 18 Des 2026). Dart murni: manifest ketat, index
/// fail-closed, verifikasi hash SHA-256 artefak, dan gate
/// pasang/aktifkan/sideload. Plugin tanpa kredensial,
/// izin per kemampuan enum tertutup, Kids/incognito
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
/// fail-closed pola yang sama.
library;

export 'cast/hutatsu_plugin_cast.dart';
export 'extension/hutatsu_plugin_extension_catalog.dart';
export 'extension/hutatsu_plugin_extension_catalog_plan.dart';
export 'cast/hutatsu_plugin_cast_session.dart';
export 'hutatsu_plugin_artifact.dart';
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
export 'metadata/hutatsu_plugin_poster.dart';
export 'metadata/hutatsu_plugin_poster_plan.dart';
export 'metadata/hutatsu_plugin_rating.dart';
export 'metadata/hutatsu_plugin_rating_plan.dart';
export 'profile_security/hutatsu_plugin_profile_security.dart';
export 'profile_security/hutatsu_plugin_profile_security_plan.dart';
export 'player/hutatsu_plugin_player.dart';
export 'hutatsu_plugin_strict_json.dart';
export 'hutatsu_plugin_url.dart';
