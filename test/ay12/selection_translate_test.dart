import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/translation_runtime_production.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/features/reader/novel_selection_translate.dart';

class _MemStore implements ProfileKeyValueStore {
  final Map<String, String> rows = {};
  @override
  Future<String?> read(String key) async => rows[key];
  @override
  Future<void> write(String key, String value) async => rows[key] = value;
  @override
  Future<void> delete(String key) async => rows.remove(key);
}

void main() {
  test('purgeProfile reports success and empty identity honestly', () async {
    final mem = _MemStore();
    final store = TranslationHistoryStore(mem);
    await store.record(
      ownerKey: 'owner-a',
      profileId: 'p1',
      incognito: false,
      settings: const TranslationSettings(targetLanguage: 'id'),
      entry: const TranslationHistoryEntry(
        surface: TranslationSurface.novel,
        sourceLanguage: 'ja',
        targetLanguage: 'id',
        sourceText: 'rahasia',
        translatedText: 'secret',
        provider: 'lingva',
        atEpochMs: 1700000000000,
      ),
    );
    expect(
      await store.purgeProfile(ownerKey: 'owner-a', profileId: 'p1'),
      isTrue,
    );
    expect(mem.rows, isEmpty);
    expect(await store.purgeProfile(ownerKey: '', profileId: 'p1'), isFalse);
    expect(await purgeTranslationHistoryForProfile('', 'p1'), isFalse);
    expect(await purgeTranslationHistoryForProfile('owner-a', ''), isFalse);
  });

  testWidgets('selection toolbar offers translate with selected text',
      (tester) async {
    String? translated;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelSelectionTranslateArea(
            onTranslateSelection: (text) => translated = text,
            child: const Text('bab satu rahasia novel'),
          ),
        ),
      ),
    );
    // Long-press to select a word and open the toolbar.
    await tester.longPress(find.text('bab satu rahasia novel'));
    await tester.pumpAndSettle();
    expect(find.text('Translate selection'), findsOneWidget);
    await tester.tap(find.text('Translate selection'));
    await tester.pumpAndSettle();
    expect(translated, isNotNull);
    expect(translated!.trim(), isNotEmpty);
    expect('bab satu rahasia novel', contains(translated!.trim()));
  });

  testWidgets('plain tap is re-reported for chrome toggle', (tester) async {
    Offset? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelSelectionTranslateArea(
            onTranslateSelection: (_) {},
            onTapUpPosition: (position) => tapped = position,
            child: const Text('bab satu rahasia novel'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('bab satu rahasia novel'));
    await tester.pumpAndSettle();
    expect(tapped, isNotNull);
  });
}
