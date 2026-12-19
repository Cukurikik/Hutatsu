// P2 drift gate: public README claims must match the code on this branch.
// Numbers are derived from live sources (suggested repos, ARB files,
// bundled Stremio directory), never copied by hand into this test.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

void main() {
  final readme = File('README.md').readAsStringSync();

  test('one-tap suggestion count matches kSuggestedRepos', () {
    expect(readme, contains('${kSuggestedRepos.length} curated one-tap'));
    expect(readme, contains('**${kSuggestedRepos.length}**'));
  });

  test('interface language count matches ARB files', () {
    final arbs = Directory('lib/l10n')
        .listSync()
        .where((e) => e.path.endsWith('.arb'))
        .length;
    expect(readme, contains('$arbs interface languages'));
    expect(readme, contains('**$arbs**'));
  });

  test('Stremio directory count matches bundled JSON', () {
    final entries =
        jsonDecode(File('assets/stremio_directory.json').readAsStringSync())
            as List<dynamic>;
    expect(readme, contains('${entries.length} add-ons'));
    expect(readme, contains('**${entries.length}**'));
  });

  test('every suggested format is named in the ecosystem table', () {
    const display = <SuggestedRepoFormat, String>{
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
    // Enum growth must add a README row and a display name here.
    expect(SuggestedRepoFormat.values, hasLength(display.length));
    for (final name in display.values) {
      expect(readme, contains(name), reason: 'README missing $name');
    }
  });

  test('exactly one Discord invite in README', () {
    final invites = RegExp(r'discord\.gg/[A-Za-z0-9]+')
        .allMatches(readme)
        .map((m) => m.group(0))
        .toSet();
    expect(invites, hasLength(1));
  });

  test('no stale hard-coded test-count claim', () {
    expect(readme, isNot(contains('6,385')));
    expect(RegExp(r'\*\*[\d,]+ automated tests\*\*').hasMatch(readme),
        isFalse);
  });

  test('Dart SDK claim matches pubspec and brand assets exist', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final sdk = RegExp(r'sdk:\s*(\S+)').firstMatch(pubspec)!.group(1);
    expect(readme, contains('Dart `$sdk`'));
    for (final asset in [
      'assets/brand/hutatsu-logo-for-dark.png',
      'assets/brand/hutatsu-logo-for-light.png',
      'assets/brand/hutatsu-mark.png',
    ]) {
      expect(File(asset).existsSync(), isTrue, reason: asset);
      expect(readme, contains(asset));
    }
  });

  test('README carries no legacy project name', () {
    final lower = readme.toLowerCase();
    expect(lower, isNot(contains('zan' 'getsu')));
    expect(lower, isNot(contains('sp' 'you')));
  });
}
