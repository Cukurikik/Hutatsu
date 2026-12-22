import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart'
    show aniyomiBaseUrlUsable, normalizeAniyomiBaseUrl;
import 'package:hutatsu/core/types/id_url_types.dart';
/// A single source entry as returned by the native `listSources` bridge call.
///
/// Field names match the JSON keys emitted by `MihonBridge.sourcesJson()`:
/// `id`, `name`, `lang`, `nsfw`, `pkg`, `baseUrl`, `headers`, `version`,
/// `versionCode` — the same 9 keys `AniyomiBridge.sourcesJson()` emits for
/// the anime path (verified against the Kotlin; no key added, dropped, or
/// renamed).
class MihonSourceInfo {
  const MihonSourceInfo({
    required this.id,
    required this.name,
    required this.lang,
    required this.baseUrl,
    required this.pkg,
    required this.nsfw,
    this.headers = const {},
    this.version = '',
    this.versionCode = 0,
  }) : assert(versionCode >= 0, 'versionCode is 0 when unknown, never negative');

  /// Numeric source id matching `Source.id` on the native side.
  final EntityNumericId id;
  final String name;
  final String lang;

  /// The source's base URL; empty string for non-HTTP sources.
  final BaseUrl baseUrl;

  /// False for non-HTTP/user-configured sources: kept, labelled
  /// not-usable-by-default, never used as Referer/fallback URL.
  /// Siklus72 RB2 parity with AniyomiSourceInfo (same bridge JSON,
  /// same one-definition normalisation).
  bool get hasUsableBaseUrl => aniyomiBaseUrlUsable(baseUrl);

  /// Package name of the owning extension APK.
  final String pkg;

  /// Extension versionName from the APK manifest (e.g. "1.4.21"). Display only.
  final String version;

  /// Extension versionCode from the APK manifest. Update comparisons use this.
  final int versionCode;

  /// Whether the extension is flagged as not-safe-for-work.
  final bool nsfw;

  /// Default HTTP headers for this source (e.g. Referer, User-Agent).
  ///
  /// Required by some image hosts to serve covers without 403 errors.
  /// Empty map for non-HTTP sources or sources that don't set custom headers.
  final Map<String, String> headers;

  /// Deserialises one element of the JSON array produced by the native bridge.
  factory MihonSourceInfo.fromJson(Map<String, dynamic> json) {
    // Pattern matching splits each field into a present value versus
    // the missing/null lookup result, which keeps the old fallback.
    // A wrong-typed value still goes through the original cast, so
    // it throws the same TypeError as the pre-pattern parser instead
    // of silently falling back. A whole-map pattern cannot be used
    // here: a missing key makes a map pattern not match at all,
    // while the bridge legitimately omits optional keys.
    return MihonSourceInfo(
      id: EntityNumericId(switch (json['id']) {
        num value => value.toInt(),
        final other => (other as num).toInt(),
      }),
      name: switch (json['name']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      lang: switch (json['lang']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      baseUrl: normalizeAniyomiBaseUrl(switch (json['baseUrl']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      }),
      pkg: switch (json['pkg']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      version: switch (json['version']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      versionCode: switch (json['versionCode']) {
        num value => value.toInt(),
        null => 0,
        final other => (other as num?)?.toInt() ?? 0,
      },
      // Native side serialises a Kotlin Boolean to JSON true/false.
      nsfw: switch (json['nsfw']) {
        bool value => value,
        null => false,
        final other => (other as bool?) ?? false,
      },
      // Native side serialises source-level OkHttp headers as a JSON object.
      headers: switch (json['headers']) {
        Map<dynamic, dynamic> value =>
          value.map((k, v) => MapEntry(k.toString(), v.toString())),
        null => const <String, String>{},
        final other => (other as Map?)?.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            ) ??
            const <String, String>{},
      },
    );
  }
}
