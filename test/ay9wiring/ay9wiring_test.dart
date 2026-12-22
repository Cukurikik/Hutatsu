import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/subtitle_translate_service.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_online_translation_service.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_page_translation_models.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/plain_text_translation_service.dart';
import 'package:hutatsu/core/translation/translation_runtime.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/features/settings/translation_settings_sheet.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _Kv implements ProfileKeyValueStore {
  final Map<String, String> data = {};
  int writes = 0;
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async {
    writes++;
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async => data.remove(key);
}

class _FakePlain extends PlainTextTranslationService {
  final List<(String, String, String)> calls = [];
  @override
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    calls.add((text, sourceLanguage, targetLanguage));
    return '[$targetLanguage] $text';
  }
}

void main() {
  group('AY9WIRING runtime riwayat identitas hidup', () {
    late _Kv kv;
    late TranslationSettings settings;
    late TranslationIdentity identity;
    late TranslationRuntime runtime;

    setUp(() {
      kv = _Kv();
      settings = const TranslationSettings(targetLanguage: 'id');
      identity = (ownerKey: 'owner-a', profileId: 'p1', incognito: false, epoch: 0);
      runtime = TranslationRuntime(
        settingsProvider: () => settings,
        identityProvider: () => identity,
        historyStoreLoader: () async => TranslationHistoryStore(kv),
        nowMs: () => 1700000000000,
      );
    });

    Future<bool> record({TranslationSurface surface = TranslationSurface.subtitle}) =>
        runtime.record(
          surface: surface,
          sourceLanguage: 'en',
          targetLanguage: 'id',
          sourceText: 'hello',
          translatedText: 'halo',
          provider: 'lingva',
        );

    test('record+list per profil; ganti profil tidak bocor; clear hanya profil itu',
        () async {
      expect(await record(), isTrue);
      expect((await runtime.listHistory()).single.translatedText, 'halo');

      identity = (ownerKey: 'owner-a', profileId: 'p2', incognito: false, epoch: 0);
      expect(await runtime.listHistory(), isEmpty);
      expect(await runtime.clearHistory(), isTrue);

      identity = (ownerKey: 'owner-a', profileId: 'p1', incognito: false, epoch: 0);
      expect((await runtime.listHistory()).length, 1);
      expect(await runtime.clearHistory(), isTrue);
      expect(await runtime.listHistory(), isEmpty);
    });

    test('incognito/guest/history-off/permukaan tak diatur: nol tulis, list kosong',
        () async {
      identity = (ownerKey: 'owner-a', profileId: 'p1', incognito: true, epoch: 0);
      expect(await record(), isFalse);
      expect(await runtime.listHistory(), isEmpty);
      expect(await runtime.clearHistory(), isFalse);

      identity = (ownerKey: '', profileId: '', incognito: false, epoch: 0);
      expect(await record(), isFalse);

      identity = (ownerKey: 'owner-a', profileId: 'p1', incognito: false, epoch: 0);
      settings = settings.copyWith(historyEnabled: false);
      expect(await record(), isFalse);

      settings = settings.copyWith(
        historyEnabled: true,
        surfaces: {TranslationSurface.manga},
      );
      expect(await record(), isFalse);
      expect(await record(surface: TranslationSurface.manga), isTrue);
      expect(kv.writes, 1);
    });

    test('teks sama/kosong tidak dicatat; copyWith mempertahankan sisa', () async {
      expect(
        await runtime.record(
          surface: TranslationSurface.novel,
          sourceLanguage: 'en',
          targetLanguage: 'id',
          sourceText: 'same',
          translatedText: 'same',
          provider: 'lingva',
        ),
        isFalse,
      );
      final changed = settings.copyWith(instanceBaseUrl: 'https://x.example');
      expect(changed.targetLanguage, 'id');
      expect(changed.instanceBaseUrl, 'https://x.example');
      expect(changed.historyEnabled, isTrue);
    });
  });

  group('AY9WIRING consumer nyata', () {
    test('subtitle: target/source satu pintu menang + riwayat tercatat',
        () async {
      final kv = _Kv();
      final runtime = TranslationRuntime(
        settingsProvider: () => const TranslationSettings(
          sourceLanguage: 'en',
          targetLanguage: 'id',
        ),
        identityProvider: () =>
            (ownerKey: 'o', profileId: 'p', incognito: false, epoch: 0),
        historyStoreLoader: () async => TranslationHistoryStore(kv),
        nowMs: () => 1700000000000,
      );
      final fake = _FakePlain();
      final service = SubtitleTranslateService.forTesting(
        translationService: fake,
        runtime: runtime,
      );
      final srt = await service.translate(
        '1\n00:00:01,000 --> 00:00:02,000\nHello world\n',
        'es',
      );
      expect(srt, contains('[id] Hello world'));
      expect(fake.calls.single.$2, 'en');
      expect(fake.calls.single.$3, 'id');
      final history = await runtime.listHistory();
      expect(history.single.surface, TranslationSurface.subtitle);
      expect(history.single.sourceText, 'Hello world');
    });

    test('manga jalur teks: riwayat tercatat, bahasa injeksi tak diubah',
        () async {
      final kv = _Kv();
      final runtime = TranslationRuntime(
        settingsProvider: () =>
            const TranslationSettings(targetLanguage: 'fr'),
        identityProvider: () =>
            (ownerKey: 'o', profileId: 'p', incognito: false, epoch: 0),
        historyStoreLoader: () async => TranslationHistoryStore(kv),
        nowMs: () => 1700000000000,
      );
      final service = MangaOnlineTranslationService(
        googleTranslator: (text,
                {required sourceLanguage, required targetLanguage}) async =>
            '[$targetLanguage] $text',
        runtime: runtime,
      );
      final out = await service.translateTexts(
        provider: MangaOnlineTranslationProvider.google,
        texts: const ['konnichiwa'],
        sourceLanguage: 'ja',
        targetLanguage: 'en',
      );
      expect(out, ['[en] konnichiwa']);
      final history = await runtime.listHistory();
      expect(history.single.surface, TranslationSurface.manga);
      expect(history.single.targetLanguage, 'en');
    });
  });

  group('AY9WIRING sheet satu pintu', () {
    Future<void> pump(
      WidgetTester tester, {
      required Future<void> Function(TranslationSettings) onSave,
      List<TranslationHistoryEntry> history = const [],
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TranslationSettingsSheet(
              initial: const TranslationSettings(targetLanguage: 'id'),
              onSave: onSave,
              loadHistory: () async => history,
              onClearHistory: () async => true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('instance tak valid ditolak, valid tersimpan ternormalisasi',
        (tester) async {
      TranslationSettings? saved;
      await pump(tester, onSave: (s) async => saved = s);
      await tester.enterText(
        find.byKey(const Key('translation-instance-field')),
        'http://lingva.example.com',
      );
      await tester.ensureVisible(find.byKey(const Key('translation-save')));
      await tester.tap(find.byKey(const Key('translation-save')));
      await tester.pumpAndSettle();
      expect(saved, isNull);

      await tester.enterText(
        find.byKey(const Key('translation-instance-field')),
        'https://lingva.example.com/',
      );
      await tester.tap(find.byKey(const Key('translation-save')));
      await tester.pumpAndSettle();
      expect(saved?.instanceBaseUrl, 'https://lingva.example.com');
      expect(saved?.targetLanguage, 'id');
    });

    testWidgets('riwayat tampil di sheet', (tester) async {
      await pump(
        tester,
        onSave: (_) async {},
        history: const [
          TranslationHistoryEntry(
            surface: TranslationSurface.manga,
            sourceLanguage: 'ja',
            targetLanguage: 'id',
            sourceText: 'konnichiwa',
            translatedText: 'halo',
            provider: 'lingva',
            atEpochMs: 1700000000000,
          ),
        ],
      );
      expect(find.text('halo'), findsOneWidget);
      expect(find.byKey(const Key('translation-history-clear')), findsOneWidget);
    });
  });
}
