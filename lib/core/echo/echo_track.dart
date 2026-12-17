import 'dart:convert';

import '../network/public_https_url.dart';

/// One playable track as mapped from an Echo extension's
/// search feed (ronde 59). [trackJson] is the extension's own
/// track object, kept opaque and handed back verbatim for
/// `loadTrack` — ids and extras belong to the extension, the
/// host never invents them. Stream URLs are never stored
/// here: they are resolved fresh at play time and may expire.
class EchoTrack {
  const EchoTrack({
    required this.extensionKey,
    required this.id,
    required this.title,
    required this.trackJson,
    this.artists = const [],
    this.album,
    this.durationMs,
    this.coverUrl,
    this.isExplicit = false,
    this.explicitUnknown = false,
    this.fromCatalog = false,
  });

  /// `<repoTag>@<extensionId>` of the owning extension.
  final String extensionKey;
  final String id;
  final String title;
  final List<String> artists;
  final String? album;
  final int? durationMs;
  final String? coverUrl;
  final bool isExplicit;

  /// The bridge sent no explicit flag for this track. Unknown
  /// is not clean: it fails closed for Kids (ronde 78).
  final bool explicitUnknown;

  /// Found through catalog/radio rather than search. Catalog
  /// playback re-checks the catalog gate (identity loaded,
  /// not guest) at resolve time, not only at browse time.
  final bool fromCatalog;

  /// Opaque extension track payload (JSON-shaped map).
  final Map<String, dynamic> trackJson;

  String get artistLine => artists.join(', ');

  EchoTrack withExplicit(bool explicit) => EchoTrack(
    extensionKey: extensionKey,
    id: id,
    title: title,
    artists: artists,
    album: album,
    durationMs: durationMs,
    coverUrl: coverUrl,
    isExplicit: explicit,
    explicitUnknown: explicit ? false : explicitUnknown,
    fromCatalog: fromCatalog,
    trackJson: trackJson,
  );
}

/// A resolved, validated audio stream ready for the player.
class EchoStream {
  const EchoStream({
    required this.url,
    this.headers = const {},
    this.isHls = false,
    this.isLive = false,
  });

  final String url;
  final Map<String, String> headers;
  final bool isHls;
  final bool isLive;
}

const int echoMaxTracks = 100;

/// Opaque payload cap shared by tracks and catalog entities:
/// 64 KiB of JSON, in memory only, never persisted or logged.
const int echoMaxPayloadBytes = 64 * 1024;

/// Returns the payload unchanged when it is JSON-shaped
/// within depth/breadth bounds, or null when it is not.
/// Nothing is truncated to fit: a silently shortened payload
/// is a different payload than the extension issued.
Object? _sanitizePayload(Object? value, int depth) {
  if (depth > 8) return null;
  return switch (value) {
    null || bool() || num() || String() => value,
    List() =>
      value.length > 256
          ? null
          : [
              for (final item in value) _sanitizePayload(item, depth + 1),
            ],
    Map() =>
      value.length > 256 || value.keys.any((k) => k is! String)
          ? null
          : {
              for (final e in value.entries)
                e.key as String: _sanitizePayload(e.value, depth + 1),
            },
    _ => null,
  };
}

/// Validates and binds one opaque extension payload to [id]
/// and its explicit label ([explicit] true = explicit,
/// false = clean, null = unknown): the payload must be a map
/// whose own id equals [id] when it carries one, whose
/// explicit flag never contradicts a clean/unknown label,
/// and whose JSON form fits [echoMaxPayloadBytes]. Returns
/// the deep-sanitised payload, or null to drop the entry —
/// a mismatched payload is never repaired or relabelled.
Map<String, dynamic>? bindEchoPayload(
  Object? raw, {
  required String id,
  required bool? explicit,
}) {
  if (raw is! Map) return null;
  final payloadId = raw['id'];
  if (payloadId != null && '$payloadId' != id) return null;
  if (raw['isExplicit'] == true && explicit != true) return null;
  // Cap the payload as issued, before any sanitising.
  try {
    if (utf8.encode(jsonEncode(raw)).length > echoMaxPayloadBytes) {
      return null;
    }
  } catch (_) {
    return null;
  }
  final sanitized = _sanitizePayload(raw, 0);
  if (sanitized is! Map<String, dynamic>) return null;
  final String encoded;
  try {
    encoded = jsonEncode(sanitized);
  } catch (_) {
    return null;
  }
  if (utf8.encode(encoded).length > echoMaxPayloadBytes) return null;
  return sanitized;
}
const int echoMaxStreams = 8;
const int echoMaxHeaders = 16;

String _cap(Object? raw, int max) {
  final s = raw is String ? raw.trim() : '';
  return s.length > max ? s.substring(0, max) : s;
}

/// Maps the native bridge's search payload (a list of track
/// maps) into validated tracks. Invalid entries are dropped
/// per entry; duplicates by id keep the first; the result is
/// capped. A track whose type is video is dropped — this
/// surface is music, and video-typed entries are how anime/
/// IPTV extensions leak into a music feed.
List<EchoTrack> mapEchoTracks(
  Object? raw, {
  required String extensionKey,
  int maxTracks = echoMaxTracks,

  /// Explicit state inherited from the container (explicit
  /// album, explicit radio seed): every track under it is
  /// explicit, whatever its own flag says.
  bool inheritedExplicit = false,
  bool fromCatalog = false,
}) {
  if (raw is! List) return const [];
  final out = <EchoTrack>[];
  final seen = <String>{};
  for (final entry in raw) {
    if (out.length >= maxTracks) break;
    if (entry is! Map) continue;
    final id = _cap(entry['id'], 512);
    final title = _cap(entry['title'], 300);
    if (id.isEmpty || title.isEmpty) continue;
    final type = _cap(entry['type'], 32);
    if (type == 'Video' || type == 'HorizontalVideo') continue;
    if (!seen.add(id)) continue;
    final rawArtists = entry['artists'];
    final artists = <String>[
      if (rawArtists is List)
        for (final a in rawArtists)
          if (_cap(a, 200).isNotEmpty) _cap(a, 200),
    ].take(8).toList();
    final duration = entry['durationMs'];
    final coverRaw = _cap(entry['coverUrl'], 2048);
    final coverUri = Uri.tryParse(coverRaw);
    // Explicit is three-valued: a missing flag is unknown,
    // not clean. Inheritance (explicit album / radio seed)
    // and a self-flagging payload both win over a clean
    // label; a payload bound to another id drops the track.
    final rawExplicit = entry['isExplicit'];
    final payloadRaw = entry['track'] ?? entry['payload'];
    final payloadExplicit =
        payloadRaw is Map && payloadRaw['isExplicit'] == true;
    final explicit =
        inheritedExplicit || rawExplicit == true || payloadExplicit;
    final trackJson = bindEchoPayload(
      payloadRaw,
      id: id,
      explicit: explicit ? true : (rawExplicit == false ? false : null),
    );
    if (trackJson == null) continue;
    out.add(
      EchoTrack(
        extensionKey: extensionKey,
        id: id,
        title: title,
        artists: artists,
        album: _cap(entry['album'], 300).isEmpty
            ? null
            : _cap(entry['album'], 300),
        durationMs:
            duration is num &&
                duration > 0 &&
                duration.isFinite &&
                duration <= 7 * 24 * 60 * 60 * 1000
            ? duration.toInt()
            : null,
        coverUrl: coverUri != null && isPublicHttpsUrl(coverUri)
            ? coverRaw
            : null,
        isExplicit: explicit,
        explicitUnknown: !explicit && rawExplicit is! bool,
        fromCatalog: fromCatalog,
        trackJson: trackJson,
      ),
    );
  }
  return out;
}

bool _headerSafe(String name, String value) {
  if (name.isEmpty || name.length > 128 || value.length > 2048) {
    return false;
  }
  // Token characters only for the name; no CR/LF anywhere, so
  // a hostile extension cannot smuggle extra headers or a
  // second request line into the player's HTTP stack.
  if (!RegExp(r"^[A-Za-z0-9!#$%&'*+\-.^_`|~]+$").hasMatch(name)) {
    return false;
  }
  return !value.contains('\r') && !value.contains('\n');
}

/// Maps the bridge's resolved-stream payload into validated
/// streams: public-https only (http, private/LAN, magnet and
/// file URLs are dropped per entry), Progressive/HLS only
/// (DASH, Raw byte streams and Widevine are refused honestly
/// by the bridge and re-checked here), headers capped and
/// CRLF-safe, duplicates removed.
List<EchoStream> mapEchoStreams(Object? raw) {
  if (raw is! List) return const [];
  final out = <EchoStream>[];
  final seen = <String>{};
  for (final entry in raw) {
    if (out.length >= echoMaxStreams) break;
    if (entry is! Map) continue;
    final url = _cap(entry['url'], 4096);
    final uri = Uri.tryParse(url);
    if (uri == null || !isPublicHttpsUrl(uri)) continue;
    final kind = _cap(entry['kind'], 32);
    if (kind != 'Progressive' && kind != 'HLS') continue;
    if (entry['isVideo'] == true) continue;
    if (!seen.add(url)) continue;
    final headers = <String, String>{};
    final rawHeaders = entry['headers'];
    if (rawHeaders is Map) {
      for (final e in rawHeaders.entries) {
        if (headers.length >= echoMaxHeaders) break;
        final name = '${e.key}';
        final value = '${e.value}';
        if (_headerSafe(name, value)) headers[name] = value;
      }
    }
    out.add(
      EchoStream(
        url: url,
        headers: headers,
        isHls: kind == 'HLS',
        isLive: entry['isLive'] == true,
      ),
    );
  }
  return out;
}
