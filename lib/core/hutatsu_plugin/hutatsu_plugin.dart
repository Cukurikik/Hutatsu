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
/// fail-closed pola yang sama.
library;

export 'hutatsu_plugin_artifact.dart';
export 'community/hutatsu_plugin_community_bytes_fetcher.dart';
export 'community/hutatsu_plugin_community_catalog_source.dart';
export 'community/hutatsu_plugin_community_hub_seam.dart';
export 'community/hutatsu_plugin_community_wiring.dart';
export 'hutatsu_plugin_gate.dart';
export 'install/hutatsu_plugin_install_manager.dart';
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
export 'player/hutatsu_plugin_eq.dart';
export 'player/hutatsu_plugin_player.dart';
export 'player/hutatsu_plugin_skip.dart';
export 'player/hutatsu_plugin_subtitle.dart';
export 'sandbox/hutatsu_plugin_sandbox.dart';
export 'search/hutatsu_plugin_search.dart';
export 'tracker/hutatsu_plugin_tracker.dart';
export 'hutatsu_plugin_strict_json.dart';
export 'hutatsu_plugin_url.dart';
