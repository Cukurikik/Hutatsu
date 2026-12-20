import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:hutatsu/core/translation/translator_chain.dart';

/// Translates plain text with Google's keyless translation endpoint.
///
/// This service accepts text only. It does not read or send image, file, or
/// page data.
class PlainTextTranslationService {
  PlainTextTranslationService({Dio? dio, TranslatorChain? chain})
      : _dio = dio ?? _createDio(),
        _chain = chain;

  /// Rantai translator owner (BE6) bila terkonfigurasi lewat dart-define
  /// URL; tanpa konfigurasi perilaku lama tidak berubah.
  factory PlainTextTranslationService.withOwnerChain({
    Dio? dio,
    bool Function()? isAllowed,
  }) {
    final chain = TranslatorChain.fromEnvironment(isAllowed: isAllowed);
    return PlainTextTranslationService(
      dio: dio,
      chain: chain.hasProviders ? chain : null,
    );
  }

  static const _endpoint =
      'https://translate.googleapis.com/translate_a/single';
  static const _timeout = Duration(seconds: 12);

  final Dio _dio;
  final TranslatorChain? _chain;

  /// Translates [text] from [sourceLanguage] into [targetLanguage].
  ///
  /// Throws a [FormatException] when the endpoint returns an empty, blocked,
  /// or unrecognised response. Dio transport failures are allowed to reach the
  /// caller so each consumer can choose how to handle them.
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    final chain = _chain;
    if (chain != null && chain.hasProviders) {
      final result = await chain.translate(
        text,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        publicContent: true,
      );
      return result.text;
    }
    final response = await _dio.get<String>(
      _endpoint,
      queryParameters: {
        'client': 'dict-chrome-ex',
        'sl': sourceLanguage,
        'tl': targetLanguage,
        'dt': 't',
        'q': text,
      },
      options: Options(
        responseType: ResponseType.plain,
        connectTimeout: _timeout,
        receiveTimeout: _timeout,
      ),
    );

    final translated = parseTranslatedBody(response.data);
    if (translated == null || translated.isEmpty) {
      throw const FormatException('Invalid translation response body');
    }
    return translated;
  }

  /// Extracts translated segments, joining them in endpoint order.
  ///
  /// Returns null for an empty, blocked, or malformed body. Kept nullable so
  /// the subtitle service can preserve its existing test-compatible parser.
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

  static Dio _createDio() =>
      NetworkClientProfile.plainTextTranslation.create();
}
