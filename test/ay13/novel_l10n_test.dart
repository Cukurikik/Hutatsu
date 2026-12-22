import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/novel_translation_service.dart';
import 'package:hutatsu/core/translation/translation_runtime.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/features/reader/novel_selection_translate.dart';
import 'package:hutatsu/features/reader/novel_translate_sheet.dart';
import 'package:hutatsu/features/settings/translation_settings_sheet.dart';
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

NovelTranslationService _service(
  TranslationSettings settings, {
  NovelTextTranslator? translator,
}) {
  return NovelTranslationService(
    runtime: TranslationRuntime(
      settingsProvider: () => settings,
      identityProvider: () =>
          (ownerKey: 'owner-a', profileId: 'p1', incognito: false, epoch: 0),
      historyStoreLoader: () async => TranslationHistoryStore(_MemStore()),
    ),
    translator: translator ??
        (text, {required sourceLanguage, required targetLanguage}) async =>
            'ID:$text',
  );
}

Widget _app(Widget home, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: home),
  );
}

void main() {
  testWidgets('novel sheet title is novel-specific, id locale real',
      (tester) async {
    final service = _service(
      const TranslationSettings(targetLanguage: 'id'),
    );
    await tester.pumpWidget(
      _app(
        NovelTranslateSheet(plainText: 'Chapter body.', service: service),
        locale: const Locale('id'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Terjemahan novel'), findsOneWidget);
    expect(find.textContaining('ID:Chapter body.'), findsOneWidget);
  });

  testWidgets('refusals name their cause, not a bare label', (tester) async {
    // No target language.
    await tester.pumpWidget(
      _app(
        NovelTranslateSheet(
          key: const ValueKey('no-target'),
          plainText: 'Chapter body.',
          service: _service(const TranslationSettings()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Choose a target language in translation settings first.',
      ),
      findsOneWidget,
    );

    // Novel surface disabled.
    await tester.pumpWidget(
      _app(
        NovelTranslateSheet(
          key: const ValueKey('disabled'),
          plainText: 'Chapter body.',
          service: _service(
            const TranslationSettings(
              targetLanguage: 'id',
              surfaces: {TranslationSurface.manga},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Novel translation is turned off in translation settings.'),
      findsOneWidget,
    );

    // Empty text.
    await tester.pumpWidget(
      _app(
        NovelTranslateSheet(
          key: const ValueKey('empty'),
          plainText: '   ',
          service: _service(
            const TranslationSettings(targetLanguage: 'id'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('There is no text to translate.'), findsOneWidget);
  });

  testWidgets('provider failure says text, not page', (tester) async {
    final service = _service(
      const TranslationSettings(targetLanguage: 'id'),
      translator: (text,
              {required sourceLanguage, required targetLanguage}) async =>
          throw StateError('boom'),
    );
    await tester.pumpWidget(
      _app(NovelTranslateSheet(plainText: 'Chapter.', service: service)),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('could not translate this text'),
      findsOneWidget,
    );
    expect(find.textContaining('this page'), findsNothing);
  });

  testWidgets('truncated chapter says so in the sheet', (tester) async {
    final service = _service(
      const TranslationSettings(targetLanguage: 'id'),
    );
    await tester.pumpWidget(
      _app(
        NovelTranslateSheet(
          plainText: 'a ' * 7000,
          service: service,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Only the beginning of this chapter'),
      findsOneWidget,
    );
  });

  testWidgets('selection toolbar label is selection-specific',
      (tester) async {
    String? translated;
    await tester.pumpWidget(
      _app(
        NovelSelectionTranslateArea(
          onTranslateSelection: (text) => translated = text,
          child: const Text('bab satu rahasia novel'),
        ),
      ),
    );
    await tester.longPress(find.text('bab satu rahasia novel'));
    await tester.pumpAndSettle();
    expect(find.text('Translate selection'), findsOneWidget);
    await tester.tap(find.text('Translate selection'));
    await tester.pumpAndSettle();
    expect(translated, isNotNull);
  });

  testWidgets('settings sheet invalid instance URL names the problem',
      (tester) async {
    await tester.pumpWidget(
      _app(
        TranslationSettingsSheet(
          initial: const TranslationSettings(targetLanguage: 'id'),
          onSave: (_) async {},
          loadHistory: () async => const [],
          onClearHistory: () async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('translation-instance-field')),
      'not a url',
    );
    await tester.ensureVisible(find.byKey(const Key('translation-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('translation-save')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('valid instance URL'),
      findsOneWidget,
    );
  });

  test('new keys exist with real values in all 12 locales', () {
    const keys = [
      'novelTranslationTitle',
      'novelTranslationChapterAction',
      'novelTranslationSelectionAction',
      'novelTranslationNoTargetLanguage',
      'novelTranslationSurfaceDisabled',
      'novelTranslationEmptyText',
      'novelTranslationProviderError',
      'novelTranslationTruncated',
      'translationSection',
      'translationSourceLanguage',
      'translationTargetLanguage',
      'translationProvider',
      'translationInvalidInstanceUrl',
    ];
    const locales = [
      'ar', 'de', 'en', 'es', 'fr', 'id',
      'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
    ];
    final en = jsonDecode(
      File('lib/l10n/app_en.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final locale in locales) {
      final arb = jsonDecode(
        File('lib/l10n/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final key in keys) {
        final value = arb[key];
        expect(value, isA<String>(), reason: '$locale missing $key');
        expect((value as String).trim(), isNotEmpty,
            reason: '$locale empty $key');
        if (locale != 'en') {
          expect(value, isNot(en[key]),
              reason: '$locale $key is English fallback copy');
        }
      }
    }
  });
}
