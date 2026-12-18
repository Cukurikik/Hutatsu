/// Plugin ekstensi situs Hutatsu: manifest ketat, index fail-closed,
/// verifikasi hash artefak, gate pasang/aktifkan/sideload/runtime,
/// dan registry hook katalog/cari/detail/episode/sumber/subtitle.
///
/// Dart murni, tanpa UI, tanpa network, tanpa eksekusi kode pihak
/// ketiga: hook adalah callback dalam proses dari pemanggil
/// tepercaya dan outputnya divalidasi ketat sebelum dipercaya.
/// Modul mandiri di namespace sendiri — fondasi plugin umum belum
/// merge ke branch ini, jadi adapter ke fondasi itu menyusul saat
/// merge, bukan dikarang ada di sini.
library;

export 'extension_artifact.dart';
export 'extension_gate.dart';
export 'extension_index.dart';
export 'extension_manifest.dart';
export 'extension_registry.dart';
export 'extension_validation.dart';
export 'extension_catalog.dart';
export 'extension_observability.dart';
export 'extension_package_resolver.dart';
export 'extension_signed_index.dart';
export 'extension_dex_loader.dart';
export 'extension_offline.dart';
export 'extension_migration.dart';
