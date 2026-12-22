import 'dart:convert';

import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/core/translation/translator_chain.dart';

/// Translates plain text through the owner translator chain only.
///
/// MB7: the former keyless Google endpoint fallback is removed —
/// Google is banned totally in Hutatsu, so an unconfigured chain
/// fails honestly with [TranslatorUnavailable] instead of silently
/// egressing text to a third party the owner never approved.
/// Activation is dart-define URLs of owner-operated translators
/// (see [TranslatorChain.fromEnvironment]); no secret ships in app.
class PlainTextTranslationService {
  PlainTextTranslationService({TranslatorChain? chain}) : _chain = chain;

  factory PlainTextTranslationService.withOwnerChain({
    bool Function()? isAllowed,
  }) {
    final chain = TranslatorChain.fromEnvironment(isAllowed: isAllowed);
    return PlainTextTranslationService(
      chain: chain.hasProviders ? chain : null,
    );
  }

  /// AY20: the user's own instance from the one translation
  /// setting wins; the dart-define owner chain is the fallback
  /// when no instance is configured in settings. No third-party
  /// fallback endpoint exists (Google banned totally, MB7).
  factory PlainTextTranslationService.withTranslationSettings(
    TranslationSettings settings, {
    bool Function()? isAllowed,
  }) {
    final own = settings.buildChain(isAllowed: isAllowed);
    if (own != null) {
      return PlainTextTranslationService(chain: own);
    }
    return PlainTextTranslationService.withOwnerChain(
        isAllowed: isAllowed);
  }

  final TranslatorChain? _chain;

  bool get isConfigured => _chain?.hasProviders ?? false;

  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    final chain = _chain;
    if (chain == null || !chain.hasProviders) {
      throw const TranslatorUnavailable([]);
    }
    final result = await chain.translate(
      text,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      publicContent: true,
    );
    return result.text;
  }

  /// Parser kept for subtitle compatibility: extracts translated
  /// segments from a legacy nested-list body, joining in order.
  /// Pure parsing only — this service performs no network call
  /// outside the owner chain.
  static String? parseTranslatedBody(String? body) {
    final raw = body?.trim();
    if (raw == null || raw.isEmpty || raw.startsWith('<')) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! List || data.isEmpty || data[0] is! List) return null;
      return (data[0] as List)
          .map(
            (segment) => (segment is List && segment.isNotEmpty)
                ? (segment[0]?.toString() ?? '')
                : '',
          )
          .join();
    } catch (_) {
      return null;
    }
  }
}
