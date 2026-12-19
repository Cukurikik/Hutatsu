import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/translation/on_device_subtitle_translation.dart';

void main() {
  SubtitleTranslationPlan plan({
    String? source = 'en',
    String target = 'id',
    SubtitleModelState model = SubtitleModelState.ready,
    bool consent = false,
    bool online = false,
    bool incognito = false,
    bool dataSaver = false,
    bool metered = false,
    int? bytes,
  }) => OnDeviceSubtitleTranslationPolicy.plan(
    SubtitleTranslationRequest(
      sourceLanguage: source,
      targetLanguage: target,
      modelState: model,
      downloadConsented: consent,
      onlineFallbackOptedIn: online,
      incognito: incognito,
      dataSaver: dataSaver,
      meteredConnection: metered,
      estimatedModelBytes: bytes,
    ),
  );

  group('language normalisation', () {
    test('region and case are stripped, junk is rejected', () {
      expect(
        OnDeviceSubtitleTranslationPolicy.normaliseLanguage('en-US'),
        'en',
      );
      expect(OnDeviceSubtitleTranslationPolicy.normaliseLanguage(' ID '), 'id');
      expect(
        OnDeviceSubtitleTranslationPolicy.normaliseLanguage('auto'),
        isNull,
      );
      expect(OnDeviceSubtitleTranslationPolicy.normaliseLanguage(''), isNull);
      expect(
        OnDeviceSubtitleTranslationPolicy.normaliseLanguage('english!'),
        isNull,
      );
      expect(OnDeviceSubtitleTranslationPolicy.normaliseLanguage(null), isNull);
    });

    test('same language is identity, even across regions', () {
      final p = plan(source: 'en-US', target: 'en-GB');
      expect(p.route, SubtitleTranslationRoute.identity);
      expect(p.subtitleTextLeavesDevice, isFalse);
    });

    test('invalid target is blocked, never routed online', () {
      final p = plan(target: 'not a language', online: true);
      expect(p.route, SubtitleTranslationRoute.blocked);
      expect(p.block, SubtitleTranslationBlock.invalidLanguage);
    });
  });

  group('ready model', () {
    test('translates on device with no egress', () {
      final p = plan();
      expect(p.route, SubtitleTranslationRoute.onDevice);
      expect(p.subtitleTextLeavesDevice, isFalse);
      expect(p.downloadsModel, isFalse);
    });

    test('ready model still works in incognito and data saver', () {
      final p = plan(incognito: true, dataSaver: true, metered: true);
      expect(p.route, SubtitleTranslationRoute.onDevice);
    });

    test('unknown source never guesses a local pair', () {
      final blocked = plan(source: 'auto');
      expect(blocked.route, SubtitleTranslationRoute.blocked);
      expect(blocked.block, SubtitleTranslationBlock.sourceLanguageUnknown);
      final online = plan(source: null, online: true);
      expect(online.route, SubtitleTranslationRoute.onlineFallback);
      expect(online.subtitleTextLeavesDevice, isTrue);
    });
  });

  group('model download', () {
    test('consented download runs, then translates locally', () {
      final p = plan(model: SubtitleModelState.notDownloaded, consent: true);
      expect(p.route, SubtitleTranslationRoute.downloadThenOnDevice);
      expect(p.downloadsModel, isTrue);
      expect(p.subtitleTextLeavesDevice, isFalse);
    });

    test('no consent means no download and no silent online route', () {
      final p = plan(model: SubtitleModelState.notDownloaded);
      expect(p.route, SubtitleTranslationRoute.blocked);
      expect(p.block, SubtitleTranslationBlock.consentRequired);
    });

    test('incognito blocks download and online fallback alike', () {
      final p = plan(
        model: SubtitleModelState.notDownloaded,
        consent: true,
        online: true,
        incognito: true,
      );
      expect(p.route, SubtitleTranslationRoute.blocked);
      expect(p.block, SubtitleTranslationBlock.incognito);
    });

    test('data saver on a metered connection defers the download', () {
      final p = plan(
        model: SubtitleModelState.notDownloaded,
        consent: true,
        dataSaver: true,
        metered: true,
      );
      expect(p.route, SubtitleTranslationRoute.blocked);
      expect(p.block, SubtitleTranslationBlock.dataSaverMetered);
      // Unmetered or saver off: the consented download proceeds.
      expect(
        plan(
          model: SubtitleModelState.notDownloaded,
          consent: true,
          dataSaver: true,
        ).route,
        SubtitleTranslationRoute.downloadThenOnDevice,
      );
    });

    test('oversized model is never fetched, consent or not', () {
      final p = plan(
        model: SubtitleModelState.notDownloaded,
        consent: true,
        bytes: OnDeviceSubtitleTranslationPolicy.maxModelBytes + 1,
      );
      expect(p.route, SubtitleTranslationRoute.blocked);
      expect(p.block, SubtitleTranslationBlock.modelTooLarge);
    });

    test('failed model may retry with consent; downloading waits', () {
      expect(
        plan(model: SubtitleModelState.failed, consent: true).route,
        SubtitleTranslationRoute.downloadThenOnDevice,
      );
      final waiting = plan(
        model: SubtitleModelState.downloading,
        consent: true,
      );
      expect(waiting.route, SubtitleTranslationRoute.blocked);
      expect(waiting.block, SubtitleTranslationBlock.modelDownloading);
    });

    test('online fallback needs its own opt-in, download consent '
        'does not imply it', () {
      final p = plan(
        model: SubtitleModelState.notDownloaded,
        consent: true,
        dataSaver: true,
        metered: true,
        online: true,
      );
      expect(p.route, SubtitleTranslationRoute.onlineFallback);
      expect(p.subtitleTextLeavesDevice, isTrue);
    });
  });

  group('batcher', () {
    test('dedupes, skips empty and overlong lines, keeps order', () {
      final batches = SubtitleTranslationBatcher.batch([
        ' Hello ',
        '',
        'Hello',
        'x' * (SubtitleTranslationBatcher.maxLineChars + 1),
        'World',
      ]);
      expect(batches, hasLength(1));
      expect(batches.single.lines, ['Hello', 'World']);
    });

    test('batches respect the line cap', () {
      final lines = [for (var i = 0; i < 70; i++) 'line $i'];
      final batches = SubtitleTranslationBatcher.batch(lines);
      expect(batches.map((b) => b.lines.length), [32, 32, 6]);
      expect(
        batches.expand((b) => b.lines).toSet(),
        hasLength(70),
      );
    });
  });

  group('cache', () {
    test('pair isolation: one target never serves another', () {
      final cache = SubtitleTranslationCache();
      cache.store('en', 'id', 'Hello', 'Halo');
      expect(cache.lookup('en', 'id', 'Hello'), 'Halo');
      expect(cache.lookup('en', 'es', 'Hello'), isNull);
      expect(cache.lookup('id', 'en', 'Hello'), isNull);
    });

    test('invalid pairs and empty values are never stored', () {
      final cache = SubtitleTranslationCache();
      cache.store('en', 'en', 'Hello', 'Hello');
      cache.store('auto', 'id', 'Hello', 'Halo');
      cache.store('en', 'id', 'Hello', '  ');
      expect(cache.length, 0);
      expect(cache.lookup('en', 'id', ''), isNull);
    });

    test('LRU eviction drops the least recently used entry', () {
      final cache = SubtitleTranslationCache(maxEntries: 2);
      cache.store('en', 'id', 'a', 'A');
      cache.store('en', 'id', 'b', 'B');
      expect(cache.lookup('en', 'id', 'a'), 'A'); // a now freshest
      cache.store('en', 'id', 'c', 'C');
      expect(cache.lookup('en', 'id', 'b'), isNull);
      expect(cache.lookup('en', 'id', 'a'), 'A');
      expect(cache.lookup('en', 'id', 'c'), 'C');
    });

    test('clearPair drops exactly one pair; hash is stable', () {
      final cache = SubtitleTranslationCache();
      cache.store('en', 'id', 'Hello', 'Halo');
      cache.store('en', 'es', 'Hello', 'Hola');
      cache.clearPair('en', 'id');
      expect(cache.lookup('en', 'id', 'Hello'), isNull);
      expect(cache.lookup('en', 'es', 'Hello'), 'Hola');
      expect(
        SubtitleTranslationCache.lineHash('Hello'),
        SubtitleTranslationCache.lineHash('Hello'),
      );
      expect(
        SubtitleTranslationCache.lineHash('Hello'),
        isNot(SubtitleTranslationCache.lineHash('Hellp')),
      );
    });
  });
}
