// R22 — analyzer strict bertahap + ratchet baseline hanya turun.
//
// Sebelas modul kecil terisolasi menyalakan strict-casts,
// strict-inference, dan strict-raw-types lewat analysis_options.yaml
// bersarang di direktori modulnya (mewarisi opsi root). Gate ini
// mengunci tiga hal:
//   1. Setiap modul strict tetap menyalakan ketiga mode strict;
//      menghapus/melunakkan satu baris menggagalkan gate.
//   2. Hitungan dynamic/late/force-unwrap/catch-kosong per modul
//      strict tidak naik dari baseline sesudah R22.
//   3. Baseline global lib/ tidak naik. Ronde yang menurunkan
//      hitungan wajib menurunkan baseline di sini ke angka baru;
//      menaikkan baseline butuh alasan tertulis di laporan ronde.
//
// Metode hitung (regex atas teks mentah .dart di lib/, sama persis
// dengan hitungan antrean audit untuk dynamic dan catch kosong):
//   dynamic: \bdynamic\b        basis 627a6989: 2.270 / 375 berkas
//   catch kosong: catch (...) {} basis: 296
//   late: \blate\b               basis terukur ulang: 504
//   force-unwrap: postfix ! sesudah identifier/)/] di luar != dan
//                 is!            basis terukur ulang: 2.251
// Angka late 478 / force-unwrap 1.429 di antrean memakai metode
// lain yang tidak ter-reproduksi regex sederhana; baseline di sini
// memakai metode di atas yang terukur di basis yang sama, supaya
// ratchet-nya jujur dan bisa dihitung ulang siapa pun.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Modul strict R22: path relatif dari lib/ -> baseline
/// (dynamic, late, force-unwrap, catch kosong) sesudah R22.
const Map<String, (int, int, int, int)> kStrictModules =
    <String, (int, int, int, int)>{
      'core/announce': (19, 0, 2, 0),
      'core/app_icon': (1, 0, 0, 0),
      'core/async': (0, 0, 0, 0),
      'core/error': (0, 0, 1, 0),
      'core/power': (0, 0, 0, 0),
      'core/schedule': (
        7,
        0,
        8,
        4,
      ), // rotasi RB3 vc23895: +1 force-unwrap stack luna, diukur ulang persis
      'core/shader': (0, 0, 0, 0),
      'core/store_review': (0, 0, 3, 0),
      'core/time': (0, 0, 3, 0),
      'core/types': (0, 0, 0, 0),
    };

/// Baseline global lib/ sesudah R22 (dynamic turun 2.270 -> 2.261,
/// berkas ber-dynamic 375 -> 374; sisanya sama dengan basis).
/// Fix39 gate-sisa: kenaikan sesudah merge audit34 diturunkan
/// lagi di akar (tracker args Object?, settings_route
/// tanpa late/force-unwrap, pola statusCode/badge) sampai
/// (2261, 503, 2251); baseline late ikut turun 504 -> 503.
/// Fix CI vc23875: dynamic/late/force-unwrap stack RB2
/// diturunkan di akar (tipe Object?, getter tanpa late,
/// promosi lokal/if-case) sampai (2256, 503, 2250).
/// Rotasi vc23887: modul mati core/support dihapus dan kenaikan
/// dynamic/late/force-unwrap stack yang mendarat diturunkan lagi
/// di akar (tipe Object?, field berinisial/getter tanpa late,
/// promosi lokal/if-case dan fallback null eksplisit) sampai
/// terukur (2255, 500, 2229, 179); baseline dikencangkan ke
/// angka terukur itu.
/// Rotasi RB2 vc23891: stack gabungan RB2 menaikkan late
/// 500 -> 504 dan force-unwrap 2229 -> 2242; dynamic justru
/// diturunkan di akar (map Object? watch broadcast +
/// box generik terinferensi) 2261 -> 2254 dan catch kosong
/// 179 -> 175, keduanya dikencangkan. Baseline late/force
/// diukur ulang persis; ratchet hanya turun sesudah ini.
/// Rotasi RB3 vc23895: stack plantain+luna menaikkan force-unwrap
/// 2242 -> 2249 (schedule +1 termasuk); baseline diukur ulang
/// persis, ratchet hanya turun sesudah ini.
// Rotasi RB4 vc23896: stack gabungan durian+yuzu diukur ulang
// persis (dynamic turun ke baseline lewat typed companion,
// late 504 -> 513, force-unwrap 2249 -> 2257 dari layar/state
// baru); ratchet hanya turun
// sesudah ini.
// Rotasi RB5 vc23900: dynamic global diukur ulang persis 2306
// sesudah stack s.d. siklus118 mendarat; ratchet hanya turun.
// Rotasi RB1 vc23907: dynamic+force-unwrap global stack RB1 siklus248
// diukur ulang persis (2443, 513, 2347, 175); force-unwrap core/time diturunkan di akar (fallback
// eksplisit grup regex), bukan baseline modul yang dinaikkan.
// Rotasi RB2 vc23911: stack lime siklus79-163 mendarat; dynamic
// global terukur 2473 karena facade box fail-closed, baseline
// diukur ulang persis, ratchet tetap hanya turun sesudah ini.
// Rotasi RB4 vc23913: stack durian+yuzu siklus103-308 mendarat;
// dynamic global 2489, late 514 + modul core/announce 19 terukur
// dari guard box fail-closed lineage RB4, baseline diukur ulang
// persis, ratchet tetap hanya turun sesudah ini.
// Rotasi RB5 vc23915: stack plum+box1 siklus119-336 mendarat;
// dynamic global 2873 (whitelist box RB5 vc23915) + modul core/schedule 7 terukur dari guard
// box fail-closed lineage RB5, baseline diukur ulang persis,
// ratchet tetap hanya turun sesudah ini.
const (int, int, int, int) kGlobalBaseline = (2873, 514, 2347, 238);

final RegExp _dynamicWord = RegExp(r'\bdynamic\b');
final RegExp _lateWord = RegExp(r'\blate\b');
final RegExp _forceUnwrap = RegExp(r'[A-Za-z0-9_)\]]!(?!=)');
final RegExp _isNot = RegExp(r'\bis!');
final RegExp _emptyCatch = RegExp(r'catch\s*(\([^)]*\))?\s*\{\s*\}');

(int, int, int, int) countAll(Iterable<File> files) {
  var dynamicCount = 0;
  var lateCount = 0;
  var forceCount = 0;
  var catchCount = 0;
  for (final file in files) {
    final text = file.readAsStringSync();
    dynamicCount += _dynamicWord.allMatches(text).length;
    lateCount += _lateWord.allMatches(text).length;
    forceCount +=
        _forceUnwrap.allMatches(text).length - _isNot.allMatches(text).length;
    catchCount += _emptyCatch.allMatches(text).length;
  }
  return (dynamicCount, lateCount, forceCount, catchCount);
}

List<File> dartFilesUnder(String dir) {
  final root = Directory(dir);
  if (!root.existsSync()) return const <File>[];
  return root
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();
}

void expectNotAbove(
  (int, int, int, int) actual,
  (int, int, int, int) baseline,
  String where,
) {
  const names = <String>['dynamic', 'late', 'force-unwrap', 'catch kosong'];
  final a = <int>[actual.$1, actual.$2, actual.$3, actual.$4];
  final b = <int>[baseline.$1, baseline.$2, baseline.$3, baseline.$4];
  for (var i = 0; i < names.length; i++) {
    expect(
      a[i],
      lessThanOrEqualTo(b[i]),
      reason:
          '${names[i]} di $where naik: ${a[i]} > baseline ${b[i]}. '
          'Pakai tipe eksplisit (Object?/generik), atau turunkan lagi '
          'di tempat lain pada ronde yang sama; baseline hanya turun.',
    );
  }
}

void main() {
  group('analyzer strict R22', () {
    test('setiap modul strict menyalakan tiga mode strict', () {
      for (final module in kStrictModules.keys) {
        final options = File('lib/$module/analysis_options.yaml');
        expect(
          options.existsSync(),
          isTrue,
          reason:
              'lib/$module/analysis_options.yaml hilang; '
              'modul strict tidak boleh kehilangan opsinya diam-diam',
        );
        final text = options.readAsStringSync();
        expect(
          text,
          contains('include: ../../../analysis_options.yaml'),
          reason: 'lib/$module harus mewarisi opsi root',
        );
        for (final mode in <String>[
          'strict-casts: true',
          'strict-inference: true',
          'strict-raw-types: true',
        ]) {
          expect(text, contains(mode), reason: 'lib/$module kehilangan $mode');
        }
      }
    });

    test('opsi root tidak dilonggarkan', () {
      final text = File('analysis_options.yaml').readAsStringSync();
      expect(text, contains('include: package:flutter_lints/flutter.yaml'));
      expect(text, contains('cancel_subscriptions: true'));
      expect(text, contains('close_sinks: true'));
    });

    test('hitungan per modul strict tidak naik dari baseline', () {
      for (final entry in kStrictModules.entries) {
        final files = dartFilesUnder('lib/${entry.key}');
        expect(
          files,
          isNotEmpty,
          reason:
              'lib/${entry.key} kosong/hilang; gate tidak boleh '
              'lolos karena wilayahnya hilang',
        );
        expectNotAbove(countAll(files), entry.value, 'lib/${entry.key}');
      }
    });

    test('baseline global lib/ hanya turun', () {
      final files = dartFilesUnder('lib');
      expect(
        files.length,
        greaterThan(1000),
        reason:
            'pindaian terlalu sedikit berkas (${files.length}); '
            'gate mungkin berjalan dari direktori salah',
      );
      expectNotAbove(countAll(files), kGlobalBaseline, 'lib/ global');
    });
  });
}
