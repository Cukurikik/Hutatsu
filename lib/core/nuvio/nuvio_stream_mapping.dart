import '../models/video_source.dart';
import '../network/public_https_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Maps a scraper's raw `getStreams` result to playable
/// [VideoSource]s, alongside `stremioVideoSource` but stricter:
/// Nuvio streams are HTTP by format, so anything that is not a
/// public-https URL (magnet, `file:`, relative, LAN) is dropped
/// per entry — never converted to a torrent and never fatal to
/// the valid entries beside it.
///
/// Field mapping (only `url` is required by the format as far as
/// it is documented; the rest is tolerated, not trusted):
/// `name`/`title`/`size` → label, `quality` → quality,
/// `language` → audioLang, `headers` → headers (sent only to that
/// stream's host by the player, never logged here), `subtitles[]`
/// → subtitles. Anything else is ignored.
const int nuvioMaxStreams = 50;
const int nuvioMaxSubtitles = 20;
const int nuvioMaxHeaders = 20;

List<VideoSource> nuvioVideoSources(Object? raw) {
  final List<dynamic> entries;
  if (raw is List) {
    entries = raw;
  } else if (raw is Map && raw['streams'] is List) {
    entries = raw['streams'] as List;
  } else {
    return const [];
  }
  final out = <VideoSource>[];
  final seen = <String>{};
  for (final entry in entries) {
    if (out.length >= nuvioMaxStreams) break;
    final source = _one(entry);
    if (source != null && seen.add(source.url)) out.add(source);
  }
  return out;
}

VideoSource? _one(Object? entry) {
  if (entry is! Map) return null;
  final rawUrl = entry['url'];
  if (rawUrl is! String || rawUrl.trim().isEmpty) return null;

  // Kodi-style `url|Header=value&Other=value`: split the headers
  // off before validating, explicit `headers` win over piped ones.
  var url = rawUrl.trim();
  final piped = <String, String>{};
  final pipe = url.indexOf('|');
  if (pipe >= 0) {
    final tail = url.substring(pipe + 1);
    url = url.substring(0, pipe);
    for (final pair in tail.split('&')) {
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      try {
        piped[pair.substring(0, eq).trim()] = Uri.decodeComponent(
          pair.substring(eq + 1),
        );
      } on ArgumentError {
        // One malformed escape (`%zz`) drops that header only,
        // never the stream or the mapping beside it.
        continue;
      }
    }
  }
  final uri = Uri.tryParse(url);
  if (uri == null || !isPublicHttpsUrl(uri)) return null;

  final headers = <String, String>{};
  final seenHeaderKeys = <String>{};
  void addHeaders(Map<dynamic, dynamic> raw, {required bool overwrite}) {
    for (final e in raw.entries) {
      final key = '${e.key}'.trim();
      // A null header value is no header, not the string "null".
      if (e.value == null) continue;
      final value = '${e.value}';
      // A header name/value carrying CR/LF or a colon in the name
      // is a smuggling attempt, not a header.
      if (key.isEmpty ||
          key.contains(':') ||
          key.contains('\r') ||
          key.contains('\n') ||
          value.contains('\r') ||
          value.contains('\n')) {
        continue;
      }
      // Header names are case-insensitive: `Referer` and `referer`
      // are one header, and the explicit map wins over the pipe.
      final lower = key.toLowerCase();
      if (seenHeaderKeys.contains(lower)) {
        if (!overwrite) continue;
        headers.removeWhere((k, _) => k.toLowerCase() == lower);
      } else if (headers.length >= nuvioMaxHeaders) {
        continue;
      }
      seenHeaderKeys.add(lower);
      headers[key] = value;
    }
  }

  // Explicit headers first, so the cap can never starve them
  // behind piped ones; piped headers then fill what is left.
  final rawHeaders = entry['headers'];
  if (rawHeaders is Map) addHeaders(rawHeaders, overwrite: true);
  addHeaders(piped, overwrite: false);

  final name = _text(entry['name']);
  final title = _text(entry['title']);
  final size = _text(entry['size']);
  final labelParts = <String>[
    ?name,
    if (title != null && title != name) title,
    ?size,
  ];
  final quality = _text(entry['quality']) ??
      (entry['quality'] is num ? '${entry['quality']}p' : null);

  return VideoSource(
    url: WebUrl(url),
    quality: quality,
    label: labelParts.isEmpty ? null : labelParts.join(' · '),
    container: _container(uri, quality),
    headers: headers.isEmpty ? null : headers,
    audioLang: _text(entry['language']) ?? _text(entry['lang']),
    subtitles: _subtitles(entry['subtitles']),
  );
}

String? _text(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

SourceContainer _container(Uri uri, String? quality) {
  final path = uri.path.toLowerCase();
  if (path.endsWith('.m3u8')) return SourceContainer.hls;
  if (path.endsWith('.mp4')) return SourceContainer.mp4;
  // No container claim for mkv/embed/unknown: the player sniffs.
  return SourceContainer.unknown;
}

List<Subtitle> _subtitles(Object? raw) {
  if (raw is! List) return const [];
  final out = <Subtitle>[];
  final seen = <String>{};
  for (final entry in raw) {
    if (out.length >= nuvioMaxSubtitles) break;
    if (entry is! Map) continue;
    final url = _text(entry['url']);
    if (url == null) continue;
    final uri = Uri.tryParse(url);
    if (uri == null || !isPublicHttpsUrl(uri)) continue;
    final lang =
        _text(entry['lang']) ?? _text(entry['language']) ?? 'und';
    if (!seen.add('$url|$lang')) continue;
    out.add(
      Subtitle(
        url: WebUrl(url),
        lang: lang,
        label: _text(entry['label']) ?? _text(entry['name']),
        format: _subtitleFormat(uri),
      ),
    );
  }
  return out;
}

String? _subtitleFormat(Uri uri) {
  final path = uri.path.toLowerCase();
  if (path.endsWith('.vtt')) return 'vtt';
  if (path.endsWith('.srt')) return 'srt';
  return null;
}
