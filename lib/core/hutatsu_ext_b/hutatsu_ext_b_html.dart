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

import 'package:html/dom.dart' show Element, Node;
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
final RegExp _postIdPattern = RegExp(r'^\d{1,12}$');
final RegExp _tabPattern = RegExp(r'^p(\d{1,3})$');

bool _isValidMuviProTab(String tab) {
  final match = _tabPattern.firstMatch(tab);
  if (match == null) return false;
  final number = int.tryParse(match.group(1)!);
  return number != null && number >= 1 && number <= hutatsuExtBMaxMuviProTabs;
}

class HutatsuExtBMuviProMarker {
  /// Konstruktor memvalidasi postId/tab/ajaxUrl: penanda
  /// yang dibangun manual tidak boleh menyelundupkan nilai
  /// injeksi ke body POST lewat [requests].
  factory HutatsuExtBMuviProMarker({
    required String postId,
    required List<String> tabs,
    required String ajaxUrl,
  }) {
    if (!_postIdPattern.hasMatch(postId)) {
      throw ArgumentError.value(postId, 'postId', 'wajib 1-12 digit');
    }
    if (tabs.isEmpty ||
        tabs.length > hutatsuExtBMaxMuviProTabs ||
        tabs.toSet().length != tabs.length ||
        !tabs.every(_isValidMuviProTab)) {
      throw ArgumentError.value(tabs, 'tabs', 'wajib tab p1..p20 unik');
    }
    final canonical = hutatsuExtBCanonicalHttpsUrl(ajaxUrl);
    if (canonical == null ||
        hutatsuExtBIsBlacklistedHost(Uri.parse(canonical).host)) {
      throw ArgumentError.value(ajaxUrl, 'ajaxUrl', 'wajib https bersih');
    }
    return HutatsuExtBMuviProMarker._(
      postId: postId,
      tabs: List.unmodifiable(tabs),
      ajaxUrl: canonical,
    );
  }

  const HutatsuExtBMuviProMarker._({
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
  /// Konstruktor memvalidasi postId/tab/ajaxUrl supaya
  /// [ajaxBody] tidak bisa diinjeksi field form tambahan
  /// (mis. postId `1&action=jahat`) oleh konstruksi manual.
  factory HutatsuExtBMuviProRequest({
    required String postId,
    required String tab,
    required String ajaxUrl,
  }) {
    if (!_postIdPattern.hasMatch(postId)) {
      throw ArgumentError.value(postId, 'postId', 'wajib 1-12 digit');
    }
    if (!_isValidMuviProTab(tab)) {
      throw ArgumentError.value(tab, 'tab', 'wajib p1..p20');
    }
    final canonical = hutatsuExtBCanonicalHttpsUrl(ajaxUrl);
    if (canonical == null ||
        hutatsuExtBIsBlacklistedHost(Uri.parse(canonical).host)) {
      throw ArgumentError.value(ajaxUrl, 'ajaxUrl', 'wajib https bersih');
    }
    return HutatsuExtBMuviProRequest._(
      postId: postId,
      tab: tab,
      ajaxUrl: canonical,
    );
  }

  const HutatsuExtBMuviProRequest._({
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

/// Kedalaman sarang elemen maksimum yang diterima parser.
/// `Element.text`/`querySelectorAll` package:html berjalan
/// rekursif, jadi HTML bersarang ribuan tingkat (detail
/// 5.000 / listing-episode 20.000 pada review) meledakkan
/// stack. Halaman nyata jauh di bawah batas ini; yang
/// melewatinya ditolak kosong sebelum parse, di semua
/// pintu parser.
const int hutatsuExtBMaxHtmlDepth = 256;

String _capText(String value, int max) {
  if (value.length <= max) return value;
  var end = max;
  // Jangan memotong di tengah pasangan surrogate: sisa
  // surrogate tunggal adalah teks rusak untuk UI/encoder.
  final before = value.codeUnitAt(end - 1);
  final after = value.codeUnitAt(end);
  if (before >= 0xd800 &&
      before <= 0xdbff &&
      after >= 0xdc00 &&
      after <= 0xdfff) {
    end--;
  }
  return value.substring(0, end);
}

const Set<String> _voidElements = {
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'param',
  'source',
  'track',
  'wbr',
};

/// Elemen yang isinya teks mentah/RCDATA: tag di dalamnya
/// bukan elemen DOM, jadi tidak menambah kedalaman.
const Set<String> _rawTextElements = {
  'script',
  'style',
  'xmp',
  'iframe',
  'noembed',
  'noframes',
  // package:html memperlakukan noscript sebagai RAWTEXT.
  'noscript',
  'textarea',
  'title',
};

/// Tag pembuka yang menutup implisit elemen teratas ini
/// (aturan optional-end-tag HTML), supaya daftar `<li>`
/// panjang tanpa `</li>` tidak dihitung bersarang.
const Map<String, Set<String>> _implicitClose = {
  'li': {'li'},
  'dt': {'dt', 'dd'},
  'dd': {'dt', 'dd'},
  'tr': {'td', 'th', 'tr'},
  'td': {'td', 'th'},
  'th': {'td', 'th'},
  'thead': {'td', 'th', 'tr', 'thead', 'tbody', 'tfoot'},
  'tbody': {'td', 'th', 'tr', 'thead', 'tbody', 'tfoot'},
  'tfoot': {'td', 'th', 'tr', 'thead', 'tbody', 'tfoot'},
  'option': {'option'},
  'optgroup': {'option', 'optgroup'},
  'rt': {'rt', 'rp'},
  'rp': {'rt', 'rp'},
  'a': {'a'},
  'button': {'button'},
  'h1': {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'},
  'h2': {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'},
  'h3': {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'},
  'h4': {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'},
  'h5': {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'},
  'h6': {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'},
};

/// Tag blok yang menutup `<p>` terbuka teratas.
const Set<String> _closesParagraph = {
  'address',
  'article',
  'aside',
  'blockquote',
  'details',
  'div',
  'dl',
  'fieldset',
  'figcaption',
  'figure',
  'footer',
  'form',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'header',
  'hgroup',
  'hr',
  'main',
  'menu',
  'nav',
  'ol',
  'p',
  'pre',
  'section',
  'table',
  'ul',
};

bool _inForeignContent(List<String> stack) {
  for (var i = stack.length - 1; i >= 0; i--) {
    final tag = stack[i];
    // Titik integrasi HTML di dalam SVG/MathML: isinya
    // kembali HTML, self-closing tidak lagi dihormati.
    if (tag == 'foreignobject' ||
        tag == 'desc' ||
        tag == 'title' ||
        tag == 'annotation-xml' ||
        tag == 'mi' ||
        tag == 'mo' ||
        tag == 'mn' ||
        tag == 'ms' ||
        tag == 'mtext') {
      return false;
    }
    if (tag == 'svg' || tag == 'math') return true;
  }
  return false;
}

/// Pindai iteratif kedalaman sarang tag mentah, sebelum
/// parse apa pun. Bukan parser kedua: hanya menghitung
/// tumpukan tag terbuka dengan aturan void/raw-text/
/// optional-end-tag/self-closing-asing yang memengaruhi
/// kedalaman DOM, fail-closed melewati
/// [hutatsuExtBMaxHtmlDepth]. Self-closing pada elemen
/// HTML biasa (`<div/>`) TIDAK menutup elemen di parser
/// HTML, jadi di sini pun dihitung terbuka — kalau tidak,
/// `<div/>` berulang melewati guard lalu tetap meledak.
bool _isHtmlDepthSafe(String html) {
  final stack = <String>[];
  final length = html.length;
  var i = 0;
  bool isLetter(int unit) =>
      (unit >= 0x41 && unit <= 0x5a) || (unit >= 0x61 && unit <= 0x7a);
  bool isNameChar(int unit) =>
      isLetter(unit) ||
      (unit >= 0x30 && unit <= 0x39) ||
      unit == 0x2d ||
      unit == 0x3a;
  while (i < length) {
    final lt = html.indexOf('<', i);
    if (lt < 0) break;
    i = lt;
    if (html.startsWith('<!--', i)) {
      final end = html.indexOf('-->', i + 4);
      if (end < 0) return true; // sisa dokumen komentar
      i = end + 3;
      continue;
    }
    if (i + 1 >= length) break;
    final next = html[i + 1];
    if (next == '!' &&
        html.startsWith('<![CDATA[', i) &&
        _inForeignContent(stack)) {
      // CDATA sah hanya di konten asing (SVG/MathML);
      // isinya teks, tag di dalamnya bukan elemen.
      final end = html.indexOf(']]>', i + 9);
      if (end < 0) return true;
      i = end + 3;
      continue;
    }
    if (next == '!' || next == '?') {
      // Doctype / bogus comment (termasuk CDATA di konten
      // HTML): berakhir di '>' pertama.
      final end = html.indexOf('>', i + 2);
      if (end < 0) break;
      i = end + 1;
      continue;
    }
    final isClose = next == '/';
    var j = i + (isClose ? 2 : 1);
    if (j >= length || !isLetter(html.codeUnitAt(j))) {
      i++; // '<' teks biasa
      continue;
    }
    final nameStart = j;
    while (j < length && isNameChar(html.codeUnitAt(j))) {
      j++;
    }
    final name = html.substring(nameStart, j).toLowerCase();
    // Akhir tag menghormati nilai atribut berkuotasi.
    // Kuotasi hanya membuka nilai sesudah '=': apostrof di
    // nilai tak berkuotasi (`title=don't`) adalah isi
    // nilai, bukan pembuka kuotasi yang menelan tag-tag
    // berikutnya dari pindai.
    var quote = 0;
    var k = j;
    while (k < length) {
      final unit = html.codeUnitAt(k);
      if (quote != 0) {
        if (unit == quote) quote = 0;
      } else if (unit == 0x22 || unit == 0x27) {
        var p = k - 1;
        while (p > j && ' \t\n\r\f'.contains(html[p])) {
          p--;
        }
        if (html[p] == '=') quote = unit;
      } else if (unit == 0x3e) {
        break;
      }
      k++;
    }
    if (k >= length) break; // tag tak berakhir: diabaikan parser
    var m = k - 1;
    while (m > j && ' \t\n\r\f'.contains(html[m])) {
      m--;
    }
    final selfClosing = html[m] == '/';
    i = k + 1;
    if (isClose) {
      final index = stack.lastIndexOf(name);
      if (index >= 0) stack.length = index;
      continue;
    }
    if (name == 'plaintext') return true; // sisa dokumen teks
    // Elemen tunggal dokumen/form: pembuka berikutnya
    // diabaikan parser, anaknya tetap di kedalaman sama.
    if ((name == 'html' ||
            name == 'head' ||
            name == 'body' ||
            name == 'form') &&
        stack.contains(name)) {
      continue;
    }
    if (name == 'select' && stack.contains('select')) {
      stack.length = stack.lastIndexOf('select');
      continue;
    }
    final implicit = _implicitClose[name];
    if (implicit != null) {
      while (stack.isNotEmpty && implicit.contains(stack.last)) {
        stack.removeLast();
      }
    }
    if (_closesParagraph.contains(name)) {
      while (stack.isNotEmpty && stack.last == 'p') {
        stack.removeLast();
      }
    }
    if (_voidElements.contains(name)) continue;
    final foreign =
        name == 'svg' || name == 'math' || _inForeignContent(stack);
    if (selfClosing && foreign) continue;
    stack.add(name);
    if (stack.length > hutatsuExtBMaxHtmlDepth) return false;
    if (_rawTextElements.contains(name) &&
        (!foreign || name == 'script' || name == 'style')) {
      // Isi raw-text bukan elemen: lompat ke tag penutupnya
      // (atau akhir dokumen bila tidak ada).
      var searchFrom = i;
      var found = -1;
      while (true) {
        final candidate = html.indexOf('</', searchFrom);
        if (candidate < 0) break;
        final nameEnd = candidate + 2 + name.length;
        if (nameEnd < length &&
            html.substring(candidate + 2, nameEnd).toLowerCase() == name &&
            ' \t\n\r\f/>'.contains(html[nameEnd])) {
          found = candidate;
          break;
        }
        searchFrom = candidate + 2;
      }
      if (found < 0) return true;
      i = found;
    }
  }
  return true;
}

/// Cek kedalaman DOM hasil parse, iteratif dengan tumpukan
/// eksplisit. Pra-pindai teks adalah perkiraan (mode
/// penyisipan select/table/frameset bisa membuat tafsir
/// tag mentah menyimpang dari DOM); cek ini yang persis,
/// dan berjalan sebelum operasi rekursif apa pun
/// (`querySelectorAll`, `Element.text`) menyentuh pohon.
bool _isDomDepthSafe(Node root) {
  final stack = <(Node, int)>[(root, 0)];
  while (stack.isNotEmpty) {
    final (node, depth) = stack.removeLast();
    if (depth > hutatsuExtBMaxHtmlDepth) return false;
    for (final child in node.nodes) {
      stack.add((child, depth + 1));
    }
  }
  return true;
}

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
    {bool sameOriginOnly = false, bool allowProtocolRelative = false}) {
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
    // Cover CDN boleh protocol-relative cross-host: bentuk
    // persis `//host/...` dinaikkan ke https lalu melewati
    // kanonik/blacklist yang sama. Bentuk miring lain
    // (`////`, `/\`, `\\`) tetap ditolak di bawah.
    if (allowProtocolRelative && !sameOriginOnly) {
      if (!value.startsWith('//') || value.startsWith('///')) {
        return null;
      }
      final canonical = hutatsuExtBCanonicalHttpsUrl('https:$value');
      if (canonical == null) return null;
      if (hutatsuExtBIsBlacklistedHost(Uri.parse(canonical).host)) {
        return null;
      }
      return canonical;
    }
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
  if (!_isHtmlDepthSafe(text)) return null;
  final doc = html_parser.parseFragment(text);
  if (!_isDomDepthSafe(doc)) return null;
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
  if (!_isHtmlDepthSafe(html)) return const [];
  final base = _parseBase(baseUrl);
  if (base == null) return const [];
  final doc = html_parser.parse(html);
  if (!_isDomDepthSafe(doc)) return const [];
  final items = <HutatsuExtBListingItem>[];
  final seen = <String>{};
  for (final anchor in doc.querySelectorAll('a[href]')) {
    if (items.length >= hutatsuExtBMaxListingItems) break;
    final url =
        _resolveHttps(anchor.attributes['href'], base, sameOriginOnly: true);
    if (url == null) continue;
    final title =
        _capText((anchor.attributes['title'] ?? anchor.text).trim(), 500);
    // Judul kosong tidak menandai URL terlihat: tautan
    // berjudul ke URL yang sama sesudahnya tetap diambil.
    if (title.isEmpty || !seen.add(url)) continue;
    final img =
        anchor.querySelector('img') ?? anchor.parent?.querySelector('img');
    // Placeholder `data:`/kosong di src tidak memblokir
    // data-src nyata; cover CDN protocol-relative diterima.
    final cover = _resolveHttps(
          img?.attributes['src'],
          base,
          allowProtocolRelative: true,
        ) ??
        _resolveHttps(
          img?.attributes['data-src'],
          base,
          allowProtocolRelative: true,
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
final RegExp _dataEpisodeNumber = RegExp(r'^\d{1,6}$');

HutatsuExtBDetail hutatsuExtBParseDetail(String html, String baseUrl) {
  const empty = HutatsuExtBDetail(title: '', episodes: []);
  if (html.length > hutatsuExtBMaxHtmlLength) return empty;
  if (!_isHtmlDepthSafe(html)) return empty;
  final base = _parseBase(baseUrl);
  if (base == null) return empty;
  final doc = html_parser.parse(html);
  if (!_isDomDepthSafe(doc)) return empty;
  String? meta(String property) => doc
      .querySelector('meta[property="$property"]')
      ?.attributes['content']
      ?.trim();
  final h1Title = doc.querySelector('h1')?.text.trim() ?? '';
  final title = h1Title.isNotEmpty ? h1Title : (meta('og:title') ?? '');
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
      // Metode hanya dari tautan watch same-origin: tautan
      // cross-origin tidak boleh mengotori serverMethods
      // (dan menghidupkan pembangunan URL data-episode).
      if (_resolveHttps(href, base, sameOriginOnly: true) != null) {
        methods.add(watch.group(1)!);
        addEpisode(int.tryParse(watch.group(2)!), anchor.text, href);
      }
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
      // Digit desimal murni saja: int.tryParse menerima
      // hex `0x2`/tanda `+2` yang bukan nomor episode sah.
      final rawNumber = element.attributes['data-episode'] ?? '';
      if (!_dataEpisodeNumber.hasMatch(rawNumber)) continue;
      final number = int.tryParse(rawNumber);
      addEpisode(
        number,
        element.text,
        // Slug terdekode dari pathSegments: `?`/`#`/`/` hasil
        // %3F/%23/%2F wajib di-encode ulang, bukan merusak
        // URL watch menjadi query/fragment/segmen baru.
        '/watch-$method/${Uri.encodeComponent(slug)}/$number',
      );
    }
  }
  final episodes = episodesByNumber.values.toList()
    ..sort((a, b) => a.number.compareTo(b.number));
  return HutatsuExtBDetail(
    title: _capText(title, 500),
    coverUrl: _resolveHttps(meta('og:image'), base,
        allowProtocolRelative: true),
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
  if (!_isHtmlDepthSafe(html)) return null;
  final base = _parseBase(baseUrl);
  if (base == null) return null;
  final doc = html_parser.parse(html);
  if (!_isDomDepthSafe(doc)) return null;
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
  if (!_isHtmlDepthSafe(html)) return emptyEpisode;
  final base = _parseBase(baseUrl);
  if (base == null) return emptyEpisode;
  final doc = html_parser.parse(html);
  if (!_isDomDepthSafe(doc)) return emptyEpisode;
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
    // Bunny hanya bila PATH berakhir bunny.php: embed
    // listeamed yang query-nya menyebut bunny.php adalah
    // embed biasa, bukan HLS drakor yang gagal decode.
    final srcPath = Uri.tryParse(src)?.path ?? '';
    if (srcPath.endsWith('bunny.php')) {
      final hls = hutatsuExtBDecodeDrakorHls(src, baseUrl);
      if (hls != null) {
        add(hls, 'drakor-hls', HutatsuExtBSourceKind.hls);
        continue;
      }
      // Fallback embed hanya untuk iframe absolut
      // cross-origin (permukaan embed umum); bunny
      // same-origin yang gagal decode tidak jadi sumber.
      final srcHost =
          hutatsuExtBNormalizeHost(Uri.tryParse(src)?.host ?? '');
      if (srcHost == null || srcHost == base.host) continue;
    }
    add(hutatsuExtBDecodeEmbed(src), 'embed');
  }

  // data-embed putarin (bioskopkeren) + data-src non-img.
  for (final element in doc.querySelectorAll('[data-embed], [data-src]')) {
    if (element.localName == 'img') continue;
    // Atribut kosong tidak memblokir atribut berikutnya.
    final dataEmbed = element.attributes['data-embed']?.trim() ?? '';
    final raw = dataEmbed.isNotEmpty
        ? dataEmbed
        : (element.attributes['data-src'] ?? '');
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
