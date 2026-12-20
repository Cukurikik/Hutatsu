// Ratchet inventaris skip / ignore / TODO (audit 20 Des 2026).
//
// Tujuan: jumlah test yang di-skip permanen, direktif analyzer
// `// ignore:` / `// ignore_for_file:`, dan penanda TODO/FIXME tidak
// boleh bertambah diam-diam. Inventaris di bawah adalah daftar PERSIS
// (path + isi baris ter-trim, termasuk duplikat), bukan sekadar angka:
// entri baru, entri basi (sudah dihapus dari kode tapi masih tercatat),
// dan substitusi isi pada jumlah yang sama semuanya gagal. Daftar
// hanya boleh menyusut; menambah entri butuh keputusan eksplisit yang
// mengubah file ini dalam commit yang sama.
//
// Basis terukur pada vc23783 (sebelum ronde ini):
// - skip permanen: 3, semuanya di cf_solve_needed_test.dart dengan
//   alasan yang sama (CF handling owner-disabled 2026-10-03).
// - direktif ignore di lib: 33 (10 kode tangan + 23 hasil generate
//   l10n: 11 locale x 2 + 1 app_localizations.dart).
// - direktif ignore di test: 9 nyata + 1 false positive berupa string
//   literal di stremio_directory_test.dart yang memeriksa ketiadaan
//   direktif itu di sumber lain; dicatat apa adanya agar pola longgar
//   di sini tidak bisa dipakai menyembunyikan direktif trailing.
// - TODO/FIXME (huruf kapital, kata utuh) di lib dan test: 0.
//   Kata Spanyol "todo" di ARB/locale bukan penanda TODO.
//
// File ini sendiri dikecualikan dari pemindaian karena memuat daftar
// inventarisnya; tanpa pengecualian itu daftar akan menghitung dirinya.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _selfPath =
    'test/core/quality/skip_ignore_todo_ratchet_test.dart';

final RegExp _skipPattern = RegExp(r'^\s*skip\s*:|@Skip\s*\(');
final RegExp _ignorePattern = RegExp(r'//\s*ignore(_for_file)?\s*:');
final RegExp _todoPattern = RegExp(r'\b(TODO|FIXME)\b');

/// Semua baris di bawah [root] yang cocok dengan [pattern], sebagai
/// `path :: isi ter-trim`, terurut, duplikat dipertahankan.
List<String> _scan(String root, RegExp pattern) {
  final hits = <String>[];
  for (final entity in Directory(root).listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll('\\', '/');
    if (path == _selfPath) continue;
    for (final line in entity.readAsLinesSync()) {
      if (pattern.hasMatch(line)) hits.add('$path :: ${line.trim()}');
    }
  }
  hits.sort();
  return hits;
}

const List<String> _expectedSkips = <String>[
  "test/core/provider/cf_solve_needed_test.dart :: "
      "skip: 'CF handling owner-disabled 2026-10-03',",
  "test/core/provider/cf_solve_needed_test.dart :: "
      "skip: 'CF handling owner-disabled 2026-10-03',",
  "test/core/provider/cf_solve_needed_test.dart :: "
      "skip: 'CF handling owner-disabled 2026-10-03', () async {",
];

const List<String> _expectedLibIgnores = <String>[
  'lib/core/playback/subtitle_search_service.dart :: '
      '// ignore: use_null_aware_elements',
  'lib/core/ui/placement_slide.dart :: '
      '// ignore: invalid_use_of_protected_member',
  'lib/features/home/home_screen_tv_screensaver.dart :: '
      '// ignore_for_file: deprecated_member_use',
  'lib/features/player/player_screen.dart :: '
      '// ignore: no_logic_in_create_state',
  'lib/features/search/bloc/search_bloc.dart :: '
      '// ignore: unawaited_futures',
  'lib/features/search/bloc/search_bloc.dart :: '
      '// ignore: unawaited_futures',
  'lib/features/sources/source_health_screen.dart :: '
      '// ignore: unawaited_futures',
  'lib/features/sources/source_settings_screen.dart :: '
      '// ignore: discarded_futures',
  'lib/features/sources/source_settings_screen.dart :: '
      '// ignore: discarded_futures',
  'lib/features/watch_together/watch_room_service.dart :: '
      '// ignore: invalid_use_of_internal_member',
  'lib/l10n/app_localizations.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_ar.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_ar.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_de.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_de.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_en.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_en.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_es.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_es.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_fr.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_fr.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_id.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_id.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_it.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_it.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_ja.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_ja.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_pt.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_pt.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_tr.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_tr.dart :: // ignore_for_file: type=lint',
  'lib/l10n/app_localizations_zh.dart :: // ignore: unused_import',
  'lib/l10n/app_localizations_zh.dart :: // ignore_for_file: type=lint',
];

const List<String> _expectedTestIgnores = <String>[
  'test/core/boot/hutatsu_app_test.dart :: '
      '// ignore: invalid_use_of_protected_member',
  'test/core/hive/hive_key_test.dart :: // ignore: implementation_imports',
  'test/core/hive/hive_key_test.dart :: // ignore: implementation_imports',
  'test/core/hive/hive_key_test.dart :: // ignore: implementation_imports',
  'test/core/hive/hive_key_test.dart :: // ignore: implementation_imports',
  'test/core/ui/poster_palette_test.dart :: '
      '// ignore: must_be_immutable — mutable decode counter is the '
      'point of this class.',
  'test/features/shell/root_shell_tv_test.dart :: '
      '// ignore_for_file: invalid_use_of_protected_member',
  'test/features/shell/schedule_nav_test.dart :: '
      '// ignore_for_file: invalid_use_of_protected_member',
  // False positive yang diketahui: string literal pemeriksa, bukan
  // direktif. Tetap dicatat persis agar tidak jadi celah.
  "test/features/sources/stremio_directory_test.dart :: "
      "expect(source, isNot(contains('// ignore:')), reason: path);",
  'test/subtitle_translate_test.dart :: // ignore: avoid_print',
];

void main() {
  group('ratchet skip/ignore/TODO', () {
    test('skip permanen persis 3 dan semuanya beralasan owner-disabled',
        () {
      final skips = _scan('test', _skipPattern);
      expect(skips, _expectedSkips,
          reason: 'skip baru/basi/substitusi: perbarui inventaris hanya '
              'dengan keputusan eksplisit, jangan tambah skip diam-diam');
      for (final skip in skips) {
        expect(skip, contains('owner-disabled 2026-10-03'),
            reason: 'setiap skip permanen wajib alasan + tanggal: $skip');
      }
    });

    test('direktif ignore lib persis inventaris (10 tangan + 23 l10n)',
        () {
      final ignores = _scan('lib', _ignorePattern);
      expect(ignores, _expectedLibIgnores,
          reason: 'ignore baru/basi/substitusi di lib');
      expect(
          ignores.where((e) => e.startsWith('lib/l10n/')).length, 23,
          reason: 'ignore hasil generate l10n');
      expect(
          ignores.where((e) => !e.startsWith('lib/l10n/')).length, 10,
          reason: 'ignore kode tangan lib hanya boleh menyusut');
    });

    test('direktif ignore test persis inventaris (9 nyata + 1 literal)',
        () {
      expect(_scan('test', _ignorePattern), _expectedTestIgnores,
          reason: 'ignore baru/basi/substitusi di test');
    });

    test('TODO/FIXME kapital di lib dan test nol', () {
      expect(_scan('lib', _todoPattern), isEmpty,
          reason: 'penanda TODO/FIXME baru di lib: kerjakan atau '
              'catat sebagai ronde antrean, bukan komentar menggantung');
      expect(_scan('test', _todoPattern), isEmpty,
          reason: 'penanda TODO/FIXME baru di test');
    });
  });
}
