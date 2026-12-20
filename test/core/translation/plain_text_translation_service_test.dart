import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/subtitle_translate_service.dart';
import 'package:hutatsu/core/translation/plain_text_translation_service.dart';
import 'package:hutatsu/core/translation/translator_chain.dart';

class _FakeProvider implements TranslatorProvider {
  _FakeProvider(this.name, this._fn);
  @override
  final String name;
  final Future<String> Function() _fn;
  @override
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) => _fn();
}

void main() {
  test('MB7: tanpa chain owner gagal jujur, nol egress Google', () async {
    final service = PlainTextTranslationService();
    expect(service.isConfigured, isFalse);
    await expectLater(
      service.translate('Hello', sourceLanguage: 'auto', targetLanguage: 'es'),
      throwsA(isA<TranslatorUnavailable>()),
    );
  });

  test('MB7: chain owner menjawab, fallback berurutan terbukti', () async {
    final service = PlainTextTranslationService(
      chain: TranslatorChain(providers: [
        _FakeProvider('a', () async => throw StateError('down')),
        _FakeProvider('b', () async => 'Hola'),
      ]),
    );
    expect(service.isConfigured, isTrue);
    expect(
      await service.translate('Hello',
          sourceLanguage: 'en', targetLanguage: 'es'),
      'Hola',
    );
  });

  test('parser subtitle lama tetap kompatibel', () {
    expect(
      PlainTextTranslationService.parseTranslatedBody(
        '[[["Hola ","Hello ",null,null,3],["mundo","world",null,null,3]],null,"en"]',
      ),
      'Hola mundo',
    );
    expect(PlainTextTranslationService.parseTranslatedBody('not json'), isNull);
    expect(
      PlainTextTranslationService.parseTranslatedBody('<html>blocked</html>'),
      isNull,
    );
    expect(PlainTextTranslationService.parseTranslatedBody('  '), isNull);
  });

  test('subtitle tanpa translator terkonfigurasi menjaga baris asli',
      () async {
    final service = SubtitleTranslateService.forTesting(
      translationService: PlainTextTranslationService(),
    );
    const subtitleText = 'Sensitive subtitle text';
    final translated = await service.translate(
      '1\n00:00:01,000 --> 00:00:02,000\n$subtitleText\n',
      'es',
    );
    expect(translated, contains(subtitleText));
  });

  test('gate: nol endpoint Google translate di lib', () {
    final hits = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        final text = entity.readAsStringSync();
        if (text.contains('translate.googleapis.com')) hits.add(entity.path);
      }
    }
    expect(hits, isEmpty);
  });
}
