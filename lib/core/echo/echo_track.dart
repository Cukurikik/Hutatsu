import '../network/public_https_url.dart';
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
List<EchoTrack> mapEchoTracks(Object? raw, {required String extensionKey}) {
  if (raw is! List) return const [];
  final out = <EchoTrack>[];
  final seen = <String>{};
  for (final entry in raw) {
    if (out.length >= echoMaxTracks) break;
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
    final trackJson = entry['track'];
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
        isExplicit: entry['isExplicit'] == true,
        replayGainDb: echoReplayGainDbFromEntry(entry),
        integratedLufs: echoIntegratedLufsFromEntry(entry),
        truePeakDbtp: echoTruePeakDbtpFromEntry(entry),
        loudnessRangeLu: echoLoudnessRangeLuFromEntry(entry),
        trackJson: trackJson is Map
            ? {
                for (final e in trackJson.entries)
                  if (e.key is String) e.key as String: e.value,
              }
            : const {},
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
