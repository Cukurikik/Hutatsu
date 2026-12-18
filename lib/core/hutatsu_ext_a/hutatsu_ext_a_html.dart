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
import 'hutatsu_ext_a_url.dart';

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

/// Batas parser: HTML/JSON raksasa dan daftar item tak
/// berujung ditolak/dipotong fail-closed, bukan diproses
/// sampai memori habis.
const int hutatsuExtAMaxHtmlLength = 2 * 1024 * 1024;
const int hutatsuExtAMaxListingItems = 200;
const int hutatsuExtAMaxEpisodes = 500;
const int hutatsuExtAMaxGenres = 50;
const int hutatsuExtAMaxSources = 100;
const int hutatsuExtAMaxSubtitleTracks = 50;
const int hutatsuExtAMaxPlayerConfigUrls = 20;
const int hutatsuExtAMaxEmbedLength = 16384;

String _capText(String value, int max) =>
    value.length <= max ? value : value.substring(0, max);

/// Base URL pemanggil wajib https kanonik bersih dan bukan
/// blacklist/privat; base rusak menghasilkan parser kosong,
/// bukan crash (tryParse di semua pintu).
Uri? _parseBase(String baseUrl) {
  final canonical = hutatsuExtACanonicalHttpsUrl(baseUrl);
  if (canonical == null) return null;
  final uri = Uri.tryParse(canonical);
  if (uri == null || hutatsuExtAIsBlacklistedHost(uri.host)) return null;
  return uri;
}

bool _isProtocolRelative(String value) =>
    value.startsWith('//') ||
    value.startsWith('/\\') ||
    value.startsWith('\\\\');

/// Origin sama berarti host kanonik sama DAN port efektif
/// sama: `https://situs.example.com:8443/` bukan same-site
/// dengan base `https://situs.example.com/` (443), dan
/// sebaliknya. Port 443 eksplisit dikanonikkan hilang,
/// jadi ia tetap origin yang sama dengan base tanpa port.
bool _isSameOrigin(Uri uri, Uri base) =>
    uri.host == base.host && uri.port == base.port;

String? _resolveHttps(String? raw, Uri base,
    {bool sameOriginOnly = false}) {
  if (raw == null) return null;
  final value = raw.trim();
  if (value.isEmpty || value.startsWith('#')) return null;
  if (value.length > hutatsuExtAMaxUrlLength) return null;
  if (value.contains('\\')) return null;
  for (final unit in value.codeUnits) {
    if (unit <= 0x20 || unit == 0x7f) return null;
  }
  // Protocol-relative diperiksa dari authority mentahnya
  // juga: bentuk seperti `////evil.example.com/` tidak
  // boleh berubah tafsir menjadi path same-site oleh
  // resolve, dan port authority wajib port base.
  if (_isProtocolRelative(value)) {
    final authority =
        value.substring(2).split('/').first.split('?').first.split('#').first;
    final hostPort = authority.substring(authority.lastIndexOf('@') + 1);
    final colon = hostPort.lastIndexOf(':');
    final rawHost = colon >= 0 ? hostPort.substring(0, colon) : hostPort;
    final rawPort = colon >= 0 ? hostPort.substring(colon + 1) : null;
    final port = rawPort == null ? 443 : int.tryParse(rawPort);
    if (port == null ||
        (rawPort != null && rawPort != port.toString())) {
      return null;
    }
    final host = hutatsuExtANormalizeHost(rawHost);
    if (host == null || host != base.host || port != base.port) {
      return null;
    }
  }
  final Uri uri;
  try {
    uri = base.resolve(value);
  } on FormatException {
    return null;
  }
  final canonical = hutatsuExtACanonicalHttpsUrl(uri.toString());
  if (canonical == null) return null;
  final canonicalUri = Uri.parse(canonical);
  if (hutatsuExtAIsBlacklistedHost(canonicalUri.host)) return null;
  // Protocol-relative (//host/...) hanya boleh menunjuk
  // origin yang sama dengan base (host + port); cross-host
  // maupun beda port ditolak karena ia menyamar sebagai
  // tautan relatif same-site.
  if (_isProtocolRelative(value) && !_isSameOrigin(canonicalUri, base)) {
    return null;
  }
  if (sameOriginOnly && !_isSameOrigin(canonicalUri, base)) return null;
  return canonical;
}

String? _canonicalSourceUrl(String url) {
  final canonical = hutatsuExtACanonicalHttpsUrl(url);
  if (canonical == null) return null;
  if (hutatsuExtAIsBlacklistedHost(Uri.parse(canonical).host)) {
    return null;
  }
  return canonical;
}


/// Decode nilai embed/opsi server menjadi URL https absolut,
/// atau null bila ditolak. Menerima: URL https absolut,
/// base64 dari HTML iframe, base64 dari URL https. Menolak
/// javascript:/data:/http:/relatif/# dan base64 bukan URL.
String? hutatsuExtADecodeEmbed(String raw) {
  if (raw.length > hutatsuExtAMaxEmbedLength) return null;
  final value = raw.trim();
  if (value.contains('\\') || _isProtocolRelative(value)) return null;
  // '#' polos dan placeholder ".../#" (server kosong contoh
  // anichin.space) ditolak; fragment berisi kunci (Mega)
  // tetap diterima selama URL https absolut.
  if (value.isEmpty || value.startsWith('#') || value.endsWith('/#')) {
    return null;
  }
  final direct = _canonicalSourceUrl(value);
  if (direct != null) return direct;
  // Bukan URL https absolut langsung: coba base64.
  String decoded;
  try {
    decoded = utf8.decode(base64.decode(base64.normalize(value)));
  } on FormatException {
    return null;
  }
  if (decoded.length > hutatsuExtAMaxEmbedLength) return null;
  final text = decoded.trim();
  if (text.contains('\\') || _isProtocolRelative(text)) return null;
  final decodedUrl = _canonicalSourceUrl(text);
  if (decodedUrl != null) return decodedUrl;
  final doc = html_parser.parseFragment(text);
  final iframe = doc.querySelector('iframe');
  final src = iframe?.attributes['src']?.trim();
  if (src == null || src.contains('\\') || _isProtocolRelative(src)) {
    return null;
  }
  return _canonicalSourceUrl(src);
}

HutatsuExtASourceKind _kindForUrl(String url) {
  final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
  if (path.endsWith('.mp4')) return HutatsuExtASourceKind.directMp4;
  return HutatsuExtASourceKind.embed;
}

/// Daftar/cari: tautan detail + judul + cover terdekat.
List<HutatsuExtAListingItem> hutatsuExtAParseListing(
  String html,
  String baseUrl,
) {
  if (html.length > hutatsuExtAMaxHtmlLength) return const [];
  final base = _parseBase(baseUrl);
  if (base == null) return const [];
  final doc = html_parser.parse(html);
  final items = <HutatsuExtAListingItem>[];
  final seen = <String>{};
  for (final anchor in doc.querySelectorAll('a[href]')) {
    if (items.length >= hutatsuExtAMaxListingItems) break;
    final href = anchor.attributes['href'];
    // Tautan detail wajib origin base (host + port):
    // listing tidak boleh mengantar ke situs/port lain.
    // Cover boleh CDN cross-host, tetap https bersih.
    final url = _resolveHttps(href, base, sameOriginOnly: true);
    if (url == null || !seen.add(url)) continue;
    final title = _capText((anchor.attributes['title'] ?? anchor.text).trim(), 500);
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
  const empty = HutatsuExtADetail(title: '', episodes: []);
  if (html.length > hutatsuExtAMaxHtmlLength) return empty;
  final base = _parseBase(baseUrl);
  if (base == null) return empty;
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
    if (href.contains('/genre') && genres.length < hutatsuExtAMaxGenres) {
      final text = _capText(anchor.text.trim(), 120);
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
    // Tautan episode wajib origin base (host + port).
    final url = _resolveHttps(href, base, sameOriginOnly: true);
    if (url == null) continue;
    final number = int.tryParse(match.group(1)!);
    if (number == null || number < 0 || number > 100000) continue;
    if (episodesByNumber.length >= hutatsuExtAMaxEpisodes &&
        !episodesByNumber.containsKey(number)) {
      continue;
    }
    episodesByNumber.putIfAbsent(
      number,
      () => HutatsuExtAEpisodeLink(
        number: number,
        title: _capText(anchor.text.trim(), 500),
        url: url,
      ),
    );
  }
  final episodes = episodesByNumber.values.toList()
    ..sort((a, b) => a.number.compareTo(b.number));
  return HutatsuExtADetail(
    title: _capText(title, 500),
    coverUrl: _resolveHttps(meta('og:image'), base),
    synopsis: synopsis == null ? null : _capText(synopsis.trim(), 5000),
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
  const emptyEpisode =
      HutatsuExtAEpisode(sources: [], subtitleTracks: []);
  if (html.length > hutatsuExtAMaxHtmlLength) return emptyEpisode;
  final base = _parseBase(baseUrl);
  if (base == null) return emptyEpisode;
  final doc = html_parser.parse(html);
  final sources = <HutatsuExtASource>[];
  final seen = <String>{};

  void add(String? url, String label, [HutatsuExtASourceKind? kind]) {
    if (url == null) return;
    final canonical = _canonicalSourceUrl(url);
    if (canonical == null) return;
    if (sources.length >= hutatsuExtAMaxSources) return;
    if (!seen.add(canonical)) return;
    sources.add(
      HutatsuExtASource(
        kind: kind ?? _kindForUrl(canonical),
        url: canonical,
        label: _capText(label, 120),
        requiresReferer: requiresReferer,
      ),
    );
  }

  // Iframe langsung + hop trembed same-site.
  for (final iframe in doc.querySelectorAll('iframe[src]')) {
    final src = iframe.attributes['src']?.trim() ?? '';
    if (src.contains('trembed=')) {
      add(
        _resolveHttps(src, base, sameOriginOnly: true),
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
    // URL absolut berpola halaman server /v/N/ adalah
    // server-page, bukan embed bebas: wajib origin base
    // (host + port), tidak boleh lolos sebagai embed
    // cross-host/beda port.
    final direct = hutatsuExtACanonicalHttpsUrl(value);
    if (direct != null &&
        _serverPagePath.hasMatch(Uri.parse(direct).path)) {
      if (_isSameOrigin(Uri.parse(direct), base)) {
        add(direct, label, HutatsuExtASourceKind.serverPage);
      }
      continue;
    }
    final decoded = hutatsuExtADecodeEmbed(value);
    if (decoded != null) {
      add(decoded, label);
      continue;
    }
    final resolved = _resolveHttps(value, base, sameOriginOnly: true);
    if (resolved != null &&
        _serverPagePath.hasMatch(Uri.tryParse(resolved)?.path ?? '')) {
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
    if (playerConfigUrls.length >= hutatsuExtAMaxPlayerConfigUrls) break;
    final resolved = _resolveHttps(
      element.attributes['data-player-config-url'],
      base,
      sameOriginOnly: true,
    );
    if (resolved != null && !playerConfigUrls.contains(resolved)) {
      playerConfigUrls.add(resolved);
    }
  }

  // Track subtitle nyata saja.
  final tracks = <HutatsuExtASubtitleTrack>[];
  for (final track in doc.querySelectorAll('track[src]')) {
    if (tracks.length >= hutatsuExtAMaxSubtitleTracks) break;
    final url = _resolveHttps(track.attributes['src'], base);
    if (url == null) continue;
    tracks.add(
      HutatsuExtASubtitleTrack(
        url: url,
        language: _capText(track.attributes['srclang'] ?? '', 35),
        label: _capText(track.attributes['label'] ?? '', 120),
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
  if (jsonRaw.length > hutatsuExtAMaxHtmlLength) return null;
  final base = _parseBase(baseUrl);
  if (base == null) return null;
  Object? decoded;
  try {
    decoded = jsonDecode(jsonRaw);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  final provider = decoded['provider'];
  final embedUrl = decoded['embed_url'];
  if (provider is! String || provider.isEmpty || provider.length > 120) {
    return null;
  }
  if (embedUrl is! String) return null;
  // Relatif/protocol-relative hanya same-host (di dalam
  // _resolveHttps); absolut cross-host wajib https bersih.
  final resolved = _resolveHttps(embedUrl, base);
  if (resolved == null) return null;
  // Path relatif hanya diterima sebagai proxy same-site;
  // URL absolut beda host wajib https bersih (sudah dicek).
  return HutatsuExtASource(
    kind: HutatsuExtASourceKind.apiPlayerConfig,
    url: resolved,
    label: provider,
  );
}
