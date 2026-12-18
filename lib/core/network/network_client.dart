import 'package:dio/dio.dart';

/// Named network-client profiles: the single construction point for every
/// [Dio] in `lib/`.
///
/// Each profile reproduces the effective [BaseOptions] of the ad-hoc `Dio(...)`
/// it replaced — connect/receive/send timeout, response type, User-Agent and
/// status validation are preserved exactly, per site. Profiles deliberately
/// add NO interceptors, headers, retry or timeout that the original site did
/// not have: the shared provider client still gets its TMDB/AniList/Simkl
/// interceptors in the injector (where those policies are registered), and
/// per-request `Options` at call sites are untouched.
///
/// [unbounded] is the old bare `Dio()`: no timeouts and no headers at the
/// client level. Its sites either bound each request themselves or download
/// large payloads (APK, voice model, shaders) where a client-level receive
/// timeout would change behaviour.
enum NetworkClientProfile {
  /// Shared provider/metadata client registered as `sl<Dio>` in the injector.
  /// Interceptors are added by the injector, not here.
  sharedProvider(
    connectTimeout: Duration(seconds: 8),
    receiveTimeout: Duration(seconds: 8),
    userAgent: 'Mozilla/5.0 (WATCH_APP) Chrome/120.0',
  ),

  /// Bare `Dio()` defaults: no client-level timeout, header or interceptor.
  unbounded(),

  /// KLIPY GIF search (auth header is per-request).
  klipySearch(
    connectTimeout: Duration(seconds: 8),
    receiveTimeout: Duration(seconds: 8),
  ),

  /// Filler-episode lookup (Tenrai).
  filler(
    connectTimeout: Duration(seconds: 10),
    receiveTimeout: Duration(seconds: 10),
  ),

  /// Subtitle download tiers (Stremio OpenSubtitles / SubDL).
  subtitleDownload(
    connectTimeout: Duration(seconds: 12),
    receiveTimeout: Duration(seconds: 12),
  ),

  /// OpenSubtitles search/download (API key + UA are per-request).
  subtitleSearch(
    connectTimeout: Duration(seconds: 12),
    receiveTimeout: Duration(seconds: 20),
  ),

  /// Plain-text translation endpoint (response parsed as text).
  plainTextTranslation(
    connectTimeout: Duration(seconds: 12),
    receiveTimeout: Duration(seconds: 12),
    responseType: ResponseType.plain,
  ),

  /// Manga online translation (Gemini/Groq): long receive for generation.
  mangaTranslation(
    connectTimeout: Duration(seconds: 12),
    receiveTimeout: Duration(seconds: 30),
    sendTimeout: Duration(seconds: 12),
    responseType: ResponseType.json,
  ),

  /// Provider soft-subtitle fetch for skew materialisation. Source headers
  /// are merged over the profile User-Agent, as before.
  subtitleSkew(
    connectTimeout: Duration(seconds: 15),
    receiveTimeout: Duration(seconds: 20),
    responseType: ResponseType.plain,
    userAgent: _desktopUserAgent,
  ),

  /// Background episode download service.
  episodeDownload(
    connectTimeout: Duration(seconds: 20),
    receiveTimeout: Duration(seconds: 60),
    userAgent: 'Mozilla/5.0 (Zangetsu) Chrome/120.0',
  ),

  /// Chapter page-image download.
  chapterDownload(
    connectTimeout: Duration(seconds: 20),
    receiveTimeout: Duration(seconds: 60),
  ),

  /// Long single fetches: download-manager transfers, subtitle fonts.
  longFetch(
    connectTimeout: Duration(seconds: 20),
    receiveTimeout: Duration(seconds: 30),
  ),

  /// Native-player subtitle fetch through Dart (CDN hosts 403 bare clients).
  /// Source headers are merged over the profile User-Agent, as before.
  cdnSubtitleFetch(
    connectTimeout: Duration(seconds: 20),
    receiveTimeout: Duration(seconds: 30),
    responseType: ResponseType.plain,
    userAgent: _desktopUserAgent,
  ),

  /// HLS playlist text probe. Source headers merge over the User-Agent.
  cdnText(
    connectTimeout: Duration(seconds: 12),
    receiveTimeout: Duration(seconds: 15),
    responseType: ResponseType.plain,
    userAgent: _desktopUserAgent,
  ),

  /// Subtitle timing text fetch: 4xx bodies are inspected, not thrown.
  cdnTextLenient(
    connectTimeout: Duration(seconds: 12),
    receiveTimeout: Duration(seconds: 15),
    responseType: ResponseType.plain,
    userAgent: _desktopUserAgent,
    validateStatus: _below500,
  ),

  /// Ranged media byte probe: redirects are inspected, not thrown.
  cdnBytes(
    connectTimeout: Duration(seconds: 12),
    receiveTimeout: Duration(seconds: 15),
    responseType: ResponseType.bytes,
    userAgent: _desktopUserAgent,
    validateStatus: _successOrRedirect,
  ),

  /// Suggested-repository health check (ronde 48): one index/manifest
  /// fetch whose status is inspected, never thrown, so 403/404/429
  /// classify instead of erroring. Bytes, because an Aniyomi/Mihon
  /// index.pb is binary and JSON shape checks decode explicitly.
  suggestedRepoHealth(
    connectTimeout: Duration(seconds: 8),
    receiveTimeout: Duration(seconds: 10),
    responseType: ResponseType.bytes,
    userAgent: _desktopUserAgent,
    validateStatus: _anyStatus,
  ),

  /// LRCLIB synced-lyrics lookup for Echo: streamed so the
  /// caller can cap the body, any status inspected (404/429
  /// classify instead of throwing), app-identifying
  /// User-Agent as the LRCLIB API asks. Redirects are refused
  /// per-request by the caller, not followed.
  lrclibLyrics(
    connectTimeout: Duration(seconds: 8),
    receiveTimeout: Duration(seconds: 10),
    responseType: ResponseType.stream,
    userAgent: 'Hutatsu (https://github.com/Cukurikik/Hutatsu)',
    validateStatus: _anyStatus,
  );

  const NetworkClientProfile({
    this.connectTimeout,
    this.receiveTimeout,
    this.sendTimeout,
    this.responseType,
    this.userAgent,
    this.validateStatus,
  });

  static const String _desktopUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/122.0.0.0 Safari/537.36';

  static bool _below500(int? status) => status != null && status < 500;

  static bool _anyStatus(int? status) => status != null;

  static bool _successOrRedirect(int? status) =>
      status != null && status >= 200 && status < 400;

  final Duration? connectTimeout;
  final Duration? receiveTimeout;
  final Duration? sendTimeout;
  final ResponseType? responseType;
  final String? userAgent;
  final ValidateStatus? validateStatus;

  /// Builds a fresh client for this profile. [extraHeaders] are merged over
  /// the profile User-Agent (a source header of the same name still wins),
  /// matching the spread order of the ad-hoc constructions this replaced.
  /// No interceptors are added beyond Dio's own default.
  Dio create({Map<String, String>? extraHeaders}) {
    final ua = userAgent;
    return Dio(
      BaseOptions(
        connectTimeout: connectTimeout,
        receiveTimeout: receiveTimeout,
        sendTimeout: sendTimeout,
        responseType: responseType,
        validateStatus: validateStatus,
        headers: ua == null && extraHeaders == null
            ? null
            : {'User-Agent': ?ua, ...?extraHeaders},
      ),
    );
  }
}

/// True when [error] is a Dio cancellation. Owners that cancel a superseded
/// request use this (or `CancelToken.isCancelled`) so a cancel never surfaces
/// as a user-visible failure.
bool isNetworkCancel(Object error) =>
    error is DioException && error.type == DioExceptionType.cancel;
