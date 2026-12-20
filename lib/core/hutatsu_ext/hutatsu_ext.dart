/// Fondasi repo ekstensi resmi Hutatsu (klaster C: film + drakor).
///
/// Dart murni, tanpa UI dan tanpa network: katalog, parser/validator
/// index fail-closed, verifikasi hash artefak, gate pasang/aktifkan,
/// dan parser HTML generik rantai GET. Ekstensi per-situs yang hidup
/// belum ada — modul ini fondasinya, bukan klaim sebaliknya.
library;

export 'hutatsu_ext_artifact.dart';
export 'hutatsu_ext_catalog.dart';
export 'hutatsu_ext_client.dart';
export 'hutatsu_ext_gate.dart';
export 'hutatsu_ext_html.dart';
export 'hutatsu_ext_index.dart';
export 'hutatsu_ext_novel.dart';
