/// Parser fixture klaster B: rantai daftar/cari → detail →
/// episode/server film+drakor dari HTML yang sudah diambil
/// pemanggil.
///
/// Dart murni, nol network, nol konten nyata di test (fixture
/// buatan sendiri domain .example). Pola dari inspeksi
/// 15 Des 2026: MuviPro-ajax (`#muvipro_player_content_id`
/// + tab Server, body POST admin-ajax dibangun di sini,
/// pemanggil yang mengirim — belum diuji live), idlix
/// iframe listeamed langsung, bioskopkeren `data-embed`
/// putarin, kitanonton2 `data-iframe` base64 Abyss (server
/// IP mentah ditolak), drakorid iframe
/// `player/bunny.php?v=base64(HLS bertoken)`.
///
/// Fail-closed per sumber: embed hasil decode wajib URL
/// https absolut bersih bukan blacklist/privat/IP;
/// javascript:/data:/http:/relatif/# ditolak. Track subtitle
/// hanya yang nyata ada di HTML (`<track>`/tautan file
/// .vtt/.srt) — tidak mengarang file; UI softsub kitanonton
/// dengan href kosong hanya ditandai, bukan jadi track.
library;

import 'dart:convert';

import 'package:html/dom.dart' show Element;
import 'package:html/parser.dart' as html_parser;

import 'hutatsu_ext_b_catalog.dart';
import 'hutatsu_ext_b_url.dart';

class HutatsuExtBListingItem {
  const HutatsuExtBListingItem({
    required this.title,
    required this.url,
    this.coverUrl,
    this.year,
  });

  final String title;
  final String url;
  final String? coverUrl;
  final int? year;
}

class HutatsuExtBEpisodeLink {
  const HutatsuExtBEpisodeLink({
    required this.number,
    required this.title,
    required this.url,
  });

  final int number;
  final String title;
  final String url;
}

class HutatsuExtBDetail {
  const HutatsuExtBDetail({
    required this.title,
    required this.episodes,
    this.coverUrl,
    this.synopsis,
    this.genres = const [],
    this.year,
    this.durationMinutes,
    this.playUrl,
    this.serverMethods = const [],
  });

  final String title;
  final String? coverUrl;
  final String? synopsis;
  final List<String> genres;
  final int? year;
  final int? durationMinutes;

  /// Halaman play terpisah same-origin (kitanonton2
  /// `/<slug>/play`), bila terlihat.
  final String? playUrl;

  /// Metode server drakorid yang terlihat (`lite`/`max`/
  /// `fast` dari `pageNonton('<metode>')` atau tautan
  /// `/watch-<metode>/...`).
  final List<String> serverMethods;
  final List<HutatsuExtBEpisodeLink> episodes;
}

enum HutatsuExtBSourceKind {
  /// HLS langsung `.m3u8` (drakorid, bertoken+expiry:
  /// ambil segar, jangan cache lama).
  hls,
  directMp4,

  /// Embed pihak ketiga (listeamed/putarin/Abyss): URL
  /// terbukti, isi/HLS di dalamnya belum terbukti.
  embed,
}

class HutatsuExtBSource {
  const HutatsuExtBSource({
    required this.kind,
    required this.url,
    required this.label,
    this.requiresReferer = false,
  });

  final HutatsuExtBSourceKind kind;
  final String url;
  final String label;
  final bool requiresReferer;

  String get host => Uri.tryParse(url)?.host ?? '';
}

class HutatsuExtBSubtitleTrack {
  const HutatsuExtBSubtitleTrack({
    required this.url,
    required this.language,
    required this.label,
  });

  final String url;
  final String language;
  final String label;
}

/// Penanda MuviPro-ajax di halaman film/episode: satu
/// post_id + daftar tab server. [requests] adalah body POST
/// siap kirim ke [ajaxUrl] same-origin; parser tidak
/// mengirim apa pun dan mekanisme POST ini belum diuji live
/// (inspeksi GET-only: GET admin-ajax menjawab 0 byte).
class HutatsuExtBMuviProMarker {
  const HutatsuExtBMuviProMarker({
    required this.postId,
    required this.tabs,
    required this.ajaxUrl,
  });

  final String postId;

  /// Tab server terurut (`p1`..`pN`), terbatas jumlahnya.
  final List<String> tabs;
  final String ajaxUrl;

  List<HutatsuExtBMuviProRequest> get requests => [
        for (final tab in tabs)
          HutatsuExtBMuviProRequest(
            postId: postId,
            tab: tab,
            ajaxUrl: ajaxUrl,
          ),
      ];
}

class HutatsuExtBMuviProRequest {
  const HutatsuExtBMuviProRequest({
    required this.postId,
    required this.tab,
    required this.ajaxUrl,
  });

  final String postId;
  final String tab;
  final String ajaxUrl;

  /// Body form persis pola tema MuviPro `ajax-player.js`
  /// (dibaca saat inspeksi, tanpa nonce/token/cookie).
  String get ajaxBody =>
      'action=muvipro_player_content&tab=$tab&post_id=$postId';
}

class HutatsuExtBEpisode {
  const HutatsuExtBEpisode({
    required this.sources,
    required this.subtitleTracks,
    this.muviPro,
    this.softsubUiDetected = false,
  });

  final List<HutatsuExtBSource> sources;

  /// Hanya track nyata; kosong berarti tidak ada file
  /// subtitle terpisah (keadaan semua situs klaster B
  /// menurut inspeksi).
  final List<HutatsuExtBSubtitleTrack> subtitleTracks;

  /// Penanda MuviPro-ajax bila halaman belum memuat sumber
  /// langsung: pemanggil POST lalu parse responsnya dengan
  /// [hutatsuExtBParseMuviProResponse].
  final HutatsuExtBMuviProMarker? muviPro;

  /// UI softsub terlihat (kitanonton2 `#pilsub`/tombol SUB)
  /// tanpa URL file nyata: mekanisme ada, file belum
  /// terbukti — jangan dikarang jadi track.
  final bool softsubUiDetected;
}

/// Batas parser: HTML raksasa dan daftar item tak berujung
/// ditolak/dipotong fail-closed, bukan diproses sampai
/// memori habis. HTML klaster B terberat saat inspeksi
/// 379 KB, batas 2 MiB memberi ruang tanpa membuka banjir.
const int hutatsuExtBMaxHtmlLength = 2 * 1024 * 1024;
const int hutatsuExtBMaxListingItems = 200;
const int hutatsuExtBMaxEpisodes = 500;
const int hutatsuExtBMaxGenres = 50;
const int hutatsuExtBMaxSources = 100;
const int hutatsuExtBMaxSubtitleTracks = 50;
const int hutatsuExtBMaxMuviProTabs = 20;
const int hutatsuExtBMaxEmbedLength = 16384;

String _capText(String value, int max) =>
    value.length <= max ? value : value.substring(0, max);

/// Base URL pemanggil wajib https kanonik bersih dan bukan
/// blacklist/privat; base rusak menghasilkan parser kosong,
/// bukan crash (tryParse di semua pintu).
Uri? _parseBase(String baseUrl) {
  final canonical = hutatsuExtBCanonicalHttpsUrl(baseUrl);
  if (canonical == null) return null;
  final uri = Uri.tryParse(canonical);
  if (uri == null || hutatsuExtBIsBlacklistedHost(uri.host)) return null;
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
  if (value.length > hutatsuExtBMaxUrlLength) return null;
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
    final host = hutatsuExtBNormalizeHost(rawHost);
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
  final canonical = hutatsuExtBCanonicalHttpsUrl(uri.toString());
  if (canonical == null) return null;
  final canonicalUri = Uri.parse(canonical);
  if (hutatsuExtBIsBlacklistedHost(canonicalUri.host)) return null;
  if (_isProtocolRelative(value) && !_isSameOrigin(canonicalUri, base)) {
    return null;
  }
  if (sameOriginOnly && !_isSameOrigin(canonicalUri, base)) return null;
  return canonical;
}

String? _canonicalSourceUrl(String url) {
  final canonical = hutatsuExtBCanonicalHttpsUrl(url);
  if (canonical == null) return null;
  if (hutatsuExtBIsBlacklistedHost(Uri.parse(canonical).host)) {
    return null;
  }
  return canonical;
}

/// Decode nilai embed menjadi URL https absolut, atau null
/// bila ditolak. Menerima: URL https absolut, base64 dari
/// URL https (Abyss `data-iframe`), base64 dari HTML iframe.
/// Menolak javascript:/data:/http:/relatif/#, base64 bukan
/// URL, dan host IP literal (server kedua kitanonton2).
String? hutatsuExtBDecodeEmbed(String raw) {
  if (raw.length > hutatsuExtBMaxEmbedLength) return null;
  final value = raw.trim();
  if (value.contains('\\') || _isProtocolRelative(value)) return null;
  if (value.isEmpty || value.startsWith('#') || value.endsWith('/#')) {
    return null;
  }
  final direct = _canonicalSourceUrl(value);
  if (direct != null) return direct;
  String decoded;
  try {
    decoded = utf8.decode(base64.decode(base64.normalize(value)));
  } on FormatException {
    return null;
  }
  if (decoded.length > hutatsuExtBMaxEmbedLength) return null;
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

/// HLS drakorid dari iframe `player/bunny.php?c=..&v=base64`:
/// `v` terdecode wajib URL https `.m3u8` bersih (token +
/// expires di query dipertahankan apa adanya). Bentuk lain
/// (http, IP, blacklist, bukan m3u8, base64 rusak) ditolak.
String? hutatsuExtBDecodeDrakorHls(String iframeSrc, String baseUrl) {
  final base = _parseBase(baseUrl);
  if (base == null) return null;
  final resolved = _resolveHttps(iframeSrc, base, sameOriginOnly: true);
  if (resolved == null) return null;
  final uri = Uri.parse(resolved);
  if (!uri.path.endsWith('bunny.php')) return null;
  final encoded = uri.queryParameters['v'];
  if (encoded == null ||
      encoded.isEmpty ||
      encoded.length > hutatsuExtBMaxEmbedLength) {
    return null;
  }
  String decoded;
  try {
    decoded = utf8.decode(base64.decode(base64.normalize(encoded)));
  } on FormatException {
    return null;
  }
  final canonical = _canonicalSourceUrl(decoded.trim());
  if (canonical == null) return null;
  if (!Uri.parse(canonical).path.toLowerCase().endsWith('.m3u8')) {
    return null;
  }
  return canonical;
}

HutatsuExtBSourceKind _kindForUrl(String url) {
  final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
  if (path.endsWith('.m3u8')) return HutatsuExtBSourceKind.hls;
  if (path.endsWith('.mp4')) return HutatsuExtBSourceKind.directMp4;
  return HutatsuExtBSourceKind.embed;
}

final RegExp _yearInText = RegExp(r'\b(19\d{2}|20\d{2})\b');

int? _yearFrom(String? text) {
  if (text == null) return null;
  final match = _yearInText.firstMatch(text);
  if (match == null) return null;
  final year = int.tryParse(match.group(1)!);
  if (year == null || year < 1900 || year > 2100) return null;
  return year;
}

/// Daftar/cari: tautan detail same-origin + judul + cover
/// terdekat (cover boleh CDN cross-host, tetap https bersih).
List<HutatsuExtBListingItem> hutatsuExtBParseListing(
  String html,
  String baseUrl,
) {
  if (html.length > hutatsuExtBMaxHtmlLength) return const [];
  final base = _parseBase(baseUrl);
  if (base == null) return const [];
  final doc = html_parser.parse(html);
  final items = <HutatsuExtBListingItem>[];
  final seen = <String>{};
  for (final anchor in doc.querySelectorAll('a[href]')) {
    if (items.length >= hutatsuExtBMaxListingItems) break;
    final url =
        _resolveHttps(anchor.attributes['href'], base, sameOriginOnly: true);
    if (url == null || !seen.add(url)) continue;
    final title =
        _capText((anchor.attributes['title'] ?? anchor.text).trim(), 500);
    if (title.isEmpty) continue;
    final img =
        anchor.querySelector('img') ?? anchor.parent?.querySelector('img');
    final cover = _resolveHttps(
      img?.attributes['src'] ?? img?.attributes['data-src'],
      base,
    );
    items.add(
      HutatsuExtBListingItem(
        title: title,
        url: url,
        coverUrl: cover,
        year: _yearFrom(title) ?? _yearFrom(url),
      ),
    );
  }
  return items;
}

final RegExp _episodeInPath =
    RegExp(r'episode[- ](\d+)', caseSensitive: false);
final RegExp _watchPath =
    RegExp(r'/watch-(lite|max|fast)/[^/]+/(\d+)');
final RegExp _pageNonton = RegExp(r"""pageNonton\(\s*['"](\w+)['"]\s*\)""");
final RegExp _durationText =
    RegExp(r'(\d{1,4})\s*(?:min|menit)\b', caseSensitive: false);

HutatsuExtBDetail hutatsuExtBParseDetail(String html, String baseUrl) {
  const empty = HutatsuExtBDetail(title: '', episodes: []);
  if (html.length > hutatsuExtBMaxHtmlLength) return empty;
  final base = _parseBase(baseUrl);
  if (base == null) return empty;
  final doc = html_parser.parse(html);
  String? meta(String property) => doc
      .querySelector('meta[property="$property"]')
      ?.attributes['content']
      ?.trim();
  final title = doc.querySelector('h1')?.text.trim() ?? meta('og:title') ?? '';
  final synopsis = meta('og:description') ??
      doc.querySelector('meta[name="description"]')?.attributes['content'];
  final genres = <String>{};
  for (final anchor in doc.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href'] ?? '';
    if ((href.contains('/genre') ||
            href.contains('/category/') ||
            href.contains('/kategori/')) &&
        genres.length < hutatsuExtBMaxGenres) {
      final text = _capText(anchor.text.trim(), 120);
      if (text.isNotEmpty) genres.add(text);
    }
  }
  final bodyText = doc.body?.text ?? '';
  final durationMatch = _durationText.firstMatch(bodyText);
  final duration = durationMatch == null
      ? null
      : int.tryParse(durationMatch.group(1)!);
  final methods = <String>{};
  for (final match in _pageNonton.allMatches(html)) {
    final method = match.group(1)!;
    if (method == 'lite' || method == 'max' || method == 'fast') {
      methods.add(method);
    }
  }
  String? playUrl;
  final episodesByNumber = <int, HutatsuExtBEpisodeLink>{};
  void addEpisode(int? number, String label, String? href) {
    if (number == null || number < 0 || number > 100000) return;
    final url = _resolveHttps(href, base, sameOriginOnly: true);
    if (url == null) return;
    if (episodesByNumber.length >= hutatsuExtBMaxEpisodes &&
        !episodesByNumber.containsKey(number)) {
      return;
    }
    episodesByNumber.putIfAbsent(
      number,
      () => HutatsuExtBEpisodeLink(
        number: number,
        title: _capText(label.trim(), 500),
        url: url,
      ),
    );
  }

  for (final anchor in doc.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href'] ?? '';
    final watch = _watchPath.firstMatch(href);
    if (watch != null) {
      methods.add(watch.group(1)!);
      addEpisode(int.tryParse(watch.group(2)!), anchor.text, href);
      continue;
    }
    final episode = _episodeInPath.firstMatch(href);
    if (episode != null) {
      addEpisode(int.tryParse(episode.group(1)!), anchor.text, href);
      continue;
    }
    // Halaman play kitanonton2: /<slug>/play(/) same-origin.
    if (playUrl == null &&
        (href.endsWith('/play') || href.endsWith('/play/'))) {
      playUrl = _resolveHttps(href, base, sameOriginOnly: true);
    }
  }
  // Pemilih episode drakorid: data-episode="1..N" tanpa href
  // episode; URL watch dibangun hanya bila metode terlihat
  // dan slug terbaca dari base path /nonton/<slug>/.
  final baseSegments =
      base.pathSegments.where((s) => s.isNotEmpty).toList();
  if (methods.isNotEmpty &&
      baseSegments.length >= 2 &&
      baseSegments.first == 'nonton') {
    final slug = baseSegments[1];
    final method = methods.first;
    for (final element in doc.querySelectorAll('[data-episode]')) {
      final number =
          int.tryParse(element.attributes['data-episode'] ?? '');
      addEpisode(
        number,
        element.text,
        '/watch-$method/$slug/$number',
      );
    }
  }
  final episodes = episodesByNumber.values.toList()
    ..sort((a, b) => a.number.compareTo(b.number));
  return HutatsuExtBDetail(
    title: _capText(title, 500),
    coverUrl: _resolveHttps(meta('og:image'), base),
    synopsis: synopsis == null ? null : _capText(synopsis.trim(), 5000),
    genres: genres.toList(),
    year: _yearFrom(title) ?? _yearFrom(base.path),
    durationMinutes:
        (duration != null && duration > 0 && duration <= 10000)
            ? duration
            : null,
    playUrl: playUrl,
    serverMethods: methods.toList()..sort(),
    episodes: episodes,
  );
}

final RegExp _postIdPattern = RegExp(r'^\d{1,12}$');
final RegExp _tabPattern = RegExp(r'^p(\d{1,3})$');

/// Penanda MuviPro-ajax: kontainer
/// `#muvipro_player_content_id[data-id=<post_id>]` + tab
/// `#p1..#pN`. post_id bukan digit, tab rusak, atau ajaxUrl
/// bukan same-origin menghasilkan null (fail-closed), bukan
/// request karangan. Tanpa tab terlihat, `p1` tunggal adalah
/// pola tema (Server 1 selalu ada bila kontainer ada).
HutatsuExtBMuviProMarker? hutatsuExtBParseMuviPro(
  String html,
  String baseUrl,
) {
  if (html.length > hutatsuExtBMaxHtmlLength) return null;
  final base = _parseBase(baseUrl);
  if (base == null) return null;
  final doc = html_parser.parse(html);
  final container = doc.querySelector('#muvipro_player_content_id');
  final postId = container?.attributes['data-id']?.trim() ?? '';
  if (!_postIdPattern.hasMatch(postId)) return null;
  final tabNumbers = <int>{};
  // Tab hanya yang di dalam kontainer atau berkelas
  // tab-content-ajax: id pN acak di halaman (iklan/widget)
  // bukan tab server MuviPro.
  final tabElements = <Element>{
    ...?container?.querySelectorAll('[id]'),
    ...doc.querySelectorAll('.tab-content-ajax[id]'),
  };
  for (final element in tabElements) {
    final match = _tabPattern.firstMatch(element.attributes['id'] ?? '');
    if (match == null) continue;
    final number = int.tryParse(match.group(1)!);
    if (number == null || number < 1 || number > hutatsuExtBMaxMuviProTabs) {
      continue;
    }
    tabNumbers.add(number);
  }
  final tabs = tabNumbers.isEmpty
      ? const ['p1']
      : (tabNumbers.toList()..sort()).map((n) => 'p$n').toList();
  final ajaxUrl = _resolveHttps(
    '/wp-admin/admin-ajax.php',
    base,
    sameOriginOnly: true,
  );
  if (ajaxUrl == null) return null;
  return HutatsuExtBMuviProMarker(
    postId: postId,
    tabs: tabs,
    ajaxUrl: ajaxUrl,
  );
}

HutatsuExtBEpisode hutatsuExtBParseEpisode(
  String html,
  String baseUrl, {
  bool requiresReferer = false,
}) {
  const emptyEpisode =
      HutatsuExtBEpisode(sources: [], subtitleTracks: []);
  if (html.length > hutatsuExtBMaxHtmlLength) return emptyEpisode;
  final base = _parseBase(baseUrl);
  if (base == null) return emptyEpisode;
  final doc = html_parser.parse(html);
  final sources = <HutatsuExtBSource>[];
  final seen = <String>{};

  void add(String? url, String label, [HutatsuExtBSourceKind? kind]) {
    if (url == null) return;
    final canonical = _canonicalSourceUrl(url);
    if (canonical == null) return;
    if (sources.length >= hutatsuExtBMaxSources) return;
    if (!seen.add(canonical)) return;
    sources.add(
      HutatsuExtBSource(
        kind: kind ?? _kindForUrl(canonical),
        url: canonical,
        label: _capText(label, 120),
        requiresReferer: requiresReferer,
      ),
    );
  }

  String labelOf(String fallback, String? text) {
    final trimmed = (text ?? '').trim();
    return trimmed.isEmpty ? fallback : trimmed;
  }

  // Iframe langsung: listeamed (idlix), bunny.php drakorid
  // (base64 HLS), embed lain. Relatif/# ditolak kecuali
  // bunny.php same-origin yang didekode jadi HLS.
  for (final iframe in doc.querySelectorAll('iframe[src]')) {
    final src = iframe.attributes['src']?.trim() ?? '';
    if (src.contains('bunny.php')) {
      add(
        hutatsuExtBDecodeDrakorHls(src, baseUrl),
        'drakor-hls',
        HutatsuExtBSourceKind.hls,
      );
      continue;
    }
    add(hutatsuExtBDecodeEmbed(src), 'embed');
  }

  // data-embed putarin (bioskopkeren) + data-src non-img.
  for (final element in doc.querySelectorAll('[data-embed], [data-src]')) {
    if (element.localName == 'img') continue;
    final raw = element.attributes['data-embed'] ??
        element.attributes['data-src'] ??
        '';
    add(hutatsuExtBDecodeEmbed(raw), labelOf('data-embed', element.text));
  }

  // data-iframe base64 Abyss (kitanonton2); label server/
  // kualitas dari teks elemen bila ada. IP mentah ditolak
  // di decode (host IP literal tidak ternormalisasi).
  for (final element in doc.querySelectorAll('[data-iframe]')) {
    final raw = element.attributes['data-iframe'] ?? '';
    add(
      hutatsuExtBDecodeEmbed(raw),
      labelOf('server', element.attributes['data-label'] ?? element.text),
    );
  }

  for (final element in doc.querySelectorAll('video[src], source[src]')) {
    add(hutatsuExtBDecodeEmbed(element.attributes['src'] ?? ''), 'video');
  }

  // Track subtitle nyata saja: <track> + tautan file
  // .vtt/.srt. Href kosong UI softsub tidak jadi track.
  final tracks = <HutatsuExtBSubtitleTrack>[];
  final seenTracks = <String>{};
  void addTrack(String? raw, String language, String label) {
    if (tracks.length >= hutatsuExtBMaxSubtitleTracks) return;
    final url = _resolveHttps(raw, base);
    if (url == null || !seenTracks.add(url)) return;
    final path = Uri.parse(url).path.toLowerCase();
    if (!path.endsWith('.vtt') && !path.endsWith('.srt')) return;
    tracks.add(
      HutatsuExtBSubtitleTrack(
        url: url,
        language: _capText(language, 35),
        label: _capText(label, 120),
      ),
    );
  }

  for (final track in doc.querySelectorAll('track[src]')) {
    addTrack(
      track.attributes['src'],
      track.attributes['srclang'] ?? '',
      track.attributes['label'] ?? '',
    );
  }
  for (final anchor in doc.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href'] ?? '';
    final lower = href.toLowerCase();
    if (lower.contains('.vtt') || lower.contains('.srt')) {
      addTrack(href, '', anchor.text);
    }
  }

  final softsubUi = doc.querySelector('#pilsub') != null ||
      doc.querySelector('[data-softsub]') != null ||
      doc.querySelector('.softsub') != null;

  return HutatsuExtBEpisode(
    sources: sources,
    subtitleTracks: tracks,
    muviPro: hutatsuExtBParseMuviPro(html, baseUrl),
    softsubUiDetected: softsubUi,
  );
}

/// Respons POST MuviPro-ajax: HTML berisi iframe sumber.
/// Sama fail-closed-nya dengan halaman episode; respons
/// kosong (pola GET 0 byte) menghasilkan nol sumber.
HutatsuExtBEpisode hutatsuExtBParseMuviProResponse(
  String html,
  String baseUrl, {
  bool requiresReferer = false,
}) {
  if (html.trim().isEmpty) {
    return const HutatsuExtBEpisode(sources: [], subtitleTracks: []);
  }
  return hutatsuExtBParseEpisode(
    html,
    baseUrl,
    requiresReferer: requiresReferer,
  );
}
