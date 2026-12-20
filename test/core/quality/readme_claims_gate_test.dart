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
// Jumlah test README dipin ke hitungan suite penuh nyata terakhir
// (lihat _pinnedTestCount); description pubspec bukan lagi template.
// Klaim gate umur (toggle 18+ penyaring, profil Anak) sudah dicabut
// dari README/PRIVACY mengikuti penghapusan gate umur oleh owner:
// sumber 18+ dilabeli, pilihan tetap di pengguna, tidak ada yang
// dikunci. Gate ini menjaga klaim itu tidak kembali diam-diam.
//
// Aturan: mengubah angka/nama di README tanpa mengubah kode, atau
// sebaliknya, menggagalkan gate ini. Perbarui keduanya dalam
// commit yang sama.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

String _readme() => File('README.md').readAsStringSync();

/// Angka test yang boleh diklaim README: hitungan lulus suite penuh
/// nyata terakhir, bukan perkiraan. Provenans: suite penuh di mesin
/// berat 20 Des 2026 pada vc23831 berakhir +14646 ~3 -1 (satu gagal
/// ratchet god-file yang sudah diketahui, bukan dihitung lulus).
/// Perbarui pin ini HANYA dari laporan suite penuh baru, bersama
/// angka README dalam commit yang sama.
const int _pinnedTestCount = 14646;

/// Baris statistik Overview: empat angka tebal sebaris dengan urutan
/// test, bahasa, saran satu-ketuk, direktori Stremio.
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

    test('test count equals pinned real full-suite count', () {
      expect(_statRow(_readme()), hasLength(4));
      expect(_statRow(_readme())[0], _pinnedTestCount,
          reason:
              'angka test README harus sama dengan pin suite nyata '
              '$_pinnedTestCount; perbarui keduanya dari suite penuh baru');
    });

    test('build section warns debug signing and universal target', () {
      final readme = _readme();
      expect(
          readme.contains(
              'flutter build apk --release '
              '--target-platform android-arm,android-arm64,android-x64'),
          isTrue,
          reason: 'perintah build README wajib target universal');
      expect(readme.toLowerCase().contains('debug signing'), isTrue,
          reason: 'README wajib memperingatkan fallback debug signing');
      expect(readme.contains('key.properties'), isTrue);
    });

    test('no age-gate, Emuly or old-name claims in public docs', () {
      final readme = _readme();
      for (final banned in const <String>[
        '18+ toggle',
        'filtered out of the suggestions',
        'Emuly',
        'zang' 'etsu',
        'spy' 'ou',
        'krish' 'na',
      ]) {
        expect(readme.toLowerCase().contains(banned.toLowerCase()), isFalse,
            reason: 'README tidak boleh memuat klaim basi: $banned');
      }
      final support = File('docs/SUPPORT.md').readAsStringSync();
      expect(support.contains('Emuly'), isFalse,
          reason: 'SUPPORT tidak boleh menyebut Emuly');
      final privacy = File('docs/PRIVACY.md').readAsStringSync();
      expect(privacy.contains('profil Anak'), isFalse,
          reason: 'PRIVACY tidak boleh menyebut profil Anak');
      expect(privacy.contains('Profil Anak'), isFalse);
    });

    test('adaptive palette license note points at the current path', () {
      final note =
          File('assets/licenses/adaptive_palette.txt').readAsStringSync();
      expect(note.contains('com/hutatsu/app/aniyomi/'), isTrue);
      expect(note.toLowerCase().contains('spy' 'ou'), isFalse);
      expect(
          Directory('android/app/src/main/kotlin/com/hutatsu/app/aniyomi')
              .existsSync(),
          isTrue,
          reason: 'path di catatan lisensi harus ada di disk');
      expect(File('assets/licenses/adaptive_palette.txt').existsSync(),
          isTrue);
    });

    test('license claim matches LICENSE file', () {
      expect(_readme().contains('GPL-3.0'), isTrue);
      final license = File('LICENSE').readAsStringSync();
      expect(license.contains('GNU GENERAL PUBLIC LICENSE'), isTrue);
      expect(license.contains('Version 3'), isTrue);
    });
  });
}
