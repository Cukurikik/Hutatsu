import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/subtitle_translate_service.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_online_translation_service.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_page_translation_models.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_translation_credential_store.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/novel_translation_service.dart';
import 'package:hutatsu/core/translation/plain_text_translation_service.dart';
import 'package:hutatsu/core/translation/translation_runtime.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';

class _MemStore implements ProfileKeyValueStore {
  final Map<String, String> rows = {};
  @override
  Future<String?> read(String key) async => rows[key];
  @override
  Future<void> write(String key, String value) async => rows[key] = value;
  @override
  Future<void> delete(String key) async => rows.remove(key);
}

class _CountingPlain extends PlainTextTranslationService {
  int calls = 0;
  @override
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    calls++;
    return '[$targetLanguage] $text';
  }
}

const _a = (ownerKey: 'owner-a', profileId: 'p1', incognito: false, epoch: 0);
const _b = (ownerKey: 'owner-a', profileId: 'p2', incognito: false, epoch: 0);
const _incognitoA = (ownerKey: 'owner-a', profileId: 'p1', incognito: true, epoch: 0);

TranslationRuntime _runtime(
  _MemStore mem,
  TranslationIdentity Function() identity, {
  Future<TranslationHistoryStore?> Function()? loader,
}) =>
    TranslationRuntime(
      settingsProvider: () =>
          const TranslationSettings(targetLanguage: 'id'),
      identityProvider: identity,
      historyStoreLoader: loader ?? () async => TranslationHistoryStore(mem),
      nowMs: () => 1700000000000,
    );

Future<void> _seed(_MemStore mem) => TranslationHistoryStore(mem).record(
      ownerKey: 'owner-a',
      profileId: 'p1',
      incognito: false,
      settings: const TranslationSettings(targetLanguage: 'id'),
      entry: const TranslationHistoryEntry(
        surface: TranslationSurface.novel,
        sourceLanguage: 'en',
        targetLanguage: 'id',
        sourceText: 'secret of A',
        translatedText: 'rahasia A',
        provider: 'legacy',
        atEpochMs: 1,
      ),
    );

void main() {
  group('AY11 race record ganti profil/incognito', () {
    test('novel: ganti profil tengah terjemahan = nol riwayat A maupun B',
        () async {
      final mem = _MemStore();
      var identity = _a;
      final service = NovelTranslationService(
        runtime: _runtime(mem, () => identity),
        translator: (text,
            {required sourceLanguage, required targetLanguage}) async {
          identity = _b; // user switches profile mid-network
          return 'ID:$text';
        },
      );
      final result = await service.translate('Chapter of A.');
      expect(result.translatedText, 'ID:Chapter of A.');
      expect(mem.rows, isEmpty,
          reason: 'teks A tidak boleh masuk riwayat B (atau A sesudah pindah)');
    });

    test('novel: incognito menyala tengah terjemahan = nol tulis', () async {
      final mem = _MemStore();
      var identity = _a;
      final service = NovelTranslationService(
        runtime: _runtime(mem, () => identity),
        translator: (text,
            {required sourceLanguage, required targetLanguage}) async {
          identity = _incognitoA;
          return 'ID:$text';
        },
      );
      await service.translate('Chapter of A.');
      expect(mem.rows, isEmpty);
    });

    test('subtitle: ganti profil tengah terjemahan = nol riwayat', () async {
      final mem = _MemStore();
      var identity = _a;
      // Flip identity inside the first line translation.
      final flipping = _FlippingPlain(() => identity = _b);
      final service = SubtitleTranslateService.forTesting(
        translationService: flipping,
        runtime: _runtime(mem, () => identity),
      );
      final srt = await service.translate(
        '1\n00:00:01,000 --> 00:00:02,000\nHello world\n',
        'es',
      );
      expect(srt, contains('[id] Hello world'));
      expect(mem.rows, isEmpty);
    });

    test('manga teks: ganti profil tengah terjemahan = nol riwayat',
        () async {
      final mem = _MemStore();
      var identity = _a;
      final service = MangaOnlineTranslationService(
        googleTranslator: (text,
            {required sourceLanguage, required targetLanguage}) async {
          identity = _b;
          return '[$targetLanguage] $text';
        },
        runtime: _runtime(mem, () => identity),
      );
      final out = await service.translateTexts(
        provider: MangaOnlineTranslationProvider.google,
        texts: const ['konnichiwa'],
        sourceLanguage: 'ja',
        targetLanguage: 'en',
      );
      expect(out, ['[en] konnichiwa']);
      expect(mem.rows, isEmpty);
    });

    test('manga gemini: riwayat tercatat 1 entri provider bernama',
        () async {
      final mem = _MemStore();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response<Object?>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {'text': '{"translations":["Hello"]}'},
                      ],
                    },
                  },
                ],
              },
            ),
          ),
        ),
      );
      final service = MangaOnlineTranslationService(
        dio: dio,
        credentials: MangaTranslationCredentialStore(
          storage: _MemorySecureStorage(
            {'manga_translation_gemini_api_key': 'g-key'},
          ),
        ),
        runtime: _runtime(mem, () => _a),
      );
      final out = await service.translateTexts(
        provider: MangaOnlineTranslationProvider.gemini,
        texts: const ['konnichiwa'],
        sourceLanguage: 'ja',
        targetLanguage: 'en',
      );
      expect(out, ['Hello']);
      final history = await TranslationHistoryStore(mem)
          .list(ownerKey: 'owner-a', profileId: 'p1');
      expect(history, hasLength(1));
      expect(history.single.surface, TranslationSurface.manga);
      expect(history.single.provider, 'gemini');
      expect(history.single.sourceText, 'konnichiwa');
    });
  });

  group('AY11 list/clear race buka box', () {
    test('listHistory: ganti profil saat box membuka = kosong, bukan A',
        () async {
      final mem = _MemStore();
      await _seed(mem);
      var identity = _a;
      final gate = Completer<TranslationHistoryStore?>();
      final runtime = _runtime(mem, () => identity, loader: () => gate.future);
      final pending = runtime.listHistory();
      identity = _b;
      gate.complete(TranslationHistoryStore(mem));
      expect(await pending, isEmpty);
    });

    test('clearHistory: incognito menyala saat box membuka = A utuh',
        () async {
      final mem = _MemStore();
      await _seed(mem);
      var identity = _a;
      final gate = Completer<TranslationHistoryStore?>();
      final runtime = _runtime(mem, () => identity, loader: () => gate.future);
      final pending = runtime.clearHistory();
      identity = _incognitoA;
      gate.complete(TranslationHistoryStore(mem));
      expect(await pending, isFalse);
      expect(
        await TranslationHistoryStore(mem)
            .list(ownerKey: 'owner-a', profileId: 'p1'),
        hasLength(1),
      );
    });

    test('clearHistory incognito sejak awal = no-op jujur false', () async {
      final mem = _MemStore();
      await _seed(mem);
      final runtime = _runtime(mem, () => _incognitoA);
      expect(await runtime.clearHistory(), isFalse);
      expect(mem.rows, hasLength(1));
    });
  });

  group('AY11 cache subtitle incognito', () {
    test('baris incognito tidak di-cache untuk profil berikutnya', () async {
      final mem = _MemStore();
      var identity = _incognitoA;
      final fake = _CountingPlain();
      final service = SubtitleTranslateService.forTesting(
        translationService: fake,
        runtime: _runtime(mem, () => identity),
      );
      const srtIn = '1\n00:00:01,000 --> 00:00:02,000\nHello world\n';
      await service.translate(srtIn, 'es');
      expect(fake.calls, 1);
      // Same line again while still incognito: no cache serve either.
      await service.translate(srtIn, 'es');
      expect(fake.calls, 2, reason: 'incognito tidak membaca cache');
      identity = _a;
      await service.translate(srtIn, 'es');
      expect(fake.calls, 3,
          reason: 'hasil incognito tidak tersaji ke profil normal');
      // Normal profile second run may use its own cache.
      await service.translate(srtIn, 'es');
      expect(fake.calls, 3);
      expect(mem.rows, isNotEmpty); // normal run recorded history
    });
  });
}

class _FlippingPlain extends PlainTextTranslationService {
  _FlippingPlain(this._flip);
  final void Function() _flip;
  @override
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    _flip();
    return '[$targetLanguage] $text';
  }
}

class _MemorySecureStorage implements MangaTranslationSecureStorage {
  _MemorySecureStorage(this.values);
  final Map<String, String> values;
  @override
  Future<String?> read({required String key}) async => values[key];
  @override
  Future<void> write({required String key, required String value}) async => values[key] = value;
  @override
  Future<void> delete({required String key}) async => values.remove(key);
}
