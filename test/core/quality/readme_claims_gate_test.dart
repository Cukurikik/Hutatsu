// Gate drift dokumentasi publik (P2, audit 20 Des 2026).
//
// README adalah klaim publik: setiap angka dan nama ekosistem di
// sana harus cocok dengan kode pada commit yang sama. Audit P2
// menemukan drift nyata: README menyebut 79 saran satu-ketuk
// padahal kSuggestedRepos berisi 88 (IReader/Shosetsu/Kotatsu/
// Hayase/Echo masuk sesudah angka itu ditulis), dan tabel
// ekosistem belum memuat Kotatsu, Shosetsu, Hayase, Echo.
// Angka lain terverifikasi cocok saat audit: 12 bahasa antarmuka
// (12 berkas ARB), 557 add-on Stremio (557 entri JSON bawaan),
// SDK Dart ^3.11.5 (pubspec), aset brand dan direktori pohon proyek.
//
// Di luar cakupan gate ini (wilayah ronde lain, jangan didobel):
// jumlah test 6.385 dan description pubspec adalah Q11; klaim
// toggle 18+ mengikuti kode branch ini dan wajib ditinjau ulang
// saat penghapusan gate umur merge.
//
// Aturan: mengubah angka/nama di README tanpa mengubah kode, atau
// sebaliknya, menggagalkan gate ini. Perbarui keduanya dalam
// commit yang sama.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

String _readme() => File('README.md').readAsStringSync();

/// Baris statistik Overview: empat angka tebal sebaris dengan urutan
/// test, bahasa, saran satu-ketuk, direktori Stremio. Angka test
/// wilayah Q11 dan tidak diasertakan di gate ini.
List<int> _statRow(String readme) {
  final match = RegExp(
          r'\|\s*\*\*([\d,]+)\*\*\s*\|\s*\*\*(\d+)\*\*\s*\|\s*\*\*(\d+)\*\*\s*\|\s*\*\*(\d+)\*\*')
      .firstMatch(readme);
  if (match == null) return const <int>[];
  return <int>[
    for (var i = 1; i <= 4; i++)
      int.parse(match.group(i)!.replaceAll(',', '')),
  ];
}

/// Semua kemunculan pola klaim [pattern] (satu grup angka).
List<int> _claims(String readme, String pattern) => RegExp(pattern)
    .allMatches(readme)
    .map((m) => int.parse(m.group(1)!.replaceAll(',', '')))
    .toList();

/// Nama tampilan README untuk tiap format saran di kode. Format
/// baru di enum wajib ditambah di sini DAN di tabel README.
const Map<SuggestedRepoFormat, String> _ecosystemNames =
    <SuggestedRepoFormat, String>{
  SuggestedRepoFormat.hutatsu: 'Hutatsu sources',
  SuggestedRepoFormat.mangayomi: 'Mangayomi',
  SuggestedRepoFormat.aniyomi: 'Aniyomi',
  SuggestedRepoFormat.mihon: 'Mihon',
  SuggestedRepoFormat.lnreader: 'LNReader',
  SuggestedRepoFormat.cloudstream: 'CloudStream',
  SuggestedRepoFormat.stremio: 'Stremio',
  SuggestedRepoFormat.nuvio: 'Nuvio',
  SuggestedRepoFormat.seanime: 'SeAnime',
  SuggestedRepoFormat.tsundoku: 'Tsundoku',
  SuggestedRepoFormat.ireader: 'IReader',
  SuggestedRepoFormat.kotatsu: 'Kotatsu',
  SuggestedRepoFormat.shosetsu: 'Shosetsu',
  SuggestedRepoFormat.hayase: 'Hayase',
  SuggestedRepoFormat.echo: 'Echo',
};

void main() {
  group('README claims match the code (P2 drift gate)', () {
    test('one-tap suggestion count equals kSuggestedRepos length', () {
      final readme = _readme();
      final claims = _claims(readme, r'\*\*(\d+) curated one-tap suggestions\*\*');
      expect(claims, hasLength(1),
          reason: 'klaim saran satu-ketuk harus ada tepat satu di prosa');
      expect(claims.single, kSuggestedRepos.length);
      // Tabel statistik di Overview memuat angka yang sama.
      expect(_statRow(readme), hasLength(4));
      expect(_statRow(readme)[2], kSuggestedRepos.length,
          reason: 'angka tabel statistik harus sama dengan kode');
    });

    test('interface language count equals ARB file count', () {
      final arbCount = Directory('lib/l10n')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.arb'))
          .length;
      final claims = _claims(_readme(), r'\*\*(\d+) interface languages\*\*');
      expect(claims, isNotEmpty);
      for (final claim in claims) {
        expect(claim, arbCount);
      }
      expect(_statRow(_readme())[1], arbCount);
    });

    test('Stremio directory count equals bundled JSON entries', () {
      final decoded =
          jsonDecode(File('assets/stremio_directory.json').readAsStringSync());
      expect(decoded, isA<List<dynamic>>());
      final entries = (decoded as List<dynamic>).length;
      final claims = _claims(_readme(), r'\*\*(\d+) add-ons\*\*');
      expect(claims, hasLength(1));
      expect(claims.single, entries);
      expect(_statRow(_readme())[3], entries);
    });

    test('every suggested format is named in the ecosystem table', () {
      final readme = _readme();
      final formatsInCode = kSuggestedRepos.map((r) => r.format).toSet();
      for (final format in formatsInCode) {
        final name = _ecosystemNames[format];
        expect(name, isNotNull,
            reason: 'format $format belum punya nama tampilan di gate');
        expect(readme.contains(name!), isTrue,
            reason: 'ekosistem $name ada di kode tapi tidak di README');
      }
      // Enum tidak boleh tumbuh diam-diam tanpa baris README.
      expect(_ecosystemNames.keys.toSet(), SuggestedRepoFormat.values.toSet());
    });

    test('Dart SDK claim equals pubspec environment constraint', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final sdk = RegExp(r'^\s*sdk:\s*(\S+)', multiLine: true)
          .firstMatch(pubspec)
          ?.group(1);
      expect(sdk, isNotNull);
      expect(_readme().contains('Dart `$sdk`'), isTrue,
          reason: 'klaim Dart di README harus sama dengan pubspec ($sdk)');
    });

    test('brand assets and project tree in README exist on disk', () {
      final readme = _readme();
      final assets = RegExp(r'(?:src|srcset)="(assets/[^"]+)"')
          .allMatches(readme)
          .map((m) => m.group(1)!)
          .toSet();
      expect(assets, isNotEmpty);
      for (final asset in assets) {
        expect(File(asset).existsSync(), isTrue,
            reason: 'aset README hilang dari disk: $asset');
      }
      for (final dir in const <String>[
        'lib',
        'android',
        'ios',
        'tvos',
        'assets',
        'supabase',
        'cloudflare',
        'test',
      ]) {
        expect(readme.contains('$dir/'), isTrue,
            reason: 'pohon proyek README tidak menyebut $dir/');
        expect(Directory(dir).existsSync(), isTrue,
            reason: 'direktori pohon proyek hilang: $dir');
      }
    });

    test('license claim matches LICENSE file', () {
      expect(_readme().contains('GPL-3.0'), isTrue);
      final license = File('LICENSE').readAsStringSync();
      expect(license.contains('GNU GENERAL PUBLIC LICENSE'), isTrue);
      expect(license.contains('Version 3'), isTrue);
    });
  });
}
