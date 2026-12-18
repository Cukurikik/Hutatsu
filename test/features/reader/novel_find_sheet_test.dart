import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/features/reader/novel_find_sheet.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  testWidgets('find sheet searches and jumps by fraction', (tester) async {
    double? jumped;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showNovelFindSheet(
                context,
                plainText: 'alpha beta gamma beta delta',
                pageTexts: null,
                onJumpFraction: (f) => jumped = f,
                onJumpPage: (_) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('novel-find-field')),
      'beta',
    );
    await tester.pumpAndSettle();
    expect(find.text('2 results'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('novel-find-result-1')));
    await tester.pumpAndSettle();
    // Second 'beta' starts at offset 17 of 27.
    expect(jumped, closeTo(17 / 27, 0.001));
  });

  testWidgets('find sheet reports no results honestly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showNovelFindSheet(
                context,
                plainText: 'alpha beta gamma',
                pageTexts: null,
                onJumpFraction: (_) {},
                onJumpPage: (_) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('novel-find-field')),
      'zebra',
    );
    await tester.pumpAndSettle();
    expect(find.text('No results in this chapter'), findsOneWidget);
  });

  group('webtoonPageGap pref (Reader v2 wiring)', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('reader_v2_prefs');
      Hive.init(dir.path);
      await ReaderPrefs.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('defaults to seamless 0 and clamps both ways', () async {
      final prefs = ReaderPrefs();
      expect(prefs.webtoonPageGap, 0);
      await prefs.setWebtoonPageGap(24);
      expect(prefs.webtoonPageGap, 24);
      await prefs.setWebtoonPageGap(500);
      expect(prefs.webtoonPageGap, 48);
      await prefs.setWebtoonPageGap(-8);
      expect(prefs.webtoonPageGap, 0);
    });

    test('an imported oversized value is clamped on read', () async {
      final box = Hive.box(ReaderPrefs.boxName);
      await box.put('webtoonPageGap', 200);
      expect(ReaderPrefs().webtoonPageGap, 48);
    });
  });
}
