import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../network/bounded_stream.dart';
import '../network/network_client.dart';
import 'echo_declarative_lyrics.dart';

/// LRCLIB synced-lyrics source for Echo, downstream of the
/// declarative lyrics seam.
///
/// This is a fetch seam only: it asks the official LRCLIB API
/// for synced lyrics, validates the record against the track
/// (title, artist, duration within two seconds), and hands the
/// LRC text to the same strict parser every other candidate
/// goes through. Plain (untimed) lyrics are never presented as
/// synced, missing lyrics stay honestly missing, and nothing
/// here invents or retimes a line.
///
/// Privacy is fail-closed and checked before any cache read or
/// network request: an unloaded identity, a Kids profile, or
/// incognito blocks the fetch entirely, and an explicit — or
/// unknown-explicit — track blocks it while the 18+ gate is
/// closed. Title and artist only ever leave the device inside
/// the LRCLIB query itself; they are never logged, and result
/// objects never carry them.
const String echoLrclibHost = 'lrclib.net';
const int echoLrclibMaxResponseBytes = 512 * 1024;
const int echoLrclibMaxSearchRecords = 20;
const Duration echoLrclibDefaultTimeout = Duration(seconds: 15);

/// One raw HTTP response as the transport saw it. Header names
/// are lower-cased; the body is the (already size-capped) bytes.
class EchoLrclibRawResponse {
  EchoLrclibRawResponse({
    required this.statusCode,
    required Map<String, String> headers,
    required this.bodyBytes,
  }) : headers = {
         for (final e in headers.entries) e.key.toLowerCase(): e.value,
       };

  final int statusCode;
  final Map<String, String> headers;
  final List<int> bodyBytes;
}

/// Injectable transport so tests run on fixtures, never the
/// network. Implementations must not follow redirects: a 3xx
/// is surfaced to the caller and refused there.
typedef EchoLrclibTransport =
    Future<EchoLrclibRawResponse> Function(Uri uri, CancelToken cancelToken);

/// What to look up. [trackExplicit] is nullable on purpose:
/// null means unknown, and unknown is treated as explicit
/// under a closed 18+ gate (fail-closed, same as the lyric
/// view).
class EchoLrclibRequest {
  const EchoLrclibRequest({
    required this.title,
    required this.artist,
    this.album,
    this.durationMs,
    this.trackExplicit,
  });

  final String title;
  final String artist;
  final String? album;
  final int? durationMs;
  final bool? trackExplicit;
}

enum EchoLrclibStatus {
  found,
  blocked,
  notFound,
  rateLimited,
  invalidRequest,
  failed,
}

enum EchoLrclibFailure {
  network,
  timeout,
  httpStatus,
  redirect,
  tooLarge,
  malformed,
}

/// Fetch outcome. Carries no title, artist, or lyric text in
/// its diagnostics — only the validated candidate on success.
class EchoLrclibResult {
  const EchoLrclibResult._(
    this.status, {
    this.candidate,
    this.blockReason,
    this.retryAfter,
    this.failure,
  });

  final EchoLrclibStatus status;
  final EchoLyricsCandidate? candidate;
  final EchoLyricsBlockReason? blockReason;

  /// Server-provided (or defaulted) cooldown on a 429.
  final Duration? retryAfter;
  final EchoLrclibFailure? failure;

  bool get isFound => status == EchoLrclibStatus.found;

  @override
  String toString() =>
      'EchoLrclibResult($status'
      '${failure == null ? '' : ', $failure'}'
      '${blockReason == null ? '' : ', $blockReason'})';
}

bool _hasUnsafeChars(String value) {
  for (final rune in value.runes) {
    if (rune < 0x20 || (rune >= 0x7f && rune <= 0x9f)) return true;
    if (rune >= 0xd800 && rune <= 0xdfff) return true;
    if (rune == 0x061c ||
        rune == 0x200e ||
        rune == 0x200f ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2066 && rune <= 0x2069) ||
        rune == 0xfeff) {
      return true;
    }
  }
  return false;
}

String? _cleanField(String? raw, {required bool requiredField}) {
  if (raw == null) return requiredField ? null : '';
  final value = raw.trim();
  if (value.isEmpty) return requiredField ? null : '';
  if (value.length > 300 || _hasUnsafeChars(value)) return null;
  return value;
}

final RegExp _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final RegExp _featTail = RegExp(
  r'\s+(feat\.?|ft\.?|featuring)\s+.*$',
  caseSensitive: false,
);

/// Case/punctuation-insensitive comparison form. A trailing
/// "feat. …" credit is dropped on both sides; version markers
/// (live, remix, …) are deliberately kept, so a different
/// recording does not match by accident.
String _normalizeName(String value) {
  final withoutFeat = value.trim().replaceFirst(_featTail, '');
  return withoutFeat
      .toLowerCase()
      .replaceAll(_nonWord, ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
}

class EchoLrclibLyricsSource {
  EchoLrclibLyricsSource({
    EchoLrclibTransport? transport,
    DateTime Function()? clock,
    this.timeout = echoLrclibDefaultTimeout,
    this.cacheCapacity = 32,
  }) : _transport = transport ?? _dioTransport,
       _clock = clock ?? DateTime.now;

  final EchoLrclibTransport _transport;
  final DateTime Function() _clock;

  /// Total deadline per HTTP request, enforced by cancelling
  /// the transport, not just by abandoning its future.
  final Duration timeout;

  /// In-memory only, bounded, and never read or written while
  /// the gate is closed. Nothing is persisted: lyrics fetched
  /// for one profile must not outlive it on disk.
  final int cacheCapacity;

  final LinkedHashMap<String, EchoLyricsCandidate> _cache =
      LinkedHashMap<String, EchoLyricsCandidate>();
  final Map<String, Future<EchoLrclibResult>> _inflight = {};
  DateTime? _rateLimitedUntil;
  Duration? _rateLimitCooldown;

  /// Drops every cached candidate. Callers should invoke this
  /// on profile switch and when incognito turns on.
  void clearCache() => _cache.clear();

  String? _cacheScope;

  /// Binds the cache to one profile/incognito scope. A scope
  /// change drops every cached candidate, so lyrics fetched
  /// under one profile can never be served to another — even
  /// when the screen that fetched them has closed and a new
  /// one opens under the new profile.
  void bindScope(String scope) {
    if (_cacheScope != null && _cacheScope != scope) clearCache();
    _cacheScope = scope;
  }

  EchoLyricsBlockReason? _gateBlock(
    EchoLyricsGateContext gate,
    EchoLrclibRequest request,
  ) {
    if (!gate.identityLoaded) {
      return EchoLyricsBlockReason.identityNotLoaded;
    }
    if (gate.isKids) return EchoLyricsBlockReason.kidsProfile;
    if (gate.incognito) return EchoLyricsBlockReason.incognito;
    // Unknown explicit (null) counts as explicit here.
    if (request.trackExplicit != false && !gate.adultContentEnabled) {
      return EchoLyricsBlockReason.explicitTrack;
    }
    return null;
  }

  Future<EchoLrclibResult> fetch({
    required EchoLyricsGateContext gate,
    required EchoLrclibRequest request,
  }) async {
    final block = _gateBlock(gate, request);
    if (block != null) {
      return EchoLrclibResult._(
        EchoLrclibStatus.blocked,
        blockReason: block,
      );
    }
    final title = _cleanField(request.title, requiredField: true);
    final artist = _cleanField(request.artist, requiredField: true);
    final album = _cleanField(request.album, requiredField: false);
    final durationMs = request.durationMs;
    // A dirty album tag only drops the album hint; it must
    // not block lyrics for an otherwise valid track.
    if (title == null ||
        artist == null ||
        (durationMs != null &&
            (durationMs <= 0 || durationMs > echoLyricsMaxStartMs))) {
      return const EchoLrclibResult._(EchoLrclibStatus.invalidRequest);
    }
    final clean = EchoLrclibRequest(
      title: title,
      artist: artist,
      album: album == null || album.isEmpty ? null : album,
      durationMs: durationMs,
      trackExplicit: request.trackExplicit,
    );
    final key = [
      _normalizeName(title),
      _normalizeName(artist),
      _normalizeName(album ?? ''),
      durationMs == null ? '' : '${durationMs ~/ 1000}',
      '${request.trackExplicit}',
    ].join('|');
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached; // refresh LRU position
      return EchoLrclibResult._(EchoLrclibStatus.found, candidate: cached);
    }
    final until = _rateLimitedUntil;
    if (until != null && _clock().isBefore(until)) {
      return EchoLrclibResult._(
        EchoLrclibStatus.rateLimited,
        retryAfter: _rateLimitCooldown,
      );
    }
    final pending = _inflight[key];
    if (pending != null) return pending;
    final future = _fetchNetwork(clean, key);
    _inflight[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inflight[key], future)) _inflight.remove(key);
    }
  }

  /// Fetch plus the declarative resolution, so the candidate
  /// still passes the resolver's gate/language/duration rules
  /// before any UI sees it. The raw [EchoLrclibResult] rides
  /// along so callers can tell "rate limited" from "no lyrics".
  Future<(EchoLrclibResult, EchoLyricsResolution)> fetchResolution({
    required EchoLyricsGateContext gate,
    required EchoLrclibRequest request,
    String? requestedLanguage,
  }) async {
    final result = await fetch(gate: gate, request: request);
    if (result.status == EchoLrclibStatus.blocked) {
      return (
        result,
        EchoLyricsResolution(blockReason: result.blockReason),
      );
    }
    final candidate = result.candidate;
    if (candidate == null) return (result, const EchoLyricsResolution());
    return (
      result,
      resolveEchoLyricsCandidates(
        gate: gate,
        trackExplicit: request.trackExplicit ?? true,
        candidates: [candidate],
        trackDurationMs: request.durationMs,
        requestedLanguage: requestedLanguage,
      ),
    );
  }

  Future<EchoLrclibResult> _fetchNetwork(
    EchoLrclibRequest request,
    String cacheKey,
  ) async {
    EchoLrclibResult result;
    if (request.durationMs != null) {
      result = await _fetchGet(request);
      // Exact lookup missed (404) or returned a record that is
      // not this recording / has no synced lyrics: one search
      // fallback, never a retry loop.
      if (result.status == EchoLrclibStatus.notFound) {
        result = await _fetchSearch(request);
      }
    } else {
      result = await _fetchSearch(request);
    }
    final candidate = result.candidate;
    if (result.isFound && candidate != null && cacheCapacity > 0) {
      _cache[cacheKey] = candidate;
      while (_cache.length > cacheCapacity) {
        _cache.remove(_cache.keys.first);
      }
    }
    return result;
  }

  Uri _uri(String path, EchoLrclibRequest request, {bool withDuration = false}) {
    return Uri.https(echoLrclibHost, path, {
      'track_name': request.title,
      'artist_name': request.artist,
      if (request.album != null) 'album_name': request.album!,
      if (withDuration && request.durationMs != null)
        'duration': '${(request.durationMs! / 1000).round()}',
    });
  }

  Future<EchoLrclibResult> _fetchGet(EchoLrclibRequest request) async {
    final (failure, decoded) = await _requestJson(
      _uri('/api/get', request, withDuration: true),
    );
    if (failure != null) return failure;
    if (decoded is! Map<String, dynamic>) {
      return const EchoLrclibResult._(
        EchoLrclibStatus.failed,
        failure: EchoLrclibFailure.malformed,
      );
    }
    final candidate = _candidateFromRecord(decoded, request);
    if (candidate == null) {
      return const EchoLrclibResult._(EchoLrclibStatus.notFound);
    }
    return EchoLrclibResult._(EchoLrclibStatus.found, candidate: candidate);
  }

  Future<EchoLrclibResult> _fetchSearch(EchoLrclibRequest request) async {
    final (failure, decoded) = await _requestJson(
      _uri('/api/search', request),
    );
    if (failure != null) return failure;
    if (decoded is! List) {
      return const EchoLrclibResult._(
        EchoLrclibStatus.failed,
        failure: EchoLrclibFailure.malformed,
      );
    }
    for (final entry in decoded.take(echoLrclibMaxSearchRecords)) {
      if (entry is! Map<String, dynamic>) continue;
      final candidate = _candidateFromRecord(entry, request);
      if (candidate != null) {
        return EchoLrclibResult._(
          EchoLrclibStatus.found,
          candidate: candidate,
        );
      }
    }
    return const EchoLrclibResult._(EchoLrclibStatus.notFound);
  }

  /// Validates one LRCLIB record against the track. Any doubt
  /// — wrong artist, wrong title, duration off by more than
  /// two seconds, instrumental, plain-only lyrics, or LRC the
  /// strict parser refuses — means no candidate, never a
  /// best-effort guess.
  EchoLyricsCandidate? _candidateFromRecord(
    Map<String, dynamic> record,
    EchoLrclibRequest request,
  ) {
    if (record['instrumental'] == true) return null;
    final trackName = record['trackName'];
    final artistName = record['artistName'];
    if (trackName is! String || artistName is! String) return null;
    if (_normalizeName(trackName) != _normalizeName(request.title)) {
      return null;
    }
    if (_normalizeName(artistName) != _normalizeName(request.artist)) {
      return null;
    }
    final duration = record['duration'];
    if (duration is! num || !duration.isFinite || duration <= 0) {
      return null;
    }
    final declaredMs = (duration * 1000).round();
    if (declaredMs > echoLyricsMaxStartMs) return null;
    final trackMs = request.durationMs;
    if (trackMs != null &&
        (declaredMs - trackMs).abs() > echoLyricsDurationToleranceMs) {
      return null;
    }
    final synced = record['syncedLyrics'];
    if (synced is! String || synced.trim().isEmpty) return null;
    return EchoLyricsCandidate.externalSource(
      pluginId: 'lrclib',
      lrc: synced,
      priority: echoLyricsBuiltinPriority,
      // LRCLIB carries no explicit flag; inherit the track's,
      // with unknown staying explicit (fail-closed).
      isExplicit: request.trackExplicit ?? true,
      declaredDurationMs: declaredMs,
      trackDurationMs: trackMs ?? declaredMs,
    );
  }

  /// One bounded request. Returns (failureResult, null) or
  /// (null, decodedJson); a 404 is reported as notFound so the
  /// caller may fall back to search exactly once.
  Future<(EchoLrclibResult?, Object?)> _requestJson(Uri uri) async {
    // The URI is built here from a fixed host and path; refuse
    // anything else defensively so no credential-bearing or
    // off-host URL can ever be requested.
    if (uri.scheme != 'https' ||
        uri.host != echoLrclibHost ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return (
        const EchoLrclibResult._(
          EchoLrclibStatus.failed,
          failure: EchoLrclibFailure.malformed,
        ),
        null,
      );
    }
    final cancelToken = CancelToken();
    EchoLrclibRawResponse response;
    try {
      response = await _transport(uri, cancelToken).timeout(
        timeout,
        onTimeout: () {
          cancelToken.cancel('lrclib-timeout');
          throw TimeoutException('lrclib', timeout);
        },
      );
    } on TimeoutException {
      return (_failed(EchoLrclibFailure.timeout), null);
    } on BoundedStreamException catch (e) {
      return (
        _failed(
          e.failure == BoundedStreamFailure.tooLarge
              ? EchoLrclibFailure.tooLarge
              : EchoLrclibFailure.timeout,
        ),
        null,
      );
    } catch (_) {
      // Transport errors (DNS, TLS, socket, Dio) collapse to a
      // bare network failure: no message, no URL, no metadata.
      return (_failed(EchoLrclibFailure.network), null);
    }
    final status = response.statusCode;
    if (status == 429) {
      final cooldown = _parseRetryAfter(response.headers['retry-after']);
      _rateLimitCooldown = cooldown;
      _rateLimitedUntil = _clock().add(cooldown);
      return (
        EchoLrclibResult._(
          EchoLrclibStatus.rateLimited,
          retryAfter: cooldown,
        ),
        null,
      );
    }
    if (status >= 300 && status < 400) {
      return (_failed(EchoLrclibFailure.redirect), null);
    }
    if (status == 404) {
      return (const EchoLrclibResult._(EchoLrclibStatus.notFound), null);
    }
    if (status != 200) {
      return (_failed(EchoLrclibFailure.httpStatus), null);
    }
    if (response.bodyBytes.length > echoLrclibMaxResponseBytes) {
      return (_failed(EchoLrclibFailure.tooLarge), null);
    }
    final contentType = response.headers['content-type'];
    if (contentType != null &&
        !contentType.toLowerCase().contains('json')) {
      return (_failed(EchoLrclibFailure.malformed), null);
    }
    try {
      return (null, jsonDecode(utf8.decode(response.bodyBytes)));
    } catch (_) {
      return (_failed(EchoLrclibFailure.malformed), null);
    }
  }

  EchoLrclibResult _failed(EchoLrclibFailure failure) =>
      EchoLrclibResult._(EchoLrclibStatus.failed, failure: failure);

  Duration _parseRetryAfter(String? raw) {
    final seconds = raw == null ? null : int.tryParse(raw.trim());
    if (seconds == null || seconds <= 0) {
      return const Duration(seconds: 60);
    }
    return Duration(seconds: seconds > 3600 ? 3600 : seconds);
  }

  /// Production transport: official host only (the caller
  /// builds the URI), redirects surfaced instead of followed,
  /// non-200 bodies abandoned unread, 200 bodies read through
  /// the bounded stream reader so an oversize or slow-drip
  /// response is cut off at the cap/deadline.
  static Future<EchoLrclibRawResponse> _dioTransport(
    Uri uri,
    CancelToken cancelToken,
  ) async {
    final dio = NetworkClientProfile.lrclibLyrics.create();
    final response = await dio.getUri<ResponseBody>(
      uri,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        followRedirects: false,
        validateStatus: (_) => true,
        headers: const {'Accept': 'application/json'},
      ),
    );
    final status = response.statusCode ?? 0;
    final headers = <String, String>{
      for (final e in response.headers.map.entries)
        e.key.toLowerCase(): e.value.join(','),
    };
    if (status != 200) {
      await cancelStream(response.data?.stream);
      return EchoLrclibRawResponse(
        statusCode: status,
        headers: headers,
        bodyBytes: const [],
      );
    }
    final bytes = await readStreamBounded(
      response.data!.stream,
      maxBytes: echoLrclibMaxResponseBytes,
      deadline: DateTime.now().add(echoLrclibDefaultTimeout),
      onAbandon: () => cancelToken.cancel('lrclib-bounded'),
    );
    return EchoLrclibRawResponse(
      statusCode: status,
      headers: headers,
      bodyBytes: bytes,
    );
  }
}
