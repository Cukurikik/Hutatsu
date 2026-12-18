/// Fondasi sistem plugin Hutatsu (disetujui owner
/// 18 Des 2026). Dart murni: manifest ketat, index
/// fail-closed, verifikasi hash SHA-256 artefak, dan gate
/// pasang/aktifkan/sideload. Plugin tanpa kredensial,
/// izin per kemampuan enum tertutup, Kids/incognito
/// fail-closed. Seam pemasangan (install manager generik
/// atas kind, provenance, pin hash, aktivasi per profil)
/// ada di install/; eksekusi kode plugin belum ada.
library;

export 'hutatsu_plugin_artifact.dart';
export 'install/hutatsu_plugin_install.dart';
export 'hutatsu_plugin_gate.dart';
export 'hutatsu_plugin_index.dart';
export 'hutatsu_plugin_manifest.dart';
export 'metadata/hutatsu_plugin_metadata.dart';
export 'player/hutatsu_plugin_player.dart';
export 'hutatsu_plugin_strict_json.dart';
export 'hutatsu_plugin_url.dart';
