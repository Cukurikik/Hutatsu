import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/aniyomi_repo_tab.dart';

AniyomiRepoEntry _entry(String name, List<String?> baseUrls) =>
    AniyomiRepoEntry(
      name: name,
      pkg: 'com.fake.${name.toLowerCase()}',
      apk: 'x.apk',
      lang: 'en',
      version: '1.0',
      code: 1,
      nsfw: false,
      sources: [
        for (var i = 0; i < baseUrls.length; i++)
          AniyomiRepoSource.fromJson({
            'id': i + 1,
            'lang': 'en',
            'name': '$name source $i',
            'baseUrl': baseUrls[i],
          }),
      ],
      repoBaseUrl: const RepoUrl('https://repo.example.com'),
    );

void main() {
  group('siklus70 RB2 label UI baseUrl tak usable', () {
    test('semua sources kosong/sampah -> hasNoUsableSourceBaseUrl', () {
      expect(_entry('A', ['', null]).hasNoUsableSourceBaseUrl, isTrue);
      expect(_entry('B', ['bukan url', 'ftp://x.example']).hasNoUsableSourceBaseUrl, isTrue);
    });

    test('campuran / valid / sources kosong -> tidak dilabeli', () {
      expect(_entry('C', ['', 'https://example.com']).hasNoUsableSourceBaseUrl, isFalse);
      expect(_entry('D', ['https://example.com']).hasNoUsableSourceBaseUrl, isFalse);
      expect(_entry('E', []).hasNoUsableSourceBaseUrl, isFalse);
    });

    testWidgets('baris repo melabeli Not usable, Install tetap bisa',
        (tester) async {
      AniyomiRepoEntry? installed;
      final entries = [
        _entry('Jellyfinlike', ['']),
        _entry('Mixed', ['', 'https://example.com']),
        _entry('Nosources', []),
      ];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AniyomiRepoTab(
            repoUrls: const [RepoUrl('https://repo.example.com')],
            onRemoveRepo: (_) {},
            fetchIndexFn: (_) async => entries,
            installFn: (e) async => installed = e,
            installedPkgsFn: (_) => false,
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text('Jellyfinlike'), findsOneWidget);
      expect(find.text('Not usable'), findsOneWidget);
      expect(find.text('Install'), findsNWidgets(3));

      await tester.tap(find.text('Install').first);
      await tester.pumpAndSettle(); // peringatan komunitas
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await tester.pump();
      expect(installed?.name, 'Jellyfinlike');
    });
  });
}
