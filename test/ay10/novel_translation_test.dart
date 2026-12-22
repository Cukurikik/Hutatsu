import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/novel_translation_service.dart';
import 'package:hutatsu/core/translation/translation_runtime.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/features/reader/novel_translate_sheet.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _MemStore implements ProfileKeyValueStore {
  final Map<String, String> rows = {};

  @override
  Future<String?> read(String key) async => rows[key];

  @override
  Future<void> write(String key, String value) async => rows[key] = value;

  @override
  Future<void> delete(String key) async => rows.remove(key);
}

TranslationRuntime _runtime(
  _MemStore mem, {
  TranslationSettings settings = const TranslationSettings(
    targetLanguage: 'id',
  ),
  TranslationIdentity identity =
      (ownerKey: 'owner-a', profileId: 'p1', incognito: false, epoch: 0),
}) => TranslationRuntime(
  settingsProvider: () => settings,
  identityProvider: () => identity,
  historyStoreLoader: () async => TranslationHistoryStore(mem),
  nowMs: () => 1700000000000,
);

void main() {
  group('AY10 novel translation consumer', () {
    test('translates paragraphs, resolves novel surface, records once',
        () async {
      final mem = _MemStore();
      final calls = <(String, String, String)>[];
      final service = NovelTranslationService(
        runtime: _runtime(mem),
        translator: (text,
            {required sourceLanguage, required targetLanguage}) async {
          calls.add((text, sourceLanguage, targetLanguage));
          return 'ID:$text';
        },
      );

      final result = await service.translate('Para one.\n\nPara two.');

      expect(result.translatedText, 'ID:Para one.\n\nPara two.');
      expect(result.sourceLanguage, 'auto');
      expect(result.targetLanguage, 'id');
      expect(result.truncated, isFalse);
      expect(calls, hasLength(1));
      expect(calls.single.$2, 'auto');
      expect(calls.single.$3, 'id');

      final history = await TranslationHistoryStore(mem)
          .list(ownerKey: 'owner-a', profileId: 'p1');
      expect(history, hasLength(1));
      expect(history.single.surface, TranslationSurface.novel);
      expect(history.single.targetLanguage, 'id');
    });

    test('novel surface disabled refuses before any network call', () async {
      final mem = _MemStore();
      var called = false;
      final service = NovelTranslationService(
        runtime: _runtime(
          mem,
          settings: const TranslationSettings(
            targetLanguage: 'id',
            surfaces: {TranslationSurface.subtitle},
          ),
        ),
        translator: (text,
            {required sourceLanguage, required targetLanguage}) async {
          called = true;
          return text;
        },
      );

      await expectLater(
        service.translate('Hello'),
        throwsA(
          isA<NovelTranslationException>().having(
            (e) => e.refusal,
            'refusal',
            NovelTranslationRefusal.surfaceDisabled,
          ),
        ),
      );
      expect(called, isFalse);
      expect(mem.rows, isEmpty);
    });

    test('empty text and missing target refuse by name', () async {
      final mem = _MemStore();
      final noTarget = NovelTranslationService(
        runtime: _runtime(mem, settings: const TranslationSettings()),
        translator: (text,
                {required sourceLanguage, required targetLanguage}) async =>
            text,
      );
      await expectLater(
        noTarget.translate('   '),
        throwsA(
          isA<NovelTranslationException>().having(
            (e) => e.refusal,
            'refusal',
            NovelTranslationRefusal.emptyText,
          ),
        ),
      );
      await expectLater(
        noTarget.translate('Hello'),
        throwsA(
          isA<NovelTranslationException>().having(
            (e) => e.refusal,
            'refusal',
            NovelTranslationRefusal.noTargetLanguage,
          ),
        ),
      );
    });

    test('incognito translates but writes no history', () async {
      final mem = _MemStore();
      final service = NovelTranslationService(
        runtime: _runtime(
          mem,
          identity: (ownerKey: 'owner-a', profileId: 'p1', incognito: true, epoch: 0),
        ),
        translator: (text,
                {required sourceLanguage, required targetLanguage}) async =>
            'ID:$text',
      );

      final result = await service.translate('Secret chapter.');
      expect(result.translatedText, 'ID:Secret chapter.');
      expect(mem.rows, isEmpty);
    });

    test('chunking caps chunk and total size honestly', () {
      final long = List.filled(40, 'word').join(' ');
      final chunks = chunkNovelText(
        '$long\n\n$long\n\n$long',
        maxChunkChars: 60,
        maxTotalChars: 130,
      );
      expect(chunks, isNotEmpty);
      for (final chunk in chunks) {
        expect(chunk.length, lessThanOrEqualTo(60));
      }
      final total = chunks.fold<int>(0, (sum, c) => sum + c.length);
      expect(total, lessThanOrEqualTo(130));
    });

    test('purgeProfile deletes only that owner+profile history row',
        () async {
      final mem = _MemStore();
      final store = TranslationHistoryStore(mem);
      const settings = TranslationSettings(targetLanguage: 'id');
      TranslationHistoryEntry entry(String text) => TranslationHistoryEntry(
            surface: TranslationSurface.novel,
            sourceLanguage: 'auto',
            targetLanguage: 'id',
            sourceText: text,
            translatedText: 'ID:$text',
            provider: 'legacy',
            atEpochMs: 1,
          );
      await store.record(
        ownerKey: 'owner-a',
        profileId: 'p1',
        incognito: false,
        settings: settings,
        entry: entry('gone'),
      );
      await store.record(
        ownerKey: 'owner-a',
        profileId: 'p2',
        incognito: false,
        settings: settings,
        entry: entry('kept-profile'),
      );
      await store.record(
        ownerKey: 'owner-b',
        profileId: 'p1',
        incognito: false,
        settings: settings,
        entry: entry('kept-owner'),
      );
      expect(mem.rows, hasLength(3));

      await store.purgeProfile(ownerKey: 'owner-a', profileId: 'p1');

      expect(
        await store.list(ownerKey: 'owner-a', profileId: 'p1'),
        isEmpty,
      );
      expect(
        await store.list(ownerKey: 'owner-a', profileId: 'p2'),
        hasLength(1),
      );
      expect(
        await store.list(ownerKey: 'owner-b', profileId: 'p1'),
        hasLength(1),
      );
      // Empty identity purges nothing (fail-closed, no wildcard).
      await store.purgeProfile(ownerKey: '', profileId: '');
      expect(mem.rows, hasLength(2));
    });

    testWidgets('sheet shows translated chapter text', (tester) async {
      final mem = _MemStore();
      final service = NovelTranslationService(
        runtime: _runtime(mem),
        translator: (text,
                {required sourceLanguage, required targetLanguage}) async =>
            'ID:$text',
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: NovelTranslateSheet(
              plainText: 'Chapter body.',
              service: service,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('ID:Chapter body.'), findsOneWidget);
    });
  });
}
