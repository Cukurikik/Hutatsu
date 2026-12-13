import 'package:hutatsu/core/types/id_url_types.dart';

import '../models/page_content.dart';
import '../models/video_source.dart';
import '../network/public_https_url.dart';

/// Maps raw Seanime results to playable/readable models, with the
/// third filtering layer: anything that is not a public-https URL
/// (magnet, infoHash-shaped results, `http:`, `data:`, `file:`,
/// LAN/loopback/metadata hosts, userinfo, odd ports) is dropped
/// per entry — never converted to a torrent and never fatal to
/// the valid entries beside it. Headers are sanitised the same
/// way: CRLF/colon smuggling and hop-by-hop names never reach
/// the player or reader.
const int seanimeMaxStreams = 50;
const int seanimeMaxSubtitles = 20;
const int seanimeMaxHeaders = 20;
const int seanimeMaxPages = 500;

const Set<String> _hopByHopHeaders = {
  'host',
  'content-length',
  'transfer-encoding',
  'connection',
};

/// Sanitises a provider-supplied header map. A null value is no
/// header (not the string "null"); names are case-insensitive,
/// first spelling wins; at most [seanimeMaxHeaders] survive.
Map<String, String> seanimeSanitizeHeaders(Object? raw) {
  final out = <String, String>{};
  if (raw is! Map) return out;
  final seen = <String>{};
  for (final e in raw.entries) {
    if (out.length >= seanimeMaxHeaders) break;
    final key = '${e.key}'.trim();
    if (e.value == null) continue;
    final value = '${e.value}';
    final lower = key.toLowerCase();
    if (key.isEmpty ||
        key.contains(':') ||
        key.contains('\r') ||
        key.contains('\n') ||
        value.contains('\r') ||
        value.contains('\n') ||
        _hopByHopHeaders.contains(lower) ||
        !seen.add(lower)) {
      continue;
    }
    out[key] = value;
  }
  return out;
}

String? _text(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

bool _isPublicHttps(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && isPublicHttpsUrl(uri);
}

/// Maps one `findEpisodeServer` result
/// (`{server, headers, videoSources[]}`) to [VideoSource]s.
/// [serverName] is the name Hutatsu asked for; the result's own
/// `server` label wins when present. Server-level headers apply
/// to every source; a source's own headers override per name.
List<VideoSource> seanimeVideoSources(String serverName, Object? raw) {
  if (raw is! Map) return const [];
  final entries = raw['videoSources'];
  if (entries is! List) return const [];
  final serverLabel = _text(raw['server']) ?? serverName;
  final serverHeaders = seanimeSanitizeHeaders(raw['headers']);
  final out = <VideoSource>[];
  final seen = <String>{};
  for (final entry in entries) {
    if (out.length >= seanimeMaxStreams) break;
    final source = _oneSource(serverLabel, serverHeaders, entry);
    if (source != null && seen.add(source.url)) out.add(source);
  }
  return out;
}

VideoSource? _oneSource(
  String serverLabel,
  Map<String, String> serverHeaders,
  Object? entry,
) {
  if (entry is! Map) return null;
  // Torrent-shaped results are dropped whole, even beside a
  // plausible url: this subset has no torrent path at all.
  if (entry['magnetLink'] != null || entry['infoHash'] != null) return null;
  final url = _text(entry['url']);
  if (url == null || !_isPublicHttps(url)) return null;
  final uri = Uri.parse(url);

  final headers = {...serverHeaders};
  for (final e in seanimeSanitizeHeaders(entry['headers']).entries) {
    headers.removeWhere((k, _) => k.toLowerCase() == e.key.toLowerCase());
    if (headers.length < seanimeMaxHeaders) headers[e.key] = e.value;
  }

  final quality = _text(entry['quality']);
  final label = _text(entry['label']);
  final labelParts = <String>[
    serverLabel,
    ?label,
    if (quality != null && quality != label) quality,
  ];
  return VideoSource(
    url: WebUrl(url),
    quality: quality,
    label: labelParts.join(' · '),
    container: _container(uri, _text(entry['type'])),
    headers: headers.isEmpty ? null : headers,
    subtitles: _subtitles(entry['subtitles']),
  );
}

SourceContainer _container(Uri uri, String? type) {
  final path = uri.path.toLowerCase();
  if (type == 'm3u8' || path.endsWith('.m3u8')) return SourceContainer.hls;
  if (type == 'mp4' || path.endsWith('.mp4')) return SourceContainer.mp4;
  // `unknown` (or anything else) without a known extension: the
  // player sniffs. Never torrent — that container is unreachable
  // from this mapping by construction.
  return SourceContainer.unknown;
}

List<Subtitle> _subtitles(Object? raw) {
  if (raw is! List) return const [];
  final out = <Subtitle>[];
  final seen = <String>{};
  for (final entry in raw) {
    if (out.length >= seanimeMaxSubtitles) break;
    if (entry is! Map) continue;
    final url = _text(entry['url']);
    if (url == null || !_isPublicHttps(url)) continue;
    final language = _text(entry['language']) ?? 'und';
    if (!seen.add('$url|$language')) continue;
    final uri = Uri.parse(url);
    final path = uri.path.toLowerCase();
    out.add(
      Subtitle(
        url: WebUrl(url),
        lang: language,
        label: _text(entry['label']) ?? language,
        format: path.endsWith('.vtt')
            ? 'vtt'
            : path.endsWith('.srt')
            ? 'srt'
            : null,
        isDefault: entry['isDefault'] == true,
      ),
    );
  }
  return out;
}

/// Maps `findChapterPages` results to [PageImage]s in the order
/// the provider returned them (page order is the provider's
/// contract; Hutatsu does not re-sort silently). Duplicate page
/// URLs are kept — a repeated page can be legitimate — but
/// non-public-https entries are dropped per entry.
List<PageImage> seanimePageImages(Object? raw) {
  if (raw is! List) return const [];
  final out = <PageImage>[];
  for (final entry in raw) {
    if (out.length >= seanimeMaxPages) break;
    if (entry is! Map) continue;
    final url = _text(entry['url']);
    if (url == null || !_isPublicHttps(url)) continue;
    final headers = seanimeSanitizeHeaders(entry['headers']);
    out.add(
      PageImage(
        url: WebUrl(url),
        headers: headers.isEmpty ? null : headers,
      ),
    );
  }
  return out;
}
