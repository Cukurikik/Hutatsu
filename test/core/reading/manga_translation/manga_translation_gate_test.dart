import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_page_translation_models.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_page_translation_service.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_translation_gate.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_translation_platform.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MangaTranslationGateState _state({
  bool identityLoaded = true,
  bool incognito = false,
  bool isAdultContent = false,
  bool adultContentAllowed = true,
}) => MangaTranslationGateState(
  identityLoaded: identityLoaded,
  incognito: incognito,
  isAdultContent: isAdultContent,
  adultContentAllowed: adultContentAllowed,
);

class _FakePlatform implements MangaTranslationPlatform {
  int recognizeCalls = 0;
  int downloadCalls = 0;
  int offlineCalls = 0;

  @override
  Future<Set<String>> supportedOcrLanguages() async => {'ja'};

  @override
  Future<Set<String>> supportedOfflineLanguages() async => {'ja', 'en'};

  @override
  Future<MangaTranslationModelStatus> modelStatus({
    required String sourceLanguage,
    required String targetLanguage,
    required MangaTranslationEngine engine,
  }) async => const MangaTranslationModelStatus(
    ocrReady: true,
    sourceTranslationReady: true,
    targetTranslationReady: true,
  );

  @override
  Future<void> downloadModels({
    required String sourceLanguage,
    required String targetLanguage,
    required MangaTranslationEngine engine,
  }) async {
    downloadCalls++;
  }

  @override
  Future<MangaPageOcrResult> recognize({
    required String filePath,
    required String sourceLanguage,
  }) async {
    recognizeCalls++;
    return MangaPageOcrResult(
      imageWidth: 100,
      imageHeight: 100,
      regions: [
        MangaOcrRegion(
          text: 'secret page text',
          normalizedBounds: const Rect.fromLTWH(0.1, 0.1, 0.5, 0.2),
        ),
      ],
    );
  }

  @override
  Future<List<String>> translateTexts({
    required List<String> texts,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    offlineCalls++;
    return [for (final text in texts) 'offline:$text'];
  }
}

void main() {
  group('MangaTranslationGateState', () {
    test('allows egress for a loaded profile (no age gate)', () {
      expect(_state().egressBlock, isNull);
      expect(_state().egressAllowed, isTrue);
    });

    test('identity not loaded blocks before every other reason', () {
      expect(
        _state(identityLoaded: false, incognito: true)
            .egressBlock,
        MangaTranslationGateBlock.identityNotLoaded,
      );
    });

    test('no kidsProfile block exists (age gate removed)', () {
      expect(
        MangaTranslationGateBlock.values.map((block) => block.name),
        isNot(contains('kidsProfile')),
      );
      expect(_state().egressBlock, isNull);
    });

    test('incognito blocks egress', () {
      expect(
        _state(incognito: true).egressBlock,
        MangaTranslationGateBlock.incognito,
      );
    });

    test('adult content blocks when the profile may not use it', () {
      expect(
        _state(isAdultContent: true, adultContentAllowed: false).egressBlock,
        MangaTranslationGateBlock.adultContentNotAllowed,
      );
      expect(
        _state(isAdultContent: true, adultContentAllowed: true).egressBlock,
        isNull,
      );
    });

    test('live state is fail-closed without a registered profile store', () {
      // No ViewerProfileStore is registered in this test, so identity
      // cannot be proven and egress must stay blocked.
      expect(
        currentMangaTranslationGateState().egressBlock,
        MangaTranslationGateBlock.identityNotLoaded,
      );
    });
  });

  group('MangaPageTranslationService gate', () {
    test('online engine never reaches OCR or the translator when blocked',
        () async {
      final platform = _FakePlatform();
      var onlineCalls = 0;
      final service = MangaPageTranslationService(
        platform: platform,
        gateStateOf: () => _state(incognito: true),
        onlineTranslator:
            (text, {required sourceLanguage, required targetLanguage}) async {
              onlineCalls++;
              return text;
            },
      );

      expect(
        () => service.translatePage(
          pageUrl: PageUrl('https://example.test/page-1.jpg'),
          filePath: '/local/page-1.jpg',
          sourceLanguage: 'ja',
          targetLanguage: 'en',
          engine: MangaTranslationEngine.online,
        ),
        throwsA(
          isA<MangaTranslationGateException>().having(
            (error) => error.block,
            'block',
            MangaTranslationGateBlock.incognito,
          ),
        ),
      );
      expect(platform.recognizeCalls, 0);
      expect(onlineCalls, 0);
    });

    test('gate is re-read per request, not cached at construction', () async {
      final platform = _FakePlatform();
      var incognito = false;
      final service = MangaPageTranslationService(
        platform: platform,
        gateStateOf: () => _state(incognito: incognito),
        onlineTranslator:
            (text, {required sourceLanguage, required targetLanguage}) async =>
                'online:$text',
      );

      final allowed = await service.translatePage(
        pageUrl: PageUrl('https://example.test/page-1.jpg'),
        filePath: '/local/page-1.jpg',
        sourceLanguage: 'ja',
        targetLanguage: 'en',
        engine: MangaTranslationEngine.online,
      );
      expect(allowed!.regions.single.translatedText, startsWith('online:'));

      incognito = true;
      expect(
        () => service.translatePage(
          pageUrl: PageUrl('https://example.test/page-2.jpg'),
          filePath: '/local/page-2.jpg',
          sourceLanguage: 'ja',
          targetLanguage: 'en',
          engine: MangaTranslationEngine.online,
        ),
        throwsA(isA<MangaTranslationGateException>()),
      );
    });

    test('model download is blocked during incognito', () {
      final platform = _FakePlatform();
      final service = MangaPageTranslationService(
        platform: platform,
        gateStateOf: () => _state(incognito: true),
      );

      expect(
        () => service.downloadModels(
          sourceLanguage: 'ja',
          targetLanguage: 'en',
          engine: MangaTranslationEngine.offline,
        ),
        throwsA(
          isA<MangaTranslationGateException>().having(
            (error) => error.block,
            'block',
            MangaTranslationGateBlock.incognito,
          ),
        ),
      );
      expect(platform.downloadCalls, 0);
    });

    test('offline OCR and translation stay local during incognito',
        () async {
      final platform = _FakePlatform();
      final service = MangaPageTranslationService(
        platform: platform,
        gateStateOf: () => _state(incognito: true),
      );

      final result = await service.translatePage(
        pageUrl: PageUrl('https://example.test/page-1.jpg'),
        filePath: '/local/page-1.jpg',
        sourceLanguage: 'ja',
        targetLanguage: 'en',
        engine: MangaTranslationEngine.offline,
      );

      expect(result!.regions.single.translatedText, 'offline:secret page text');
      expect(platform.offlineCalls, 1);
    });

    test('gate exception message carries no page text', () {
      const error = MangaTranslationGateException(
        MangaTranslationGateBlock.incognito,
      );
      expect(error.toString(), isNot(contains('secret')));
      expect(error.toString(), contains('incognito'));
    });
  });
}
