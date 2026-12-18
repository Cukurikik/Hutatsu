/// Fondasi sistem plugin Hutatsu (disetujui owner
/// 18 Des 2026). Dart murni: manifest ketat, index
/// fail-closed, verifikasi hash SHA-256 artefak, dan gate
/// pasang/aktifkan/sideload. Plugin tanpa kredensial,
/// izin per kemampuan enum tertutup, Kids/incognito
/// fail-closed. Belum ada seam UI/pemasangan nyata,
/// nol network/konten nyata.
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
/// fail-closed pola yang sama. Profil rekomendasi
/// deklaratif (P10): plugin menyerahkan bobot/aturan
/// genre saja, host memeringkat kandidat lokalnya;
/// tidak ada data pengguna yang menyeberang ke plugin.
library;

export 'hutatsu_plugin_artifact.dart';
export 'hutatsu_plugin_gate.dart';
export 'hutatsu_plugin_index.dart';
export 'hutatsu_plugin_manifest.dart';
export 'hutatsu_plugin_reader.dart';
export 'hutatsu_plugin_sync.dart';
export 'metadata/hutatsu_plugin_metadata.dart';
export 'metadata/hutatsu_plugin_recommendation.dart';
export 'player/hutatsu_plugin_player.dart';
export 'hutatsu_plugin_strict_json.dart';
export 'hutatsu_plugin_url.dart';
