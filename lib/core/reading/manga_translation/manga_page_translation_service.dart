import '../../async/latest_only.dart';
import '../../async/single_flight.dart';
import '../../cache/memory_cache.dart';
import 'manga_page_translation_models.dart';
import 'manga_translation_gate.dart';
import 'manga_online_translation_service.dart';
import 'ocr_reading_order.dart';
import 'manga_translation_platform.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Translates OCR text for one page when explicitly requested by the reader.
class MangaPageTranslationService {
  MangaPageTranslationService({
    MangaTranslationPlatform? platform,
    MangaOnlineTextTranslator? onlineTranslator,
    MangaOnlineTranslationService? onlineTranslationService,
    MangaTranslationGateState Function()? gateStateOf,
  }) : _platform = platform ?? const MangaTranslationMethodChannelPlatform(),
       _onlineTranslationService =
           onlineTranslationService ??
           MangaOnlineTranslationService(googleTranslator: onlineTranslator),
       _gateStateOf = gateStateOf ?? currentMangaTranslationGateState;

  /// Maximum number of translated pages held in this service's memory cache.
  static const maxCachedPages = 12;

  final MangaTranslationPlatform _platform;
  final MangaTranslationGateState Function() _gateStateOf;
  final MangaOnlineTranslationService _onlineTranslationService;
  final _cache =
      MemoryCache<MangaPageTranslationKey, MangaPageTranslationResult>(
        capacity: maxCachedPages,
        touchOnGet: true,
        touchOnPut: true,
      );
  final _inFlight =
      SingleFlight<MangaPageTranslationKey, MangaPageTranslationResult?>();

  final _latestRequest = LatestOnly();

  /// Languages the active platform can recognize with its local OCR engine.
  Future<Set<String>> supportedOcrLanguages() =>
      _platform.supportedOcrLanguages();

  /// Languages available to the optional on-device translation engine.
  /// Platforms with no offline engine return an empty set.
  Future<Set<String>> supportedOfflineLanguages() =>
      _platform.supportedOfflineLanguages();

  /// Checks local OCR/translation model readiness without downloading them.
  Future<MangaTranslationModelStatus> modelStatus({
    required String sourceLanguage,
    required String targetLanguage,
    required MangaTranslationEngine engine,
  }) => _platform.modelStatus(
    sourceLanguage: sourceLanguage,
    targetLanguage: targetLanguage,
    engine: engine,
  );

  /// Downloads missing models after the reader has obtained user consent.
  ///
  /// A download is network egress plus persistent model storage, so
  /// it is fail-closed behind the profile/incognito gate even after
  /// consent: consent given under one profile must not download
  /// models during incognito or before identity loads.
  Future<void> downloadModels({
    required String sourceLanguage,
    required String targetLanguage,
    required MangaTranslationEngine engine,
  }) {
    _requireEgressAllowed();
    return _platform.downloadModels(
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      engine: engine,
    );
  }

  void _requireEgressAllowed() {
    final block = _gateStateOf().egressBlock;
    if (block != null) throw MangaTranslationGateException(block);
  }

  Future<bool> isProviderConfigured(
    MangaOnlineTranslationProvider provider,
  ) async {
    try {
      return await _onlineTranslationService.isProviderConfigured(provider);
    } on Object {
      // A secure-store read issue must not block the existing Google path or
      // opening reader settings. The provider remains unavailable until its
      // key can be saved successfully.
      return false;
    }
  }

  Future<void> saveProviderKey(
    MangaOnlineTranslationProvider provider,
    String key,
  ) => _onlineTranslationService.saveProviderKey(provider, key);

  Future<void> removeProviderKey(MangaOnlineTranslationProvider provider) =>
      _onlineTranslationService.removeProviderKey(provider);

  /// Invalidates pending requests after the reader page or translation config
  /// changes. Native work already in progress may finish, but its result is
  /// discarded and is not added to the cache.
  void invalidatePendingRequests() {
    _latestRequest.invalidate();
    _inFlight.clear();
  }

  /// Recognizes and translates [filePath] for this page.
  ///
  /// Call this method only in response to an explicit reader action. OCR gets
  /// only the local image path. Online translation receives each OCR string
  /// through the text-only translator; offline translation uses the native
  /// text translation method.
  ///
  /// Returns null if [invalidatePendingRequests] is called before this request
  /// completes.
  Future<MangaPageTranslationResult?> translatePage({
    required PageUrl pageUrl,
    required String filePath,
    required String sourceLanguage,
    required String targetLanguage,
    required MangaTranslationEngine engine,
    MangaOnlineTranslationProvider onlineProvider =
        MangaOnlineTranslationProvider.google,
  }) {
    if (engine == MangaTranslationEngine.online) {
      _requireEgressAllowed();
    }
    final generation = _latestRequest.current;
    final key = MangaPageTranslationKey(
      pageUrl: pageUrl,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      engine: engine,
      onlineProvider: engine == MangaTranslationEngine.online
          ? onlineProvider
          : MangaOnlineTranslationProvider.google,
    );
    final cached = _cache.get(key);
    if (cached != null) return Future.value(cached);

    return _inFlight.run(
      key,
      () => _translatePage(
        key: key,
        filePath: filePath,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        engine: engine,
        onlineProvider: key.onlineProvider,
        generation: generation,
      ),
    );
  }

  Future<MangaPageTranslationResult?> _translatePage({
    required MangaPageTranslationKey key,
    required String filePath,
    required String sourceLanguage,
    required String targetLanguage,
    required MangaTranslationEngine engine,
    required MangaOnlineTranslationProvider onlineProvider,
    required LatestOnlyToken generation,
  }) async {
    try {
      final ocrResult = await _platform.recognize(
        filePath: filePath,
        sourceLanguage: sourceLanguage,
      );
      if (!_latestRequest.isCurrent(generation)) return null;

      // AY20: reading order (vertical RTL for ja/zh, RTL for
      // ar/he/fa/ur) before translation, confidence carried through.
      final orderedRegions = sortOcrRegions(
        ocrResult.regions,
        ocrDirectionForSourceLanguage(sourceLanguage),
      );
      if (orderedRegions.isEmpty) {
        final result = MangaPageTranslationResult(
          imageWidth: ocrResult.imageWidth,
          imageHeight: ocrResult.imageHeight,
          regions: const [],
        );
        _cacheResult(key, result);
        return result;
      }

      final sourceTexts = orderedRegions
          .map((region) => region.text)
          .toList(growable: false);
      final translatedTexts = switch (engine) {
        MangaTranslationEngine.online => await _translateOnline(
          sourceTexts,
          sourceLanguage: sourceLanguage,
          targetLanguage: targetLanguage,
          provider: onlineProvider,
          generation: generation,
        ),
        MangaTranslationEngine.offline => await _translateOffline(
          sourceTexts,
          sourceLanguage: sourceLanguage,
          targetLanguage: targetLanguage,
          generation: generation,
        ),
      };
      if (translatedTexts == null || !_latestRequest.isCurrent(generation)) {
        return null;
      }
      if (translatedTexts.length != orderedRegions.length) {
        throw FormatException(
          'Received ${translatedTexts.length} translations for '
          '${orderedRegions.length} OCR regions',
        );
      }

      final result = MangaPageTranslationResult(
        imageWidth: ocrResult.imageWidth,
        imageHeight: ocrResult.imageHeight,
        regions: [
          for (var index = 0; index < orderedRegions.length; index++)
            MangaTranslatedRegion(
              originalText: orderedRegions[index].text,
              translatedText: translatedTexts[index],
              normalizedBounds: orderedRegions[index].normalizedBounds,
              confidence: orderedRegions[index].confidence,
            ),
        ],
      );
      if (!_latestRequest.isCurrent(generation)) return null;

      _cacheResult(key, result);
      return result;
    } on Object {
      if (!_latestRequest.isCurrent(generation)) return null;
      rethrow;
    }
  }

  void _cacheResult(
    MangaPageTranslationKey key,
    MangaPageTranslationResult result,
  ) {
    _cache.put(key, result);
  }

  Future<List<String>?> _translateOnline(
    List<String> texts, {
    required String sourceLanguage,
    required String targetLanguage,
    required MangaOnlineTranslationProvider provider,
    required LatestOnlyToken generation,
  }) => _onlineTranslationService.translateTexts(
    provider: provider,
    texts: texts,
    sourceLanguage: sourceLanguage,
    targetLanguage: targetLanguage,
    isCurrent: () => _latestRequest.isCurrent(generation),
  );

  Future<List<String>?> _translateOffline(
    List<String> texts, {
    required String sourceLanguage,
    required String targetLanguage,
    required LatestOnlyToken generation,
  }) async {
    final translated = await _platform.translateTexts(
      texts: texts,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
    );
    if (!_latestRequest.isCurrent(generation)) return null;
    if (translated.length != texts.length) {
      throw FormatException(
        'Native translation returned ${translated.length} strings for '
        '${texts.length} inputs',
      );
    }
    return translated;
  }
}
