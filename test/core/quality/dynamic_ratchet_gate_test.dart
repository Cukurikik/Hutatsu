// Q10 — inventaris + ratchet `dynamic` wilayah features/data.
//
// Gate statis saja (nol refactor besar): hitungan `dynamic` per
// direktori tingkat-atas di lib/features (dan lib/data bila ada)
// tidak boleh naik dari baseline terukur di bawah. Ronde yang
// menurunkan hitungan wajib menurunkan baseline ke angka baru;
// direktori baru tanpa baseline dianggap baseline 0, jadi
// `dynamic` pertama di wilayah baru langsung menggagalkan gate
// dan memaksa keputusan sadar (typed decoder atau baseline baru
// dengan alasan di laporan ronde).
//
// Yang dihitung: kemunculan kata `dynamic` sebagai token di kode,
// sesudah komentar dan literal string dibuang (lexer kecil di
// bawah), di berkas .dart non-generated. Kategori inventaris:
// `Map<String, dynamic>`, `List<dynamic>`, dan sisanya (dynamic
// telanjang / generik lain). Wilayah core/ekstensi/JS adalah Q9,
// bukan gate ini.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Baseline ratchet per direktori (kunci: path relatif dari lib/).
/// Terukur pada head basis ronde Q10 (432 berkas features,
/// 1 generated dilewati, lib/data belum ada); hanya boleh turun.
const Map<String, int> kDynamicBaseline = <String, int>{
  'features/auth': 15, // rotasi RB1 vc23907: stack siklus248, diukur ulang persis
  'features/backup': 2,
  'features/companion': 157,
  'features/detail': 25,
  'features/home': 43, // rotasi RB5 vc23915 diukur ulang
  'features/onboarding': 4,
  'features/player': 95,
  'features/search': 11,
  'features/settings': 4,
  'features/shell': 1,
  'features/sources': 27,
  'features/transfer': 115,
  'features/watch_together': 32, // rotasi RB1 vc23907: diukur ulang persis
  'features/profiles': 1, // rotasi RB5 vc23915
  'features/downloads': 6, // rotasi RB5 vc23915
};

/// Total baseline; dijaga konsisten dengan jumlah per direktori.
const int kDynamicBaselineTotal = 538; // rotasi RB5 vc23915 diukur ulang persis

bool isGeneratedDart(String path) {
  final name = path.split('/').last;
  return name.endsWith('.g.dart') ||
      name.endsWith('.freezed.dart') ||
      name.endsWith('.gr.dart') ||
      name.endsWith('.mocks.dart');
}

/// Buang komentar (// dan /* */ bersarang) serta literal string
/// ('...', "...", r'...', r"...", triple-quote, interpolasi tetap
/// dibuang bersama string-nya) agar kata dynamic di komentar/teks
/// UI tidak terhitung sebagai tipe.
String stripCommentsAndStrings(String src) {
  final out = StringBuffer();
  var i = 0;
  final n = src.length;
  while (i < n) {
    final c = src[i];
    final next = i + 1 < n ? src[i + 1] : '';
    if (c == '/' && next == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && next == '*') {
      var depth = 1;
      i += 2;
      while (i < n && depth > 0) {
        if (src[i] == '/' && i + 1 < n && src[i + 1] == '*') {
          depth++;
          i += 2;
        } else if (src[i] == '*' && i + 1 < n && src[i + 1] == '/') {
          depth--;
          i += 2;
        } else {
          i++;
        }
      }
      out.write(' ');
      continue;
    }
    final isRaw = c == 'r' && (next == "'" || next == '"');
    if (c == "'" || c == '"' || isRaw) {
      final quote = isRaw ? next : c;
      var j = isRaw ? i + 2 : i + 1;
      final triple =
          j + 1 < n && src[j] == quote && src[j + 1] == quote;
      if (triple) {
        j += 2;
        while (j < n) {
          if (src[j] == quote &&
              j + 2 < n &&
              src[j + 1] == quote &&
              src[j + 2] == quote) {
            j += 3;
            break;
          }
          j++;
        }
      } else {
        while (j < n) {
          if (!isRaw && src[j] == '\\') {
            j += 2;
            continue;
          }
          if (src[j] == quote || src[j] == '\n') {
            j++;
            break;
          }
          j++;
        }
      }
      out.write("''");
      i = j;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

final RegExp _dynamicWord = RegExp(r'\bdynamic\b');
final RegExp _mapDynamic = RegExp(r'\bMap\s*<\s*String\s*,\s*dynamic\s*>');
final RegExp _listDynamic = RegExp(r'\bList\s*<\s*dynamic\s*>');

class DynamicCount {
  const DynamicCount(this.total, this.mapString, this.list);
  final int total;
  final int mapString;
  final int list;
  int get other => total - mapString - list;
}

DynamicCount countDynamic(String source) {
  final code = stripCommentsAndStrings(source);
  return DynamicCount(
    _dynamicWord.allMatches(code).length,
    _mapDynamic.allMatches(code).length,
    _listDynamic.allMatches(code).length,
  );
}

/// Kunci wilayah: dua segmen pertama di bawah lib/
/// (mis. features/player, data/repo); berkas langsung di
/// lib/features masuk features/_root.
String regionKey(String relativePath) {
  final parts = relativePath.split('/');
  if (parts.length <= 2) return '${parts.first}/_root';
  return '${parts[0]}/${parts[1]}';
}

void main() {
  group('lexer hitung dynamic', () {
    test('komentar dan string tidak terhitung', () {
      const src = '''
        // dynamic di komentar baris
        /* dynamic /* bersarang dynamic */ masih komentar */
        final a = 'dynamic di string';
        final b = "Map<String, dynamic> di string";
        final c = r'dynamic raw';
      ''';
      expect(countDynamic(src).total, 0);
      final triple = "'" * 3;
      expect(
        countDynamic('final d = ${triple}dynamic$triple;').total,
        0,
      );
    });

    test('kategori Map/List/lainnya dan batas kata', () {
      const src = '''
        Map<String, dynamic> a = {};
        List<dynamic> b = [];
        dynamic c;
        final dynamically = 1;
        Map<String,dynamic> d = {};
      ''';
      final count = countDynamic(src);
      expect(count.total, 4);
      expect(count.mapString, 2);
      expect(count.list, 1);
      expect(count.other, 1);
    });

    test('berkas generated dikenali', () {
      expect(isGeneratedDart('lib/features/x/a.g.dart'), isTrue);
      expect(isGeneratedDart('lib/features/x/a.freezed.dart'), isTrue);
      expect(isGeneratedDart('lib/features/x/a.dart'), isFalse);
    });

    test('kunci wilayah dua segmen', () {
      expect(regionKey('features/player/a.dart'), 'features/player');
      expect(regionKey('features/a.dart'), 'features/_root');
      expect(regionKey('data/repo/b.dart'), 'data/repo');
    });
  });

  group('ratchet dynamic features/data', () {
    test('baseline konsisten dan non-negatif', () {
      var sum = 0;
      for (final entry in kDynamicBaseline.entries) {
        expect(entry.value, greaterThanOrEqualTo(0),
            reason: 'baseline ${entry.key} negatif');
        sum += entry.value;
      }
      expect(sum, kDynamicBaselineTotal,
          reason: 'total baseline harus sama dengan jumlah per '
              'direktori; perbarui keduanya bersama');
    });

    test('hitungan per direktori tidak naik dari baseline', () {
      final roots = <String>['lib/features', 'lib/data']
          .where((p) => Directory(p).existsSync())
          .toList();
      expect(roots, contains('lib/features'),
          reason: 'lib/features wajib ada; gate tidak boleh '
              'lolos karena wilayah hilang');

      final counts = <String, int>{};
      var files = 0;
      for (final root in roots) {
        for (final entity
            in Directory(root).listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) {
            continue;
          }
          final rel = entity.path.replaceAll('\\', '/');
          if (isGeneratedDart(rel)) continue;
          files++;
          final key = regionKey(rel.substring('lib/'.length));
          final n = countDynamic(entity.readAsStringSync()).total;
          counts[key] = (counts[key] ?? 0) + n;
        }
      }
      expect(files, greaterThan(100),
          reason: 'pindaian terlalu sedikit berkas ($files); '
              'gate mungkin berjalan dari direktori salah');

      final violations = <String>[];
      final keys = <String>{...counts.keys, ...kDynamicBaseline.keys};
      for (final key in keys) {
        final actual = counts[key] ?? 0;
        final baseline = kDynamicBaseline[key] ?? 0;
        if (actual > baseline) {
          violations.add('$key: $actual > baseline $baseline');
        }
      }
      expect(violations, isEmpty,
          reason: 'dynamic naik di wilayah features/data — pakai '
              'typed decoder, atau naikkan baseline hanya dengan '
              'alasan tertulis di laporan ronde:\n'
              '${violations.join('\n')}');
    });
  });
}
