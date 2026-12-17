/// Parser fixture klaster A: rantai daftar/cari → detail →
/// episode/server dari HTML/JSON yang sudah diambil pemanggil.
///
/// Dart murni, nol network, nol konten nyata di test (fixture
/// buatan sendiri domain .example). Pola yang ditangani dari
/// inspeksi: animestream `<option value="base64(iframe)">`,
/// Blogger bertoken + direct MP4 `data-embed`, hop trembed
/// anichin.co.uk, meta `embedUrl` misterdonghua, JSON/API
/// donghuanation, `videos:[...]` SSR SvelteKit anichin.space,
/// `onclick="changeServer(...)"` donghuazone, opsi halaman
/// server `/v/N/` lmanime/misterdonghua.
///
/// Fail-closed per sumber: embed hasil decode wajib URL
/// https absolut bersih; javascript:/data:/http:/relatif/#
/// ditolak. Track subtitle hanya yang nyata ada di HTML —
/// tidak mengarang .srt/.vtt (inspeksi: nol file terpisah).
library;

import 'dart:convert';

import 'package:html/parser.dart' as html_parser;

import 'hutatsu_ext_a_catalog.dart';
import 'hutatsu_ext_a_gate.dart' show hutatsuExtAIsCleanHttpsUrl;

class HutatsuExtAListingItem {
  const HutatsuExtAListingItem({
    required this.title,
    required this.url,
    this.coverUrl,
  });

  final String title;
  final String url;
  final String? coverUrl;
}

class HutatsuExtAEpisodeLink {
  const HutatsuExtAEpisodeLink({
    required this.number,
    required this.title,
    required this.url,
  });

  final int number;
  final String title;
  final String url;
}

class HutatsuExtADetail {
  const HutatsuExtADetail({
    required this.title,
    required this.episodes,
    this.coverUrl,
    this.synopsis,
    this.genres = const [],
    this.status,
  });

  final String title;
  final String? coverUrl;
  final String? synopsis;
  final List<String> genres;
  final String? status;
  final List<HutatsuExtAEpisodeLink> episodes;
}

enum HutatsuExtASourceKind {
  directMp4,
  embed,
  serverPage,
  trembedHop,
  apiPlayerConfig,
}

class HutatsuExtASource {
  const HutatsuExtASource({
    required this.kind,
    required this.url,
    required this.label,
    this.requiresReferer = false,
  });

  final HutatsuExtASourceKind kind;
  final String url;
  final String label;
  final bool requiresReferer;
}

class HutatsuExtASubtitleTrack {
  const HutatsuExtASubtitleTrack({
    required this.url,
    required this.language,
    required this.label,
  });

  final String url;
  final String language;
  final String label;
}

class HutatsuExtAEpisode {
  const HutatsuExtAEpisode({
    required this.sources,
    required this.subtitleTracks,
    this.playerConfigUrls = const [],
  });

  final List<HutatsuExtASource> sources;

  /// Hanya `<track>` nyata; kosong berarti tidak ada file
  /// subtitle terpisah (keadaan semua situs klaster A).
  final List<HutatsuExtASubtitleTrack> subtitleTracks;

  /// URL API player-config donghuanation yang terlihat di
  /// HTML, sudah diresolusi https; pemanggil yang mengambil.
  final List<String> playerConfigUrls;
}

String? _resolveHttps(String? raw, Uri base) {
  if (raw == null) return null;
  final value = raw.trim();
  if (value.isEmpty || value.startsWith('#')) return null;
  final uri = base.resolve(value);
  if (uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      hutatsuExtAIsBlacklistedHost(uri.host)) {
    return null;
  }
  return uri.toString();
}

bool _isAcceptableSourceUrl(String url) =>
    hutatsuExtAIsCleanHttpsUrl(url) &&
    !hutatsuExtAIsBlacklistedHost(Uri.parse(url).host);

/// Decode nilai embed/opsi server menjadi URL https absolut,
/// atau null bila ditolak. Menerima: URL https absolut,
/// base64 dari HTML iframe, base64 dari URL https. Menolak
/// javascript:/data:/http:/relatif/# dan base64 bukan URL.
String? hutatsuExtADecodeEmbed(String raw) {
  final value = raw.trim();
  // '#' polos dan placeholder ".../#" (server kosong contoh
  // anichin.space) ditolak; fragment berisi kunci (Mega)
  // tetap diterima selama URL https absolut.
  if (value.isEmpty || value.startsWith('#') || value.endsWith('/#')) {
    return null;
  }
  if (_isAcceptableSourceUrl(value)) return value;
  // Bukan URL https absolut langsung: coba base64.
  String decoded;
  try {
    decoded = utf8.decode(base64.decode(base64.normalize(value)));
  } on FormatException {
    return null;
  }
  final text = decoded.trim();
  if (_isAcceptableSourceUrl(text)) return text;
  final doc = html_parser.parseFragment(text);
  final iframe = doc.querySelector('iframe');
  final src = iframe?.attributes['src']?.trim();
  if (src != null && _isAcceptableSourceUrl(src)) return src;
  return null;
}

HutatsuExtASourceKind _kindForUrl(String url) {
  final path = Uri.parse(url).path.toLowerCase();
  if (path.endsWith('.mp4')) return HutatsuExtASourceKind.directMp4;
  return HutatsuExtASourceKind.embed;
}

/// Daftar/cari: tautan detail + judul + cover terdekat.
List<HutatsuExtAListingItem> hutatsuExtAParseListing(
  String html,
  String baseUrl,
) {
  final base = Uri.parse(baseUrl);
  final doc = html_parser.parse(html);
  final items = <HutatsuExtAListingItem>[];
  final seen = <String>{};
  for (final anchor in doc.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href'];
    final url = _resolveHttps(href, base);
    if (url == null || !seen.add(url)) continue;
    final title = (anchor.attributes['title'] ?? anchor.text).trim();
    if (title.isEmpty) continue;
    final img = anchor.querySelector('img') ??
        anchor.parent?.querySelector('img');
    final cover = _resolveHttps(
      img?.attributes['src'] ?? img?.attributes['data-src'],
      base,
    );
    items.add(
      HutatsuExtAListingItem(title: title, url: url, coverUrl: cover),
    );
  }
  return items;
}

final RegExp _episodeNumber = RegExp(r'episode[- ](\d+)', caseSensitive: false);

HutatsuExtADetail hutatsuExtAParseDetail(String html, String baseUrl) {
  final base = Uri.parse(baseUrl);
  final doc = html_parser.parse(html);
  String? meta(String property) => doc
      .querySelector('meta[property="$property"]')
      ?.attributes['content']
      ?.trim();
  final title = doc.querySelector('h1')?.text.trim() ??
      meta('og:title') ??
      '';
  final synopsis = meta('og:description') ??
      doc.querySelector('meta[name="description"]')?.attributes['content'];
  final genres = <String>{};
  for (final anchor in doc.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href'] ?? '';
    if (href.contains('/genre')) {
      final text = anchor.text.trim();
      if (text.isNotEmpty) genres.add(text);
    }
  }
  String? status;
  final bodyText = doc.body?.text ?? '';
  for (final candidate in ['Ongoing', 'Completed', 'Finished Airing']) {
    if (bodyText.contains(candidate)) {
      status = candidate;
      break;
    }
  }
  final episodesByNumber = <int, HutatsuExtAEpisodeLink>{};
  for (final anchor in doc.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href'] ?? '';
    final match = _episodeNumber.firstMatch(href);
    if (match == null) continue;
    final url = _resolveHttps(href, base);
    if (url == null) continue;
    final number = int.parse(match.group(1)!);
    episodesByNumber.putIfAbsent(
      number,
      () => HutatsuExtAEpisodeLink(
        number: number,
        title: anchor.text.trim(),
        url: url,
      ),
    );
  }
  final episodes = episodesByNumber.values.toList()
    ..sort((a, b) => a.number.compareTo(b.number));
  return HutatsuExtADetail(
    title: title,
    coverUrl: _resolveHttps(meta('og:image'), base),
    synopsis: synopsis?.trim(),
    genres: genres.toList(),
    status: status,
    episodes: episodes,
  );
}

final RegExp _onclickServer = RegExp(
  r'''changeServer\(\s*this\s*,\s*['"]([^'"]+)['"]\s*\)''',
);
final RegExp _ssrVideos = RegExp(
  r'''host_name\s*:\s*"([^"]*)"\s*,\s*embed\s*:\s*"([^"]*)"''',
);
final RegExp _serverPagePath = RegExp(r'/v/\d+/?$');

HutatsuExtAEpisode hutatsuExtAParseEpisode(
  String html,
  String baseUrl, {
  bool requiresReferer = false,
}) {
  final base = Uri.parse(baseUrl);
  final doc = html_parser.parse(html);
  final sources = <HutatsuExtASource>[];
  final seen = <String>{};

  void add(String? url, String label, [HutatsuExtASourceKind? kind]) {
    if (url == null || !_isAcceptableSourceUrl(url)) return;
    if (!seen.add(url)) return;
    sources.add(
      HutatsuExtASource(
        kind: kind ?? _kindForUrl(url),
        url: url,
        label: label,
        requiresReferer: requiresReferer,
      ),
    );
  }

  // Iframe langsung + hop trembed same-site.
  for (final iframe in doc.querySelectorAll('iframe[src]')) {
    final src = iframe.attributes['src']?.trim() ?? '';
    if (src.contains('trembed=')) {
      add(
        _resolveHttps(src, base),
        'trembed',
        HutatsuExtASourceKind.trembedHop,
      );
    } else {
      // Embed relatif/# ditolak: wajib https absolut.
      add(hutatsuExtADecodeEmbed(src), 'embed');
    }
  }

  // Direct MP4 / embed di data-embed & data-src (Blogger dll).
  // <img data-src> adalah cover lazy, bukan sumber video.
  for (final element in doc.querySelectorAll('[data-embed], [data-src]')) {
    if (element.localName == 'img') continue;
    final raw = element.attributes['data-embed'] ??
        element.attributes['data-src'] ??
        '';
    add(hutatsuExtADecodeEmbed(raw), 'data-embed');
  }
  for (final element in doc.querySelectorAll('video[src], source[src]')) {
    add(hutatsuExtADecodeEmbed(element.attributes['src'] ?? ''), 'video');
  }

  // Opsi server: base64 animestream atau halaman /v/N/.
  for (final option in doc.querySelectorAll('option[value]')) {
    final value = option.attributes['value']?.trim() ?? '';
    final label = option.text.trim().isEmpty ? 'server' : option.text.trim();
    final decoded = hutatsuExtADecodeEmbed(value);
    if (decoded != null) {
      add(decoded, label);
      continue;
    }
    final resolved = _resolveHttps(value, base);
    if (resolved != null &&
        _serverPagePath.hasMatch(Uri.parse(resolved).path)) {
      add(resolved, label, HutatsuExtASourceKind.serverPage);
    }
  }

  // Blogger donghuazone: onclick changeServer.
  for (final element in doc.querySelectorAll('[onclick]')) {
    final match =
        _onclickServer.firstMatch(element.attributes['onclick'] ?? '');
    if (match == null) continue;
    final label = element.text.trim().isEmpty ? 'server' : element.text.trim();
    add(hutatsuExtADecodeEmbed(match.group(1)!), label);
  }

  // Meta embedUrl + data-video misterdonghua.
  final embedUrl = doc
      .querySelector('meta[itemprop="embedUrl"]')
      ?.attributes['content'];
  if (embedUrl != null) add(hutatsuExtADecodeEmbed(embedUrl), 'embedUrl');
  for (final element in doc.querySelectorAll('[data-video]')) {
    add(
      hutatsuExtADecodeEmbed(element.attributes['data-video'] ?? ''),
      'data-video',
    );
  }

  // SSR SvelteKit videos:[{host_name, embed}]; embed kosong/#
  // (OK.ru contoh inspeksi) ditolak decode.
  for (final match in _ssrVideos.allMatches(html)) {
    add(hutatsuExtADecodeEmbed(match.group(2)!), match.group(1)!);
  }

  // Donghuanation: tombol server membawa URL API player-config.
  final playerConfigUrls = <String>[];
  for (final element in doc.querySelectorAll('[data-player-config-url]')) {
    final resolved = _resolveHttps(
      element.attributes['data-player-config-url'],
      base,
    );
    if (resolved != null && !playerConfigUrls.contains(resolved)) {
      playerConfigUrls.add(resolved);
    }
  }

  // Track subtitle nyata saja.
  final tracks = <HutatsuExtASubtitleTrack>[];
  for (final track in doc.querySelectorAll('track[src]')) {
    final url = _resolveHttps(track.attributes['src'], base);
    if (url == null) continue;
    tracks.add(
      HutatsuExtASubtitleTrack(
        url: url,
        language: track.attributes['srclang'] ?? '',
        label: track.attributes['label'] ?? '',
      ),
    );
  }

  return HutatsuExtAEpisode(
    sources: sources,
    subtitleTracks: tracks,
    playerConfigUrls: playerConfigUrls,
  );
}

/// Respons API JSON donghuanation `/api/player-config`:
/// `{provider, embed_url}`. embed_url boleh path proxy
/// same-site bertanda tangan (diresolusi ke base https) atau
/// URL https absolut; skema lain ditolak.
HutatsuExtASource? hutatsuExtAParsePlayerConfig(
  String jsonRaw,
  String baseUrl,
) {
  Object? decoded;
  try {
    decoded = jsonDecode(jsonRaw);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  final provider = decoded['provider'];
  final embedUrl = decoded['embed_url'];
  if (provider is! String || embedUrl is! String) return null;
  final resolved = _resolveHttps(embedUrl, Uri.parse(baseUrl));
  if (resolved == null) return null;
  // Path relatif hanya diterima sebagai proxy same-site;
  // URL absolut beda host wajib https bersih (sudah dicek).
  return HutatsuExtASource(
    kind: HutatsuExtASourceKind.apiPlayerConfig,
    url: resolved,
    label: provider,
  );
}
