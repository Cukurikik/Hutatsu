// R21 — aturan state/DI + ratchet Hive.
//
// Gate statis (nol refactor besar): menjaga docs/STATE-DI-HIVE.md
// sinkron dengan kode dan mengunci tiga ratchet yang hanya boleh
// turun dari baseline terukur vc23835:
//   - lookup GetIt (`sl<`, `getIt<`, `GetIt.instance`): 2706
//     (vc23875: lookup ReadHistory berulang di app_sync_controller
//     jadi satu titik injeksi/getter, 2714 -> 2706)
//   - `setState(`: 1764
//   - `Hive.box` di luar store/repository: 308
// Hitungan sesudah komentar dan literal string dibuang, berkas
// generated dilewati. Ronde yang menurunkan hitungan wajib
// menurunkan baseline ke angka baru; menaikkan baseline hanya
// dengan alasan tertulis di laporan ronde.
//
// Inventaris box: setiap nama box yang dideklarasikan atau dipakai
// sebagai literal di lib/ wajib punya baris di tabel inventaris
// docs/STATE-DI-HIVE.md, dan sebaliknya (baris basi gagal). Box
// bersama lama dikunci jumlah deklarasi pemiliknya; box baru
// wajib tepat satu deklarasi pemilik.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Rotasi RB2 vc23891: stack gabungan RB2 (wiring purge
// watch-mute/EPUB + guard Danmaku terdaftar) menaikkan lookup
// GetIt; baseline diukur ulang persis, ratchet hanya turun
// sesudah ini.
const int kGetItLookupBaseline = 2718;
// Rotasi RB1 vc23888: +3 setState lokal layar auth/profil RB1
// (error PIN/connect), bukan state bersama; baseline diukur ulang.
// Rotasi RB2 vc23891: stack gabungan RB2 (reader komik/detail
// lokal per layar) menaikkan setState; baseline diukur ulang
// persis (1791), ratchet hanya turun sesudah ini.
// Rotasi RB4 vc23896: stack gabungan durian+yuzu siklus68-102
// (layar retry/busy-guard baru) diukur ulang persis 1842; ratchet
// hanya turun sesudah ini.
// Rotasi RB1 vc23907: stack siklus248 (layar/state baru lineage RB1)
// menaikkan setState; baseline diukur ulang persis 1853.
const int kSetStateBaseline = 1853;
// Rotasi RB1 vc23888: +5 Hive.box AniList login-mark AY11 di
// tracker service pemilik box; baseline diukur ulang persis.
// Rotasi RB2 vc23891: stack gabungan RB2 menaikkan Hive.box
// langsung; baseline diukur ulang persis (326), ratchet
// hanya turun sesudah ini.
// Rotasi RB5 vc23900: stack plum+box1 s.d. siklus118 mendarat;
// baseline diukur ulang persis (355), ratchet tetap hanya turun.
// Rotasi RB6 vc23901: +2 akses pemilik box baru (marker seed repo
// bawaan + meta versi penyimpanan); baseline diukur ulang 357.
// Rotasi RB1 vc23907: akses Hive.box pemilik box lineage RB1;
// baseline diukur ulang persis 378.
// Rotasi RB2 vc23911: stack lime siklus79-163 mendarat; _boxOrNull
// fail-closed pemilik box menambah Hive.box langsung terukur 390,
// baseline diukur ulang persis, ratchet tetap hanya turun sesudah ini.
// Rotasi RB4 vc23913: stack durian+yuzu siklus103-308 mendarat;
// Hive.box langsung terukur 392, baseline diukur ulang persis,
// ratchet tetap hanya turun sesudah ini.
// Rotasi RB5 vc23915: stack plum+box1 siklus119-336 mendarat;
// Hive.box langsung terukur 558 dari guard box fail-closed
// lineage RB5, baseline diukur ulang persis, ratchet hanya turun.
const int kHiveDirectOutsideStoreBaseline = 558;

/// Jumlah deklarasi pemilik maksimum untuk box bersama lama
/// (utang terdaftar di docs/STATE-DI-HIVE.md). Box lain: 1.
/// Pembaca backup tidak dihitung sebagai pemilik.
const Map<String, int> kSharedBoxDeclarationBaseline = <String, int>{
  'app_prefs': 7,
  'cloud_sync_v1': 2,
  'library_sync_meta': 7,
  'lnreader_repos': 2,
  'privacy_prefs': 5,
  'ui_prefs': 7,
};

const Set<String> kBackupReaderFiles = <String>{
  'lib/core/backup/library_backup.dart',
  'lib/core/backup/settings_backup.dart',
  'lib/core/backup/sources_backup.dart',
};

bool isGeneratedDart(String path) {
  final name = path.split('/').last;
  return name.endsWith('.g.dart') ||
      name.endsWith('.freezed.dart') ||
      name.endsWith('.gr.dart') ||
      name.endsWith('.mocks.dart');
}

/// Buang komentar dan literal string agar pola di komentar/teks UI
/// tidak terhitung sebagai kode (lexer yang sama dengan ratchet
/// dynamic Q10).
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
      final triple = j + 1 < n && src[j] == quote && src[j + 1] == quote;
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

final RegExp _getItLookup = RegExp(r'\bsl\s*<|\bgetIt\s*<|GetIt\.instance');
final RegExp _setState = RegExp(r'\bsetState\s*\(');
final RegExp _hiveBox = RegExp(r'Hive\.box\b');

/// Deklarasi pemilik: konstanta bernama *box* = 'nama', termasuk
/// default parameter journalBoxName di transfer store.
final RegExp _boxDeclaration = RegExp(
  r"(?:static\s+)?(?:const|final)\s+(?:String\s+)?_?\w*[Bb]ox\w*\s*=\s*'([^']+)'"
  r"|this\.journalBoxName\s*=\s*'([^']+)'",
);

/// Daftar boxNames (pembaca backup) — nama box, bukan kepemilikan.
final RegExp _boxNamesList = RegExp(
  r'boxNames\s*=\s*\[([^\]]*)\]',
  dotAll: true,
);
final RegExp _stringLiteral = RegExp(r"'([^']+)'");

/// Pemakaian literal nama box di titik pakai.
final RegExp _boxLiteralUse = RegExp(
  r"(?:Hive\.box(?:<[^>]*>)?|Hive\.openBox(?:<[^>]*>)?|"
  r"openBoxSafely|Hive\.isBoxOpen|Hive\.deleteBoxFromDisk)"
  r"\s*\(\s*'([^']+)'",
);

bool isStoreOrRepository(String relativePath) {
  final base = relativePath.split('/').last.toLowerCase();
  return base.contains('store') ||
      base.contains('repository') ||
      relativePath.startsWith('lib/core/hive/');
}

class Scan {
  int getItLookup = 0;
  int setState = 0;
  int hiveDirectOutside = 0;
  int files = 0;
  final Map<String, Set<String>> declarations = {};
  final Map<String, Set<String>> literalUses = {};
  final Set<String> boxNames = {};
}

Scan scanLib() {
  final scan = Scan();
  final lib = Directory('lib');
  expect(
    lib.existsSync(),
    isTrue,
    reason:
        'lib/ wajib ada; gate tidak boleh lolos dari '
        'direktori salah',
  );
  for (final entity in lib.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final rel = entity.path.replaceAll('\\', '/');
    if (isGeneratedDart(rel)) continue;
    scan.files++;
    final raw = entity.readAsStringSync();
    final code = stripCommentsAndStrings(raw);
    scan.getItLookup += _getItLookup.allMatches(code).length;
    scan.setState += _setState.allMatches(code).length;
    if (!isStoreOrRepository(rel)) {
      scan.hiveDirectOutside += _hiveBox.allMatches(code).length;
    }
    for (final m in _boxDeclaration.allMatches(raw)) {
      final name = m.group(1) ?? m.group(2)!;
      scan.boxNames.add(name);
      if (!kBackupReaderFiles.contains(rel)) {
        (scan.declarations[name] ??= <String>{}).add(rel);
      }
    }
    for (final m in _boxNamesList.allMatches(raw)) {
      for (final lit in _stringLiteral.allMatches(m.group(1)!)) {
        scan.boxNames.add(lit.group(1)!);
      }
    }
    for (final m in _boxLiteralUse.allMatches(raw)) {
      final name = m.group(1)!;
      scan.boxNames.add(name);
      (scan.literalUses[name] ??= <String>{}).add(rel);
    }
  }
  return scan;
}

/// Nama box dari tabel inventaris docs/STATE-DI-HIVE.md: baris
/// tabel yang sel pertamanya `nama` dan punya tiga kolom.
Set<String> documentedBoxes() {
  final doc = File('docs/STATE-DI-HIVE.md');
  expect(doc.existsSync(), isTrue, reason: 'docs/STATE-DI-HIVE.md wajib ada');
  final names = <String>{};
  final row = RegExp(r'^\| `([a-z0-9_]+)` \|', multiLine: true);
  for (final m in row.allMatches(doc.readAsStringSync())) {
    names.add(m.group(1)!);
  }
  return names;
}

void main() {
  group('lexer ratchet state/DI/Hive', () {
    test('komentar dan string tidak terhitung', () {
      const src = '''
        // sl<Foo>() setState(() Hive.box('x')
        /* Hive.box /* bersarang setState( */ masih komentar */
        final a = 'sl<Bar> setState(';
      ''';
      final code = stripCommentsAndStrings(src);
      expect(_getItLookup.allMatches(code).length, 0);
      expect(_setState.allMatches(code).length, 0);
      expect(_hiveBox.allMatches(code).length, 0);
    });

    test('pola nyata terhitung, batas kata dijaga', () {
      const src = '''
        final a = sl<Foo>();
        final b = getIt<Bar>();
        final c = GetIt.instance;
        setState(() {});
        final box = Hive.box('app_prefs');
        final notThis = mysl<Foo>();
      ''';
      final code = stripCommentsAndStrings(src);
      expect(_getItLookup.allMatches(code).length, 3);
      expect(_setState.allMatches(code).length, 1);
      expect(_hiveBox.allMatches(code).length, 1);
    });

    test('wilayah store/repository dikenali', () {
      expect(
        isStoreOrRepository('lib/core/echo/music_library_store.dart'),
        isTrue,
      );
      expect(
        isStoreOrRepository(
          'lib/core/repository/provider_settings_repository.dart',
        ),
        isTrue,
      );
      expect(isStoreOrRepository('lib/core/hive/safe_box.dart'), isTrue);
      expect(
        isStoreOrRepository('lib/features/home/home_screen.dart'),
        isFalse,
      );
    });
  });

  group('ratchet state/DI/Hive', () {
    late Scan scan;
    setUpAll(() => scan = scanLib());

    test('pindaian cukup luas', () {
      expect(
        scan.files,
        greaterThan(1000),
        reason:
            'pindaian hanya ${scan.files} berkas; gate '
            'mungkin berjalan dari direktori salah',
      );
    });

    test('lookup GetIt tidak naik dari baseline', () {
      expect(
        scan.getItLookup,
        lessThanOrEqualTo(kGetItLookupBaseline),
        reason:
            'lookup GetIt ${scan.getItLookup} > baseline '
            '$kGetItLookupBaseline — pakai constructor injection '
            'di batas modul (docs/STATE-DI-HIVE.md), atau naikkan '
            'baseline hanya dengan alasan tertulis di laporan '
            'ronde',
      );
    });

    test('setState tidak naik dari baseline', () {
      expect(
        scan.setState,
        lessThanOrEqualTo(kSetStateBaseline),
        reason:
            'setState ${scan.setState} > baseline '
            '$kSetStateBaseline — state bersama/async milik '
            'Cubit/ChangeNotifier (docs/STATE-DI-HIVE.md), atau '
            'naikkan baseline hanya dengan alasan tertulis',
      );
    });

    test('Hive.box langsung di luar store/repository tidak naik', () {
      expect(
        scan.hiveDirectOutside,
        lessThanOrEqualTo(kHiveDirectOutsideStoreBaseline),
        reason:
            'Hive.box di luar store/repository '
            '${scan.hiveDirectOutside} > baseline '
            '$kHiveDirectOutsideStoreBaseline — baca/tulis lewat '
            'API pemilik box (docs/STATE-DI-HIVE.md)',
      );
    });

    test('inventaris box sinkron dengan kode', () {
      final documented = documentedBoxes();
      final missing = scan.boxNames.difference(documented).toList()..sort();
      final stale = documented.difference(scan.boxNames).toList()..sort();
      expect(
        missing,
        isEmpty,
        reason:
            'box tanpa baris inventaris di '
            'docs/STATE-DI-HIVE.md: $missing',
      );
      expect(
        stale,
        isEmpty,
        reason:
            'baris inventaris basi (box sudah hilang dari '
            'kode): $stale',
      );
      expect(
        documented.length,
        greaterThan(100),
        reason:
            'inventaris hanya ${documented.length} box; '
            'tabel mungkin tidak terbaca',
      );
    });

    test('setiap literal box punya deklarasi pemilik', () {
      final orphans = <String>[];
      for (final entry in scan.literalUses.entries) {
        if ((scan.declarations[entry.key] ?? const <String>{}).isEmpty) {
          orphans.add(
            '${entry.key} dipakai literal di '
            '${entry.value.join(', ')} tanpa deklarasi pemilik',
          );
        }
      }
      expect(
        orphans,
        isEmpty,
        reason:
            'deklarasikan const boxName di berkas pemilik '
            'dan rujuk konstanta itu:\n${orphans.join('\n')}',
      );
    });

    test('deklarasi pemilik per box tidak bertambah', () {
      final violations = <String>[];
      for (final entry in scan.declarations.entries) {
        final allowed = kSharedBoxDeclarationBaseline[entry.key] ?? 1;
        if (entry.value.length > allowed) {
          violations.add(
            '${entry.key}: ${entry.value.length} '
            'deklarasi > $allowed (${entry.value.join(', ')})',
          );
        }
      }
      expect(
        violations,
        isEmpty,
        reason:
            'box bersama tidak boleh dapat deklarasi baru; '
            'rujuk pemilik yang ada (docs/STATE-DI-HIVE.md):\n'
            '${violations.join('\n')}',
      );
    });
  });
}
