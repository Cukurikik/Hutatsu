/// Fondasi sistem plugin Hutatsu (disetujui owner
/// 18 Des 2026). Dart murni: manifest ketat, index
/// fail-closed, verifikasi hash SHA-256 artefak, dan gate
/// pasang/aktifkan/sideload. Plugin tanpa kredensial,
/// izin per kemampuan enum tertutup, Kids/incognito
/// fail-closed. Belum ada seam UI/pemasangan nyata,
/// nol network/konten nyata.
library;

export 'hutatsu_plugin_artifact.dart';
export 'hutatsu_plugin_gate.dart';
export 'hutatsu_plugin_index.dart';
export 'hutatsu_plugin_manifest.dart';
export 'metadata/hutatsu_plugin_metadata.dart';
export 'player/hutatsu_plugin_player.dart';
export 'hutatsu_plugin_strict_json.dart';
export 'hutatsu_plugin_url.dart';
