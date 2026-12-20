import 'package:dio/dio.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';
import 'hls_manifest_inspector.dart';
import 'audio_track_kind.dart';

final _hlsLineBreak = RegExp(r'\r?\n');
final _resolutionAttr = RegExp(r'RESOLUTION=(\d+)x(\d+)');
final _bandwidthAttr = RegExp(r'BANDWIDTH=(\d+)');

/// One selectable quality from an HLS master playlist.
class HlsVariant {
  HlsVariant({required this.quality, required this.url, this.bandwidth = 0});
  final String quality; // e.g. '1080p'
  final WebUrl url;

  /// The variant's `BANDWIDTH` (bits/s), 0 when the master omits it. Used to
  /// pin the quality via mpv's `hls-bitrate` while keeping the master open
  /// (so separately-muxed audio renditions aren't lost).
  final int bandwidth;
}

/// Resolves [ref] (which may be relative) against the directory of [base].
String _resolve(String ref, String base) {
  if (ref.startsWith('http://') || ref.startsWith('https://')) return ref;
  final b = Uri.parse(base);
  return b.resolve(ref).toString();
}

/// Parses an HLS master playlist into its variant streams, sorted highest
/// resolution first. Returns `[]` if [playlist] has no `#EXT-X-STREAM-INF`
/// (i.e. it's a media playlist, not a master).
List<HlsVariant> parseHlsMaster(String playlist, MediaUrl masterUrl) {
  final lines = playlist.split(_hlsLineBreak);
  final out = <_RankedVariant>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;
    ResourceUri? uri;
    for (var j = i + 1; j < lines.length; j++) {
      final cand = lines[j].trim();
      if (cand.isEmpty || cand.startsWith('#')) continue;
      uri = ResourceUri(cand);
      break;
    }
    if (uri == null) continue;
    final res = _resolutionAttr.firstMatch(line);
    final bwMatch = _bandwidthAttr.firstMatch(line);
    final bandwidth = bwMatch != null ? int.parse(bwMatch.group(1)!) : 0;
    final String quality;
    final int rank;
    if (res != null) {
      final h = int.parse(res.group(2)!);
      quality = '${h}p';
      rank = h;
    } else {
      final kbps = bandwidth ~/ 1000;
      quality = kbps > 0 ? '${kbps}k' : 'auto';
      rank = kbps;
    }
    out.add(
      _RankedVariant(
        quality: quality,
        url: WebUrl(_resolve(uri, masterUrl)),
        rank: rank,
        bandwidth: bandwidth,
      ),
    );
  }
  // Stable only: equal rank keeps playlist (provider) order.
  return stableSorted(out, (a, b) => b.rank.compareTo(a.rank))
      .cast<HlsVariant>();
}

class _RankedVariant extends HlsVariant {
  _RankedVariant({
    required super.quality,
    required super.url,
    required this.rank,
    required super.bandwidth,
  });
  final int rank;
}

/// One alternate audio rendition (`#EXT-X-MEDIA:TYPE=AUDIO`) from a master.
class HlsAudioRendition {
  HlsAudioRendition({
    required this.uri,
    required this.lang,
    required this.name,
    required this.isDefault,
    this.channels = '',
    this.characteristics = '',
  });
  final ResourceUri uri;
  final String lang;
  final String name;
  final bool isDefault;

  /// The master's own CHANNELS attribute, a count as text ("2", "6"). Empty
  /// when the playlist doesn't say.
  ///
  /// Worth carrying because it is the only way to tell a stereo track from a
  /// 5.1 one WITHOUT opening it, and opening them all is exactly what this
  /// file exists to avoid.
  final String channels;

  /// The master's CHARACTERISTICS attribute. Carries
  /// `public.accessibility.describes-video` on an audio-description
  /// rendition, which is otherwise indistinguishable from the main track
  /// when both share a language and a name (D4).
  final String characteristics;

  bool get isDescribed =>
      isDescribedAudio(title: name, characteristics: characteristics);

  /// Name as the picker should show it: an AD rendition whose NAME does not
  /// already say so is labelled, so it can be told from the main track.
  String get displayName => isDescribed && !isDescribedAudio(title: name)
      ? (name.isEmpty ? 'Audio description' : '$name (Audio description)')
      : name;
}

/// Which rendition to open a trimmed master with.
///
/// Exact remembered title first. The language fallback only matches a track
/// of the same kind as the remembered one: a viewer who last watched the
/// main English track must not be handed English audio description because
/// it was listed first, and a viewer who chose AD gets AD back. With no
/// usable preference the playlist DEFAULT wins, but never an AD rendition
/// while a main one exists; an AD-only master still opens.
HlsAudioRendition pickHlsAudioRendition(
  List<HlsAudioRendition> auds, {
  String wantLang = '',
  String wantTitle = '',
}) {
  final title = wantTitle.trim().toLowerCase();
  final lang = wantLang.trim().toLowerCase();
  if (title.isNotEmpty) {
    for (final a in auds) {
      // A remembered plain name must not exact-match the AD rendition
      // that shares it; kind has to agree too.
      if ((a.name.toLowerCase() == title &&
              a.isDescribed == isDescribedAudio(title: title)) ||
          a.displayName.toLowerCase() == title) {
        return a;
      }
    }
  }
  if (lang.isNotEmpty) {
    final wantDescribed = isDescribedAudio(title: title);
    for (final a in auds) {
      if (a.lang.toLowerCase() == lang && a.isDescribed == wantDescribed) {
        return a;
      }
    }
  }
  for (final a in auds) {
    if (a.isDefault && !a.isDescribed) return a;
  }
  for (final a in auds) {
    if (!a.isDescribed) return a;
  }
  return auds.first;
}

/// Value of [key] in an `#EXT-X-...` attribute list, quoted or bare.
String? hlsAttr(String line, String key) {
  final m = RegExp('$key=(?:"([^"]*)"|([^,]*))').firstMatch(line);
  return m?.group(1) ?? m?.group(2);
}

/// Alternate audio tracks named by a master playlist, in file order.
///
/// FFmpeg (so mpv) opens EVERY one of these and downloads a couple of segments
/// from each just to learn its codec — 18 of them on a Netflix-style stream is
/// half a minute before the first frame. ExoPlayer reads the same attributes
/// and downloads nothing, which is why CloudStream starts quickly on the exact
/// same link. Parsing them here lets us hand mpv a master with one audio track
/// and attach the rest on demand.
List<HlsAudioRendition> parseHlsAudioRenditions(
  String playlist,
  MediaUrl masterUrl,
) {
  final out = <HlsAudioRendition>[];
  for (final raw in playlist.split(_hlsLineBreak)) {
    final line = raw.trim();
    if (!line.startsWith('#EXT-X-MEDIA:')) continue;
    if (hlsAttr(line, 'TYPE') != 'AUDIO') continue;
    final uri = hlsAttr(line, 'URI');
    if (uri == null || uri.isEmpty) continue;
    out.add(
      HlsAudioRendition(
        uri: ResourceUri(_resolve(uri, masterUrl)),
        lang: hlsAttr(line, 'LANGUAGE') ?? '',
        name: hlsAttr(line, 'NAME') ?? '',
        channels: hlsAttr(line, 'CHANNELS') ?? '',
        characteristics: hlsAttr(line, 'CHARACTERISTICS') ?? '',
        isDefault: (hlsAttr(line, 'DEFAULT') ?? '').toUpperCase() == 'YES',
      ),
    );
  }
  return out;
}

/// [playlist] rewritten to keep every video variant but only the audio
/// rendition whose resolved URI is [keepUri]. All URIs are made absolute so the
/// result plays from a local file. Returns null if [keepUri] isn't in there.
String? buildTrimmedMaster(String playlist, MediaUrl masterUrl, ResourceUri keepUri) {
  final lines = playlist.split(_hlsLineBreak);
  final out = <String>[];
  var kept = false;
  for (final raw in lines) {
    final line = raw.trim();
    if (line.startsWith('#EXT-X-MEDIA:')) {
      if (hlsAttr(line, 'TYPE') == 'AUDIO') {
        final uri = hlsAttr(line, 'URI');
        if (uri == null) continue;
        final abs = _resolve(uri, masterUrl);
        if (abs != keepUri) continue; // the 17 we never play
        out.add(line.replaceFirst('URI="$uri"', 'URI="$abs"'));
        kept = true;
      } else {
        // Keep SUBTITLES / VIDEO / CLOSED-CAPTIONS renditions intact with
        // absolutised URIs so file:// trimmed playlists still resolve them.
        out.add(_absolutizeUriAttr(line, masterUrl));
      }
      continue;
    }
    if (line.startsWith('#EXT-X-I-FRAME-STREAM-INF:')) {
      out.add(_absolutizeUriAttr(line, masterUrl));
      continue;
    }
    // A bare line after a STREAM-INF is a variant URI — absolutise it.
    if (line.isNotEmpty && !line.startsWith('#')) {
      out.add(_resolve(line, masterUrl));
      continue;
    }
    out.add(raw);
  }
  if (!kept) return null;
  return out.join('\n');
}

String _absolutizeUriAttr(String line, MediaUrl masterUrl) {
  final uri = hlsAttr(line, 'URI');
  if (uri == null || uri.isEmpty) return line;
  final abs = _resolve(uri, masterUrl);
  return line.replaceFirst('URI="$uri"', 'URI="$abs"');
}

/// Whether [url] names a playlist by its path. Query-aware: plenty of CDNs
/// hang `?token=...` off the end, and a few put `.m3u8` in a query value only,
/// which doesn't count.
bool looksLikeHlsUrl(WebUrl url) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  return path.contains('.m3u8');
}

/// Fetches [masterUrl] and parses it into variants. Returns `[]` on any error or
/// if it's not a master playlist.
///
/// [sniff] is for a source we only SUSPECT is HLS — a plugin that never set its
/// m3u8 flag and whose url doesn't say either. It asks for the first 64 KB
/// instead of the whole body (the url could turn out to be a multi-GB mp4) and
/// insists on the `#EXTM3U` signature before parsing. Left false for a source
/// already known to be HLS, so that path issues exactly the request it always
/// did — a Range header some CDNs answer with a 416 would break what works.
Future<List<HlsVariant>> fetchHlsVariants(
  MediaUrl masterUrl,
  Map<String, String>? headers,
  Dio dio, {
  bool sniff = false,

  /// Receives the local inspection of whatever body came back, so the
  /// player can explain a failure (HTML block page, variant without URI,
  /// unknown codec) without sending the stream URL anywhere.
  void Function(HlsInspection inspection)? onInspection,
}) async {
  try {
    final resp = await dio.getUri<String>(
      Uri.parse(masterUrl),
      options: Options(
        responseType: ResponseType.plain,
        headers: sniff
            ? {...?headers, 'Range': 'bytes=0-65535'}
            : headers,
        receiveTimeout: const Duration(seconds: 8),
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    final body = resp.data ?? '';
    ErrorReporting.debug(
      '[quality] fetch status=${resp.statusCode} len=${body.length}',
    );
    final inspection = inspectHlsManifest(
      body,
      baseScheme: Uri.tryParse(masterUrl)?.scheme,
    );
    onInspection?.call(inspection);
    if (inspection.verdict == HlsVerdict.broken) {
      // safeSummary carries no URL/host/query/token by construction.
      ErrorReporting.debug('[quality] ${inspection.safeSummary}');
    }
    if (sniff && !body.trimLeft().startsWith('#EXTM3U')) return const [];
    return parseHlsMaster(body, masterUrl);
  } catch (e) {
    ErrorReporting.debug('[quality] fetch failed: $e');
    return const [];
  }
}

/// A subtitle rendition named by an HLS master playlist.
///
/// These live in `#EXT-X-MEDIA:TYPE=SUBTITLES`, which [parseHlsMaster] skips —
/// it only reads `#EXT-X-STREAM-INF` video variants. That is why a downloaded
/// episode came back with no subtitles even when the stream had them: nothing
/// ever looked at this tag, and Android's MediaMuxer cannot carry a subtitle
/// track inside the MP4 either, so there was nowhere for them to survive.
class HlsSubtitleTrack {
  const HlsSubtitleTrack({
    required this.url,
    required this.lang,
    required this.label,
    this.isDefault = false,
  });

  /// The rendition's own playlist (absolute), itself a list of .vtt segments.
  final WebUrl url;
  final String lang;
  final String label;
  final bool isDefault;
}

/// Reads an attribute out of an `#EXT-X-MEDIA:` line. Values may be quoted;
/// unquoted ones (YES/NO, plain tokens) are returned as-is.
String? _attr(String line, String name) {
  final m = RegExp('$name=(?:"([^"]*)"|([^,]*))').firstMatch(line);
  if (m == null) return null;
  return (m.group(1) ?? m.group(2))?.trim();
}

/// The subtitle renditions a master playlist offers, in playlist order.
///
/// Returns `[]` for a media playlist, a master with no subtitles, or any entry
/// missing a URI — a rendition we cannot fetch is not worth reporting.
List<HlsSubtitleTrack> parseHlsSubtitles(String playlist, MediaUrl masterUrl) {
  final out = <HlsSubtitleTrack>[];
  for (final raw in playlist.split(_hlsLineBreak)) {
    final line = raw.trim();
    if (!line.startsWith('#EXT-X-MEDIA:')) continue;
    if (_attr(line, 'TYPE') != 'SUBTITLES') continue;
    final uri = _attr(line, 'URI');
    if (uri == null || uri.isEmpty) continue;
    final lang = _attr(line, 'LANGUAGE') ?? '';
    final name = _attr(line, 'NAME') ?? '';
    out.add(
      HlsSubtitleTrack(
        url: WebUrl(_resolve(uri, masterUrl)),
        lang: lang,
        // NAME is what the site shows a viewer; fall back to the language code
        // so a track is never nameless in the picker.
        label: name.isNotEmpty ? name : lang,
        isDefault: (_attr(line, 'DEFAULT') ?? 'NO').toUpperCase() == 'YES',
      ),
    );
  }
  return out;
}
