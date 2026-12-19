import 'dart:convert';

import '../network/public_https_url.dart';
import 'echo_index.dart';
import 'echo_loudness_metadata.dart';
import 'echo_replay_gain.dart';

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
    this.replayGainDb,
    this.integratedLufs,
    this.truePeakDbtp,
    this.loudnessRangeLu,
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
  /// Optional loudness gain in decibels supplied by the
  /// extension (`replayGainDb`/`loudnessDb` on the entry),
  /// sanitized at mapping time; null when the extension
  /// supplied none or an invalid value. Only ever applied
  /// while the opt-in replay-gain setting is on, and only
  /// ever downward (see echo_replay_gain.dart).
  final double? replayGainDb;

  /// Descriptive loudness figures supplied by the extension
  /// (`integratedLufs`/`loudnessLufs`, `truePeakDbtp`/
  /// `truePeakDb`, `loudnessRangeLu`/`lraLu` on the entry),
  /// sanitized at mapping time; null when the extension
  /// supplied none or an invalid value. Display-only: they
  /// never change the playback volume and are never logged
  /// (see echo_loudness_metadata.dart).
  final double? integratedLufs;
  final double? truePeakDbtp;
  final double? loudnessRangeLu;

  /// Whether any plausible descriptive loudness figure is
  /// present (re-sanitized, so a directly-built track with
  /// implausible values honestly reports none).
  bool get hasLoudnessMetadata =>
      echoSanitizeIntegratedLufs(integratedLufs) != null ||
      echoSanitizeTruePeakDbtp(truePeakDbtp) != null ||
      echoSanitizeLoudnessRangeLu(loudnessRangeLu) != null;

  /// Opaque extension track payload (JSON-shaped map).
  final Map<String, dynamic> trackJson;

  String get artistLine => artists.join(', ');

  /// Adult-genre signal in the visible text (title, artists,
  /// album). Presence gates the track like an explicit flag
  /// while the 18+ gate is shut, whatever its flag says —
  /// an extension labelling an adult track clean does not
  /// leak it (R78 review).
  bool get hasAdultSignal =>
      echoAdultSignal('$title ${artists.join(' ')} ${album ?? ''}');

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

/// Validates the payload shape BEFORE any JSON encoding:
/// depth, breadth, total nodes and total text are bounded
/// first (iteratively, so a deeply nested or cyclic payload
/// cannot overflow the stack inside the encoder), and any
/// invalid node — non-string key, non-finite number, foreign
/// object, over-depth nesting — fails the WHOLE payload.
/// Nothing is truncated or nulled to fit: a silently altered
/// payload is a different payload than the extension issued.
bool _payloadShapeValid(Object? root) {
  var nodes = 0;
  var textChars = 0;
  final stack = <(Object?, int)>[(root, 0)];
  while (stack.isNotEmpty) {
    final (value, depth) = stack.removeLast();
    if (depth > 8) return false;
    if (++nodes > 8192) return false;
    switch (value) {
      case null || bool():
        break;
      case String():
        textChars += value.length;
        if (textChars > echoMaxPayloadBytes) return false;
      case num():
        if (!value.isFinite) return false;
      case List():
        if (value.length > 256) return false;
        for (final item in value) {
          stack.add((item, depth + 1));
        }
      case Map():
        if (value.length > 256) return false;
        for (final e in value.entries) {
          if (e.key is! String) return false;
          textChars += (e.key as String).length;
          if (textChars > echoMaxPayloadBytes) return false;
          stack.add((e.value, depth + 1));
        }
      default:
        return false;
    }
  }
  return true;
}

/// Deep copy of a shape-validated payload (depth already
/// proven <= 8, so recursion here is bounded).
Object? _copyPayload(Object? value) => switch (value) {
  List() => [for (final item in value) _copyPayload(item)],
  Map() => {
    for (final e in value.entries)
      e.key as String: _copyPayload(e.value),
  },
  _ => value,
};

/// Validates and binds one opaque extension payload to [id]
/// and its explicit label ([explicit] true = explicit,
/// false = clean, null = unknown): the payload must be a map
/// whose own id equals [id] when it carries one, whose
/// explicit flag never contradicts a clean/unknown label,
/// and whose JSON form fits [echoMaxPayloadBytes]. Returns
/// a deep copy of the payload, or null to drop the entry —
/// a mismatched or invalid payload is never repaired,
/// relabelled or partially sanitised.
Map<String, dynamic>? bindEchoPayload(
  Object? raw, {
  required String id,
  required bool? explicit,
}) {
  if (raw is! Map) return null;
  final payloadId = raw['id'];
  if (payloadId != null && '$payloadId' != id) return null;
  if (raw['isExplicit'] == true && explicit != true) return null;
  // Shape first (depth/breadth/nodes/text), encode second:
  // the encoder never sees an unbounded structure.
  if (!_payloadShapeValid(raw)) return null;
  try {
    if (utf8.encode(jsonEncode(raw)).length > echoMaxPayloadBytes) {
      return null;
    }
  } catch (_) {
    return null;
  }
  final copied = _copyPayload(raw);
  return copied is Map<String, dynamic> ? copied : null;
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
  var examined = 0;
  for (final entry in raw) {
    if (out.length >= maxTracks) break;
    // Bound the walk itself: a hostile list of invalid
    // entries must not be iterated without limit.
    if (++examined > 2000) break;
    if (entry is! Map) continue;
    final id = _cap(entry['id'], 512);
    final title = _cap(entry['title'], 300);
    if (id.isEmpty || title.isEmpty) continue;
    final type = _cap(entry['type'], 32);
    if (type == 'Video' || type == 'HorizontalVideo') continue;
    // Seen is recorded only after the entry validates, so
    // an invalid first copy cannot block a valid duplicate.
    if (seen.contains(id)) continue;
    final rawArtists = entry['artists'];
    final artists = <String>[
      if (rawArtists is List)
        for (final a in rawArtists.take(32))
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
    seen.add(id);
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
        replayGainDb: echoReplayGainDbFromEntry(entry),
        integratedLufs: echoIntegratedLufsFromEntry(entry),
        truePeakDbtp: echoTruePeakDbtpFromEntry(entry),
        loudnessRangeLu: echoLoudnessRangeLuFromEntry(entry),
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
  var examined = 0;
  for (final entry in raw) {
    if (out.length >= echoMaxStreams) break;
    if (++examined > 200) break;
    if (entry is! Map) continue;
    final url = _cap(entry['url'], 4096);
    final uri = Uri.tryParse(url);
    if (uri == null || !isPublicHttpsUrl(uri)) continue;
    final kind = _cap(entry['kind'], 32);
    if (kind != 'Progressive' && kind != 'HLS') continue;
    if (entry['isVideo'] == true) continue;
    if (seen.contains(url)) continue;
    final headers = <String, String>{};
    final rawHeaders = entry['headers'];
    if (rawHeaders is Map) {
      var examinedHeaders = 0;
      for (final e in rawHeaders.entries) {
        if (headers.length >= echoMaxHeaders) break;
        if (++examinedHeaders > 64) break;
        final name = '${e.key}';
        final value = '${e.value}';
        if (_headerSafe(name, value)) headers[name] = value;
      }
    }
    seen.add(url);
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
