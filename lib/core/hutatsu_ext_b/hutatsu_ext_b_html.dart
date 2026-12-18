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
final RegExp _tabPattern = RegExp(r'^p([1-9]\d?)$');

/// ajaxUrl manual wajib endpoint admin-ajax persis tanpa
/// query/fragment: konstruktor tidak punya base untuk cek
/// same-origin, jadi URL bebas host+query tidak boleh
/// menyelundupkan tujuan POST lain lewat penanda manual.
bool _isValidAjaxUrl(String canonical) {
  final uri = Uri.parse(canonical);
  return uri.path == '/wp-admin/admin-ajax.php' &&
      !uri.hasQuery &&
      !uri.hasFragment;
}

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
        !_isValidAjaxUrl(canonical) ||
        hutatsuExtBIsBlacklistedHost(Uri.parse(canonical).host)) {
      throw ArgumentError.value(
        ajaxUrl,
        'ajaxUrl',
        'wajib https bersih path /wp-admin/admin-ajax.php tanpa query',
      );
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
        !_isValidAjaxUrl(canonical) ||
        hutatsuExtBIsBlacklistedHost(Uri.parse(canonical).host)) {
      throw ArgumentError.value(
        ajaxUrl,
        'ajaxUrl',
        'wajib https bersih path /wp-admin/admin-ajax.php tanpa query',
      );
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

/// Elemen void HTML: tidak pernah masuk tumpukan.
const Set<String> _voidElements = {
  'area', 'base', 'basefont', 'bgsound', 'br', 'col', 'embed', 'frame',
  'hr', 'image', 'img', 'input', 'isindex', 'keygen', 'link', 'meta',
  'param', 'source', 'track', 'wbr',
};

/// Elemen raw-text/RCDATA di konten HTML: isinya teks,
/// tag di dalamnya bukan elemen DOM. Di konten asing
/// (SVG/MathML) elemen-elemen ini BUKAN raw-text.
const Set<String> _rawTextElements = {
  'script', 'style', 'xmp', 'iframe', 'noembed', 'noframes', 'noscript',
  'textarea', 'title',
};

/// Elemen formatting: masuk daftar active formatting,
/// bisa direkonstruksi (diklon) sesudah ditutup paksa
/// oleh tag penutup blok, menumbuhkan kedalaman DOM
/// tanpa tag pembuka baru di teks sumber.
const Set<String> _formattingElements = {
  'a', 'b', 'big', 'code', 'em', 'font', 'i', 'nobr', 's', 'small',
  'strike', 'strong', 'tt', 'u',
};

/// Kategori "special" HTML: tag penutup generik yang
/// harus melewati elemen special tidak cocok diabaikan
/// parser (mis. `</span>` di bawah `<div>`).
const Set<String> _specialElements = {
  'address', 'applet', 'area', 'article', 'aside', 'base', 'basefont',
  'bgsound', 'blockquote', 'body', 'br', 'button', 'caption', 'center',
  'col', 'colgroup', 'dd', 'details', 'dir', 'div', 'dl', 'dt', 'embed',
  'fieldset', 'figcaption', 'figure', 'footer', 'form', 'frame',
  'frameset', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'head', 'header',
  'hgroup', 'hr', 'html', 'iframe', 'img', 'input', 'isindex', 'li',
  'link', 'listing', 'main', 'marquee', 'menu', 'meta', 'nav', 'noembed',
  'noframes', 'noscript', 'object', 'ol', 'p', 'param', 'plaintext', 'pre',
  'script', 'search', 'section', 'select', 'source', 'style', 'summary',
  'table', 'tbody', 'td', 'template', 'textarea', 'tfoot', 'th', 'thead',
  'title', 'tr', 'track', 'ul', 'wbr', 'xmp', 'mi', 'mo', 'mn', 'ms',
  'mtext', 'annotation-xml', 'foreignobject', 'desc',
};

/// Batas scope bawaan: tag penutup blok di dalam elemen
/// ini tidak menutup elemen di bawahnya (trik
/// select/table/caption/foreignObject `</div>`).
const Set<String> _scopeBarriers = {
  'applet', 'caption', 'html', 'table', 'td', 'th', 'marquee', 'object',
  'template', 'foreignobject', 'desc', 'title', 'mi', 'mo', 'mn', 'ms',
  'mtext', 'annotation-xml',
};

/// Tag penutup blok spesifik: ditutup bila dalam scope.
const Set<String> _specificEndTags = {
  'address', 'article', 'aside', 'blockquote', 'button', 'center',
  'details', 'dialog', 'dir', 'div', 'dl', 'fieldset', 'figcaption',
  'figure', 'footer', 'header', 'hgroup', 'listing', 'main', 'menu', 'nav',
  'ol', 'pre', 'search', 'section', 'summary', 'ul',
};

/// Tag pembuka blok yang menutup `<p>` dalam button scope.
/// `table` TIDAK di sini: `<table>` hanya menutup `<p>`
/// bila dokumen bukan quirks (no-quirks/limited-quirks);
/// di quirks table masuk ke dalam `<p>` yang tetap
/// terbuka. Itu diatur kasus `table` di handleStart
/// dengan bukti doctype, bukan daftar ini.
const Set<String> _closesParagraph = {
  'address', 'article', 'aside', 'blockquote', 'center', 'details',
  'dialog', 'dir', 'div', 'dl', 'fieldset', 'figcaption', 'figure',
  'footer', 'form', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'hgroup',
  'hr', 'listing', 'main', 'menu', 'nav', 'ol', 'p', 'plaintext', 'pre',
  'search', 'section', 'summary', 'ul', 'xmp',
};

/// Tag breakout konten asing: di dalam SVG/MathML tag
/// ini mengeluarkan parser dari konten asing.
const Set<String> _breakoutElements = {
  'b', 'big', 'blockquote', 'body', 'br', 'center', 'code', 'dd', 'div',
  'dl', 'dt', 'em', 'embed', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'head',
  'hr', 'i', 'img', 'li', 'listing', 'menu', 'meta', 'nobr', 'ol', 'p',
  'pre', 'ruby', 's', 'small', 'span', 'strong', 'strike', 'sub', 'sup',
  'table', 'tt', 'u', 'ul', 'var',
};

/// Tag struktur tabel.
const Set<String> _tableStructure = {
  'caption', 'col', 'colgroup', 'tbody', 'td', 'tfoot', 'th', 'thead',
  'tr',
};

/// Konteks mode penyisipan tabel/template terdekat.
const Set<String> _contextElements = {
  'table', 'tbody', 'thead', 'tfoot', 'tr', 'td', 'th', 'caption',
  'colgroup', 'template',
};

/// Tag pembuka yang TIDAK merekonstruksi active
/// formatting sebelum disisipkan.
const Set<String> _noReconstruct = {
  'address', 'article', 'aside', 'base', 'basefont', 'bgsound',
  'blockquote', 'body', 'caption', 'center', 'col', 'colgroup', 'dd',
  'details', 'dialog', 'dir', 'div', 'dl', 'dt', 'fieldset', 'figcaption',
  'figure', 'footer', 'form', 'frame', 'frameset', 'h1', 'h2', 'h3', 'h4',
  'h5', 'h6', 'head', 'header', 'hgroup', 'hr', 'html', 'iframe', 'li',
  'link', 'listing', 'main', 'menu', 'meta', 'nav', 'noembed', 'noframes',
  'noscript', 'ol', 'optgroup', 'option', 'p', 'param', 'plaintext', 'pre',
  'rb', 'rp', 'rt', 'rtc', 'script', 'search', 'section', 'source',
  'style', 'summary', 'table', 'tbody', 'td', 'tfoot', 'th', 'thead',
  'title', 'track', 'ul',
};

/// Elemen konteks mode tabel: token lain yang disisipkan
/// saat elemen ini di puncak tumpukan di-foster-parent
/// sebelum `<table>` (package:html memindai daftar anak
/// induk dengan `indexOf(table)` tiap penyisipan, jadi
/// biayanya sebesar semua saudara sebelum table di
/// induknya — termasuk tabel/node foster tabel-tabel
/// sebelumnya — ditambah node foster table ini).
/// `colgroup` ikut: `<template>` di dalamnya, teks
/// non-whitespace, dan `</br>`/`</p>` di-foster sebelum
/// table (colgroup tertutup, token diproses ulang di
/// mode tabel), sedangkan `<col>` sendiri masuk
/// colgroup tanpa foster dan tidak di-charge di sini.
const Set<String> _tableModeElements = {
  'table', 'tbody', 'thead', 'tfoot', 'tr', 'colgroup',
};

/// Tag yang disisipkan di mode tabel tanpa foster
/// parenting (struktur tabel, script/style di tabel,
/// form langsung di tabel). html/head/body TIDAK di
/// sini: di mode tabel parser mengabaikannya (lihat
/// handleStart), jadi tidak pernah di-push; mem-push
/// yang pertama membuka bypass foster (puncak bukan
/// lagi elemen mode tabel, br/template/teks berikutnya
/// lolos tanpa charge padahal parser mem-foster-nya).
/// `template`
/// TIDAK exempt: template di table/tbody/thead/tfoot/
/// tr/colgroup di-foster-parent sebelum `<table>`
/// persis seperti div/br, jadi wajib di-charge foster;
/// template di caption/sel/template lain masuk isinya
/// dan tidak kena charge karena puncaknya bukan elemen
/// mode tabel.
const Set<String> _fosterExempt = {
  'caption', 'col', 'colgroup', 'tbody', 'thead', 'tfoot', 'tr', 'td',
  'th', 'script', 'style', 'form', 'plaintext',
};

/// Elemen isi head yang sah: sebelum konten body mulai,
/// elemen ini tinggal di head (termasuk yang datang
/// sebelum `<html>`/`<head>` eksplisit atau sesudah
/// `</head>` sebelum `<body>`), bukan saudara isi body,
/// jadi tidak masuk kolam saudara pendahulu foster dan
/// tidak ikut berpindah ke body saat head tertutup.
/// `noscript` hanya sah di dalam head/sebelum head:
/// sesudah `</head>` parser memindahkannya ke body.
/// `template` BUKAN isi head: template di head
/// dipindahkan parser ke body.
const Set<String> _headContentElements = {
  'base', 'basefont', 'bgsound', 'link', 'meta', 'noframes',
  'noscript', 'script', 'style', 'title',
};

/// Elemen di atas `<template>` yang dilewati parser
/// saat `</template>` (implied end tags thorough untuk
/// struktur tabel, ditambah elemen yang kategori
/// special-nya tidak dikenal parser package:html dan
/// nama integrasi asing selain foreignObject SVG).
/// Elemen bukan special lain (span, option, rb, elemen
/// tak dikenal, formatting) juga dilewati; elemen
/// special di luar daftar ini (div, p, li, section,
/// button, form, table, select, foreignObject SVG)
/// menghalangi: `</template>` diabaikan parser dan
/// template beserta isinya tetap terbuka.
const Set<String> _templatePopThrough = {
  'caption', 'colgroup', 'tbody', 'td', 'tfoot', 'th', 'thead', 'tr',
  'dialog', 'figcaption', 'hgroup', 'main', 'menu', 'search',
  'summary', 'annotation-xml', 'desc', 'foreignobject', 'mi', 'mo',
  'mn', 'ms', 'mtext',
};

enum _ScanResult { ok, reject, done }

class _ScanEntry {
  _ScanEntry({
    required this.name,
    required this.id,
    required this.foreign,
    required this.integration,
    required this.root,
    required this.context,
    required this.selectMode,
    required this.selectInTable,
    this.table,
    this.parentEntry,
    this.precedingSiblings = 0,
  });

  final String name;
  final int id;

  /// Elemen namespace asing (SVG/MathML).
  final bool foreign;

  /// Titik integrasi: isinya kembali konten HTML.
  final bool integration;

  /// Akar asing terdekat: `svg`/`math`/null.
  final String? root;

  /// Konteks tabel/template terdekat di tumpukan.
  final String? context;
  final bool selectMode;
  final bool selectInTable;

  /// Elemen `<table>` terdekat (dirinya sendiri untuk
  /// table), tujuan akuntansi foster parenting.
  _ScanEntry? table;

  /// Induk DOM elemen ini (null = akar/body implisit);
  /// untuk elemen foster induknya adalah induk table,
  /// bukan elemen mode tabel di puncak tumpukan.
  final _ScanEntry? parentEntry;

  /// Jumlah saudara sebelum elemen ini di induknya saat
  /// disisipkan; hanya bermakna pada entri table, yaitu
  /// jarak pindai `indexOf(table)` parser sebelum node
  /// foster pertamanya. Tidak reset per tabel: tabel
  /// ke-N di induk yang sama membayar saudara
  /// pendahulunya (tabel + foster sebelumnya).
  final int precedingSiblings;

  /// Jumlah node anak yang sudah disisipkan ke elemen
  /// ini (perkiraan jumlah saudara anak berikutnya).
  int childCount = 0;

  /// Bagian [childCount] yang diwarisi dari saudara
  /// pendahulu di induknya (html/head/frameset yang
  /// disisipkan sesudah konten: parser mengabaikan
  /// tokennya atau memindahkan konten itu ke body,
  /// jadi tabel di dalamnya tetap membayar saudara
  /// pendahulu itu, bukan reset ke nol). Transfer
  /// hitungan head saat pop hanya memindahkan selisih
  /// di atas warisan ini supaya tidak dobel.
  int inheritedSiblings = 0;

  /// Anak terakhir yang disisipkan adalah teks (teks
  /// berikutnya menyatu, bukan node saudara baru).
  bool lastChildText = false;

  /// Jumlah node yang sudah di-foster sebelum table ini;
  /// hanya bermakna pada entri table.
  int fostered = 0;

  /// Node foster terakhir adalah teks (teks foster
  /// berikutnya menyatu, bukan node saudara baru).
  bool lastFosterText = false;
}

class _ActiveFormatting {
  _ActiveFormatting(this.name, this.signature, this.id);

  _ActiveFormatting.marker()
      : name = '',
        signature = '',
        id = -1;

  final String name;
  final String signature;
  int id;
  bool get isMarker => id < 0;
}

/// Entitas atribut yang bisa menghasilkan nilai yang
/// dibandingkan scanner (`encoding` annotation-xml
/// `text/html` / `application/xhtml+xml`, dan `type`
/// input `hidden`): numerik desimal/heksadesimal
/// (titik koma opsional, tokenizer tetap mendekode
/// `&#47html`/`&#x2fhtml`/`hid&#100;en`) dan named
/// entity `&sol;` (`/`) / `&plus;` (`+`). Named entity
/// lain tidak ada yang menghasilkan huruf ASCII/`/`/`+`
/// nilai itu,
/// jadi `&` lain (mis. `x&y;`) memang bukan integrasi
/// dan isinya tetap konten asing persis seperti parser
/// — bukan fail-closed buta yang akan meremehkan
/// kedalaman elemen asing seperti `<option>` bersarang
/// (di HTML option implisit menutup option sebelumnya).
/// Berlaku semua bentuk kuotasi (ganda/tunggal/tak
/// berkuotasi): tokenizer mendekode entitas di ketiganya
/// dan [parseTag] menangkap nilai ketiganya.
final RegExp _attrEntity = RegExp(
  r'&(?:#([xX][0-9a-fA-F]+|\d+);?|(sol|plus);)',
);

String _decodeAttrEntities(String value) =>
    value.replaceAllMapped(_attrEntity, (match) {
      final named = match.group(2);
      if (named != null) return named == 'sol' ? '/' : '+';
      final body = match.group(1)!;
      final code = body.startsWith('x') || body.startsWith('X')
          ? int.tryParse(body.substring(1), radix: 16)
          : int.tryParse(body);
      if (code == null || code < 0 || code > 0x10ffff) {
        return match.group(0)!;
      }
      return String.fromCharCode(code);
    });

/// Bukti doctype bukan quirks (no-quirks atau
/// limited-quirks; keduanya membuat `<table>` menutup
/// `<p>`), fail-closed: hanya bentuk yang persis
/// menghasilkan token doctype `correct` di tokenizer
/// package:html DAN lolos syarat quirks fase initial
/// yang diterima. [start] di `<` dari `<!doctype`
/// (case-insensitive, sudah diverifikasi pemanggil),
/// [end] di `>` penutup token (eksklusif; `>` pertama
/// selalu mengakhiri token doctype, termasuk di dalam
/// identifier berkuotasi yang lalu force-quirks).
///
/// Diterima: nama `html` tanpa identifier, SYSTEM
/// selain URL IBM transitional (termasuk
/// `about:legacy-compat`), dan PUBLIC berawalan
/// whitelist di bawah (4.01 strict, XHTML 1.0/1.1,
/// HTML 4.0 strict; 4.01 transitional/frameset hanya
/// dengan system identifier = limited-quirks, tanpa
/// system = quirks). PUBLIC lain — termasuk daftar
/// quirks panjang parser (HTML 3.2, 4.0 transitional,
/// dst.) — tidak terbukti dan diperlakukan quirks,
/// begitu pula sampah sesudah nama/identifier
/// (force-quirks). Whitespace sesudah `<!DOCTYPE`
/// dan sebelum identifier berkuotasi boleh nol:
/// tokenizer hanya parse-error di situ, token tetap
/// `correct` (`<!DOCTYPEhtml>` no-quirks).
bool _doctypeProvesNotQuirks(String html, int start, int end) {
  bool isWs(int unit) =>
      unit == 0x20 ||
      unit == 0x09 ||
      unit == 0x0a ||
      unit == 0x0c ||
      unit == 0x0d;
  var i = start + 9; // '<!doctype'
  void skipWs() {
    while (i < end && isWs(html.codeUnitAt(i))) {
      i++;
    }
  }

  String? readQuoted() {
    if (i >= end) return null;
    final quote = html.codeUnitAt(i);
    if (quote != 0x22 && quote != 0x27) return null;
    final close = html.indexOf(html[i], i + 1);
    if (close < 0 || close >= end) return null;
    final value = html.substring(i + 1, close);
    i = close + 1;
    return value;
  }

  const ibmSystemId =
      'http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd';
  skipWs();
  final nameStart = i;
  while (i < end && !isWs(html.codeUnitAt(i))) {
    i++;
  }
  if (html.substring(nameStart, i).toLowerCase() != 'html') {
    return false;
  }
  skipWs();
  if (i >= end) return true;
  final keywordStart = i;
  while (i < end) {
    final unit = html.codeUnitAt(i);
    final isLetter =
        (unit >= 0x41 && unit <= 0x5a) || (unit >= 0x61 && unit <= 0x7a);
    if (!isLetter) break;
    i++;
  }
  final keyword = html.substring(keywordStart, i).toLowerCase();
  skipWs();
  if (keyword == 'system') {
    final systemId = readQuoted();
    if (systemId == null) return false;
    skipWs();
    return i >= end && systemId.toLowerCase() != ibmSystemId;
  }
  if (keyword != 'public') return false;
  final publicId = readQuoted();
  if (publicId == null) return false;
  skipWs();
  String? systemId;
  if (i < end) {
    systemId = readQuoted();
    if (systemId == null) return false;
    skipWs();
    if (i < end) return false;
  }
  if (systemId != null && systemId.toLowerCase() == ibmSystemId) {
    return false;
  }
  final publicLower = publicId.toLowerCase();
  const safePublicPrefixes = [
    '-//w3c//dtd html 4.01//',
    '-//w3c//dtd html 4.0//',
    '-//w3c//dtd xhtml 1.0 strict//',
    '-//w3c//dtd xhtml 1.0 transitional//',
    '-//w3c//dtd xhtml 1.0 frameset//',
    '-//w3c//dtd xhtml 1.1//',
  ];
  if (safePublicPrefixes.any(publicLower.startsWith)) return true;
  // Limited-quirks: 4.01 transitional/frameset dengan
  // system identifier; tanpa system keduanya quirks.
  const limitedPublicPrefixes = [
    '-//w3c//dtd html 4.01 transitional//',
    '-//w3c//dtd html 4.01 frameset//',
  ];
  return systemId != null &&
      limitedPublicPrefixes.any(publicLower.startsWith);
}

/// Pra-pindai kedalaman sebelum parse apa pun, setia
/// tokenizer + mode penyisipan yang memengaruhi
/// kedalaman DOM, fail-closed melewati
/// [hutatsuExtBMaxHtmlDepth].
///
/// Parser package:html berjalan kuadratik pada sarang
/// dalam, jadi cek DOM pasca-parse saja tidak cukup:
/// parse-nya sendiri yang meledak. Pindai ini tidak
/// boleh meremehkan kedalaman DOM. Kelas bypass yang
/// ditangani persis: komentar abrupt `<!-->`/`<!--->`
/// dan penutup `--!>`; atribut tak berkuotasi berisi
/// kuotasi (`a=b="`) dan self-closing palsu
/// (`d=x/`, `/ >`); nama tag berisi `=` (`<script=x>`
/// bukan script); plaintext/script/style di konten
/// asing (bukan raw-text, div breakout); CDATA hanya
/// di elemen asing; tag penutup yang diabaikan DOM di
/// select/table/caption/sel/foreignObject dan elemen
/// scope lain; tag penutup generik melewati elemen
/// special; rekonstruksi active formatting (klon
/// `<b><i>` sesudah `</div>` + teks) dan adoption
/// agency `</b>`/`</form>` yang menyisakan anaknya.
///
/// Biaya pindai sendiri dibatasi anggaran kerja:
/// pencarian tumpukan/active yang berulang melewati
/// anggaran ditolak sebelum parse, jadi pindai tetap
/// linear kecil pada input 2 MiB. Komentar dipindai
/// satu lintasan mencari `--` lalu cek `>`/`!>` (dua
/// `indexOf` penutup per komentar kuadratik pada
/// `<!--x-->` berulang) dan di-charge per token.
/// Amplifikasi parse di-charge ke anggaran yang sama:
/// tiap klon rekonstruksi formatting, tiap token
/// foster-parenting tabel (termasuk `template` di
/// table/tbody/tr/colgroup dan `</br>`/`</p>`/teks di
/// colgroup, sebesar saudara sebelum table di induknya
/// saat table disisipkan ditambah node foster table
/// itu, meniru pindai `indexOf(table)` parser —
/// distribusi satu foster per tabel di banyak tabel
/// tetap kuadratik; html/head/body pertama di mode
/// tabel diabaikan parser, jadi scanner tidak
/// mem-push-nya, html/head/frameset/body hanya
/// di-push di posisi sahnya (html akar sebelum
/// head/body, head bawah html sebelum body, frameset
/// akar/html/frameset sebelum body, body akar/bawah
/// html/menutup head) dan form diabaikan selama form
/// pointer terpasang — token struktur yang diabaikan
/// parser di div/span/button/template/foreignObject/
/// annotation-xml integrasi tidak boleh mereset
/// hitungan saudara pendahulu foster (body abaian
/// yang di-push juga special sehingga memblokir tag
/// penutup generik saudara pendahulunya, mis.
/// `<div>br x40k<span><body></span>` + foster),
/// token sah sesudah konten mewarisi hitungan itu,
/// `</template>` hanya menutup template bila tidak
/// ada elemen special penghalang di atasnya (implied
/// end tags dilewati, special lain berarti token
/// diabaikan parser dan tidak ada yang terpop), dan
/// hanya isi head yang pindah ke body (br/div/teks/
/// template, bukan meta/komentar/title/script sah)
/// yang hitungannya berpindah ke induknya saat head
/// tertutup — komentar sebelum `<html>` anak dokumen,
/// bukan kolam saudara body; input
/// `type=hidden` di tabel
/// disisipkan ke tabel tanpa foster), dan ekspansi
/// `<isindex>` menjadi form/hr/label/input/hr. Nilai
/// `encoding` annotation-xml didekode entitasnya
/// (`text&sol;html` adalah titik integrasi).
/// Halaman sah dangkal (li/option/tr implisit, path
/// SVG self-closing, div teks di script/komentar,
/// script di select, script double-escape) tidak
/// ditolak.
///
/// `<table>` menutup `<p>` hanya di luar quirks, jadi
/// scanner fail-closed: table dianggap TIDAK menutup
/// p kecuali terbukti bukan quirks — doctype sah di
/// fase initial (hanya whitespace/komentar/bogus
/// comment sebelumnya) yang lolos
/// [_doctypeProvesNotQuirks], atau parse fragment
/// (compatMode parser tetap no-quirks, doctype di
/// fragment diabaikan). Menganggap table selalu
/// menutup p mereset kolam saudara foster ke induk p:
/// `<p>br x40k<table>br x1000` tanpa doctype lolos
/// charge padahal parser quirks mem-foster di dalam p
/// memindai 40k saudara per node (kuadratik).
bool _isHtmlDepthSafe(String html, {bool fragment = false}) {
  final length = html.length;
  final stack = <_ScanEntry>[];
  final counts = <String, int>{};
  final stackIds = <int>{};
  final active = <_ActiveFormatting>[];
  var nextId = 0;
  var work = 0;
  final workBudget = 3000000 + length * 4;
  var budgetExceeded = false;
  // Anggaran biaya parse: token x kedalaman. Kedalaman
  // <=256 saja belum membatasi halaman 2 MiB berisi
  // ratusan ribu token di kedalaman 200 (parse linear
  // berkonstanta besar); halaman sah film/drakor jauh
  // di bawah anggaran ini.
  var parseCost = 0;
  bool chargeParse(int n) {
    parseCost += n;
    if (parseCost > 16000000) budgetExceeded = true;
    return !budgetExceeded;
  }
  var seenHtml = false;
  var seenHead = false;
  var seenBody = false;
  // Fase initial parser: doctype hanya menentukan
  // quirks bila datang sebelum token selain
  // whitespace/komentar (bogus comment termasuk);
  // teks non-whitespace/tag pertama membuat dokumen
  // quirks dan doctype sesudahnya diabaikan.
  // `<table>` menutup `<p>` hanya bila terbukti bukan
  // quirks; fragment selalu bukan quirks.
  var initialPhase = !fragment;
  var tableClosesParagraph = fragment;
  // Konten yang memaksa body implisit sudah mulai:
  // sesudah ini meta/komentar/title di akar/html/head
  // adalah isi body (saudara pendahulu foster),
  // sebelumnya isi head/dokumen/html yang tidak masuk
  // kolam saudara body.
  var bodyContentStarted = false;
  // Form pointer parser: terpasang saat elemen form
  // disisipkan (termasuk form langsung di tabel yang
  // tidak masuk tumpukan) dan hanya dibersihkan
  // `</form>`; form yang terpop implisit (</div>,
  // </table>, </template>) pointer-nya tetap terpasang.
  // Selama terpasang `<isindex>` diabaikan parser tanpa
  // ekspansi, jadi charge amplifikasinya hanya saat
  // pointer kosong.
  var formPointer = false;
  // Anak akar (body implisit saat tumpukan kosong):
  // saudara pendahulu tabel tingkat atas.
  var rootChildCount = 0;
  var rootLastChildText = false;
  var i = 0;

  bool charge(int n) {
    work += n;
    if (work > workBudget) budgetExceeded = true;
    return !budgetExceeded;
  }

  int countOf(String name) => counts[name] ?? 0;

  /// Catat satu node anak disisipkan ke [parent]
  /// (null = akar/body implisit). Teks yang menyatu
  /// dengan teks sebelumnya bukan saudara baru.
  /// Di induk fase head (akar sebelum body, html, head)
  /// sebelum konten body mulai, isi head sah
  /// (meta/komentar/title/script/dll. dan teks
  /// whitespace) tidak masuk kolam saudara body:
  /// komentar sebelum `<html>` anak dokumen, komentar
  /// di head/html anak head/html, meta/title tinggal
  /// di head — foster parenting tabel di body tidak
  /// memindai mereka, dan hitungan head yang berpindah
  /// saat head tertutup hanya konten yang memang
  /// pindah ke body. Konten lain di induk fase head
  /// (br/div/teks non-whitespace/template) memulai
  /// konten body; sesudah itu token yang sama di
  /// induk fase head adalah isi body dan tetap
  /// dihitung (`<head><br><meta>` x40k tetap saudara
  /// pendahulu foster). Token struktur
  /// html/head/body/frameset dicatat seperti semula
  /// (warisan hitungannya diatur pushEntry) tetapi
  /// tidak memulai konten body.
  void noteChild(
    _ScanEntry? parent, {
    bool isText = false,
    String? name,
    bool isComment = false,
    bool isWhitespaceText = false,
  }) {
    final headPhaseParent = parent == null ||
        parent.name == 'html' ||
        parent.name == 'head';
    if (headPhaseParent && !bodyContentStarted) {
      final headContent = isComment ||
          isWhitespaceText ||
          (name != null &&
              _headContentElements.contains(name) &&
              // Noscript sesudah </head> masuk body,
              // bukan head.
              !(name == 'noscript' &&
                  seenHead &&
                  parent?.name != 'head'));
      if (headContent) return;
      if (name != 'html' &&
          name != 'head' &&
          name != 'body' &&
          name != 'frameset') {
        bodyContentStarted = true;
      }
    }
    if (parent == null) {
      if (!isText || !rootLastChildText) rootChildCount++;
      rootLastChildText = isText;
    } else {
      if (!isText || !parent.lastChildText) parent.childCount++;
      parent.lastChildText = isText;
    }
  }

  int childCountOf(_ScanEntry? parent) =>
      parent?.childCount ?? rootChildCount;

  /// Charge foster parenting: penyisipan node saat
  /// puncak tumpukan elemen mode tabel membuat parser
  /// memindai saudara sebelum `<table>` (`indexOf`),
  /// jadi biayanya sebesar saudara table di induknya
  /// saat table disisipkan ditambah node foster yang
  /// sudah ada sebelum table itu. Charge hanya sebesar
  /// foster table ini saja meloloskan distribusi satu
  /// foster per tabel di puluhan ribu tabel (tiap
  /// `indexOf` memindai semua tabel/foster pendahulu).
  /// Node bukan foster (termasuk [exempt] di mode
  /// tabel) tetap dicatat sebagai anak [top] supaya
  /// jumlah saudara pendahulu tabel berikutnya akurat;
  /// node foster dicatat sebagai anak induk table.
  bool chargeFoster(
    _ScanEntry? top, {
    bool isText = false,
    bool exempt = false,
    String? name,
  }) {
    if (top == null ||
        exempt ||
        !_tableModeElements.contains(top.name)) {
      noteChild(top, isText: isText, name: name);
      return true;
    }
    final table = top.table;
    if (table == null) {
      noteChild(top, isText: isText, name: name);
      return true;
    }
    if (!chargeParse(table.precedingSiblings + table.fostered)) {
      return false;
    }
    if (!isText || !table.lastFosterText) {
      table.fostered++;
      noteChild(table.parentEntry, isText: isText, name: name);
    }
    table.lastFosterText = isText;
    return true;
  }

  bool pushEntry(
    String name, {
    bool foreign = false,
    bool integration = false,
    String? root,
  }) {
    final parent = stack.isEmpty ? null : stack.last;
    final exempt = _fosterExempt.contains(name);
    final fostered = parent != null &&
        !exempt &&
        _tableModeElements.contains(parent.name);
    // Induk DOM: elemen foster masuk induk table,
    // selain itu anak puncak tumpukan/akar. Saudara
    // pendahulu dihitung sebelum penyisipan ini
    // dicatat (chargeFoster mencatatnya).
    final domParent = fostered ? parent.table?.parentEntry : parent;
    final preceding = childCountOf(domParent);
    if (!chargeFoster(parent, exempt: exempt, name: name)) {
      return false;
    }
    final entry = _ScanEntry(
      name: name,
      id: nextId++,
      foreign: foreign,
      integration: integration,
      root: foreign
          ? ((name == 'svg' || name == 'math') ? name : (root ?? parent?.root))
          : null,
      context:
          _contextElements.contains(name) ? name : parent?.context,
      selectMode: name == 'select'
          ? true
          : name == 'template'
              ? false
              : (parent?.selectMode ?? false),
      selectInTable: name == 'select'
          ? const {'table', 'tbody', 'thead', 'tfoot', 'tr'}
              .contains(parent?.context)
          : (parent?.selectInTable ?? false),
      table: parent?.table,
      parentEntry: domParent,
      precedingSiblings: name == 'table' ? preceding : 0,
    );
    if (name == 'table') entry.table = entry;
    if (name == 'body' && preceding > 0) {
      // Node sebelum `<body>` eksplisit di akar/html
      // sebenarnya isi body implisit (kecuali head):
      // warisi hitungan saudaranya supaya tabel di
      // dalam body membayar pendahulu itu juga.
      final inherited =
          preceding - (domParent?.name == 'html' ? 1 : 0);
      entry.childCount = inherited > 0 ? inherited : 0;
      entry.inheritedSiblings = entry.childCount;
    }
    if (name == 'html' || name == 'head' || name == 'frameset') {
      // Token struktur yang sah posisinya tetapi datang
      // sesudah konten (html di akar sesudah br, head
      // bawah html sesudah br, frameset sesudah head)
      // tidak boleh mereset hitungan saudara: konten
      // pendahulu itu isi body implisit di induk yang
      // sama, dan tabel sesudah token ini membayar
      // pendahulu itu saat foster parenting.
      entry.childCount = preceding;
      entry.inheritedSiblings = preceding;
    }
    stack.add(entry);
    stackIds.add(entry.id);
    counts[name] = countOf(name) + 1;
    return stack.length <= hutatsuExtBMaxHtmlDepth && !budgetExceeded;
  }

  void clearToMarker() {
    while (active.isNotEmpty) {
      charge(1);
      if (active.removeLast().isMarker) break;
    }
  }

  _ScanEntry? popTop() {
    if (stack.isEmpty) return null;
    charge(1);
    final entry = stack.removeLast();
    stackIds.remove(entry.id);
    counts[entry.name] = countOf(entry.name) - 1;
    if (entry.name == 'head') {
      // Isi head yang bukan elemen head (br/div/teks/
      // template) dipindahkan parser ke body implisit,
      // jadi hitungan saudaranya ikut pindah ke induk
      // head (html/akar, kolam saudara body berikutnya)
      // saat head tertutup — `</head>`, `<body>`, atau
      // pop implisit lain. Tanpa ini tabel sesudah
      // `</head>` reset dan foster-nya lolos charge
      // saudara pendahulu di body. Isi head sah
      // (meta/komentar/title/script) tidak pernah masuk
      // childCount head (lihat noteChild), jadi tidak
      // ikut berpindah dan tidak false-reject halaman
      // sah bermeta/berkomentar banyak. Warisan awal
      // head sudah dihitung induknya, jadi hanya
      // selisihnya yang dipindahkan.
      final moved = entry.childCount - entry.inheritedSiblings;
      if (moved > 0) {
        final parent = entry.parentEntry;
        if (parent == null) {
          rootChildCount += moved;
        } else {
          parent.childCount += moved;
        }
      }
    }
    // Sel/caption yang tertutup membersihkan active
    // formatting sampai marker-nya.
    if (entry.name == 'caption' ||
        entry.name == 'td' ||
        entry.name == 'th') {
      clearToMarker();
    }
    return entry;
  }

  bool popUpToIndex(int index) {
    while (stack.length > index) {
      popTop();
      if (budgetExceeded) return false;
    }
    return true;
  }

  bool spliceIndex(int index) {
    charge(stack.length - index);
    final entry = stack.removeAt(index);
    stackIds.remove(entry.id);
    counts[entry.name] = countOf(entry.name) - 1;
    return !budgetExceeded;
  }

  /// Indeks elemen bernama [names] dalam scope, -1 bila
  /// batas scope ditemui dulu / tidak ada.
  int findInScope(Set<String> names, Set<String> barriers) {
    for (var idx = stack.length - 1; idx >= 0; idx--) {
      charge(1);
      if (budgetExceeded) return -1;
      final name = stack[idx].name;
      if (names.contains(name)) return idx;
      if (barriers.contains(name)) return -1;
    }
    return -1;
  }

  int findById(int id) {
    for (var idx = stack.length - 1; idx >= 0; idx--) {
      charge(1);
      if (budgetExceeded) return -1;
      if (stack[idx].id == id) return idx;
    }
    return -1;
  }

  bool closeParagraph() {
    if (countOf('p') == 0) return true;
    final index = findInScope(
      const {'p'},
      {..._scopeBarriers, 'button'},
    );
    if (index < 0) return !budgetExceeded;
    return popUpToIndex(index);
  }

  /// Rekonstruksi active formatting: klon elemen
  /// formatting yang sudah keluar tumpukan tetapi masih
  /// aktif, bersarang di posisi sekarang.
  bool reconstruct() {
    if (active.isEmpty) return true;
    final last = active.last;
    if (last.isMarker || stackIds.contains(last.id)) return true;
    var start = active.length - 1;
    while (start >= 0 &&
        !active[start].isMarker &&
        !stackIds.contains(active[start].id)) {
      charge(1);
      // Parser memeriksa keanggotaan tumpukan per entri
      // active yang dipindai: charge sebesar kedalaman.
      if (!chargeParse(stack.length)) return false;
      start--;
    }
    for (var idx = start + 1; idx < active.length; idx++) {
      // Tiap klon adalah elemen DOM baru tanpa token
      // sumber: charge seperti token tag (atribut klon
      // ikut disalin, dibatasi 1024) supaya siklus
      // tutup-blok + teks tidak mengklon ratusan elemen
      // per token murah sampai parse meledak.
      final signature = active[idx].signature.length;
      if (!chargeParse(
        128 + stack.length + (signature > 1024 ? 1024 : signature),
      )) {
        return false;
      }
      if (!pushEntry(active[idx].name)) return false;
      active[idx].id = stack.last.id;
    }
    return true;
  }

  bool insertMarker() {
    active.add(_ActiveFormatting.marker());
    return active.length <= 1024;
  }

  bool addActive(String name, Map<String, String>? attrs) {
    final signature = attrs == null || attrs.isEmpty
        ? name
        : '$name\u0000${(attrs.keys.toList()..sort()).map((k) => '$k=${attrs[k]}').join('\u0000')}';
    // Noah's Ark: maksimum 3 entri identik sesudah marker.
    var identical = 0;
    var earliest = -1;
    for (var idx = active.length - 1; idx >= 0; idx--) {
      charge(1);
      if (budgetExceeded) return false;
      final entry = active[idx];
      if (entry.isMarker) break;
      if (entry.signature == signature) {
        identical++;
        earliest = idx;
      }
    }
    if (identical >= 3 && earliest >= 0) {
      charge(active.length - earliest);
      active.removeAt(earliest);
    }
    active.add(_ActiveFormatting(name, signature, stack.last.id));
    return active.length <= 1024 && !budgetExceeded;
  }

  _ActiveFormatting? findActiveAfterMarker(String name) {
    for (var idx = active.length - 1; idx >= 0; idx--) {
      charge(1);
      if (budgetExceeded) return null;
      final entry = active[idx];
      if (entry.isMarker) return null;
      if (entry.name == name) return entry;
    }
    return null;
  }

  bool removeActive(_ActiveFormatting entry) {
    final index = active.indexOf(entry);
    if (index < 0) return true;
    charge(active.length - index);
    active.removeAt(index);
    return !budgetExceeded;
  }

  bool clearBackTo(Set<String> names) {
    while (stack.isNotEmpty && !names.contains(stack.last.name)) {
      popTop();
      if (budgetExceeded) return false;
    }
    return true;
  }

  bool isWs(int unit) =>
      unit == 0x20 ||
      unit == 0x09 ||
      unit == 0x0a ||
      unit == 0x0c ||
      unit == 0x0d;

  /// Token tag setia tokenizer: nama tag sampai
  /// whitespace/`/`/`>` (jadi `<script=x>` bukan
  /// script), atribut berkuotasi/tak berkuotasi persis
  /// keadaan tokenizer (kuotasi di nilai tak berkuotasi
  /// adalah isi nilai, `/` di nilai tak berkuotasi
  /// bukan self-closing, `/ >` bukan self-closing).
  /// EOF di dalam tag: token tidak diterbitkan parser.
  ({
    String name,
    int end,
    bool selfClosing,
    bool eof,
    Map<String, String>? attrs,
  }) parseTag(int lt, bool isClose) {
    var j = lt + (isClose ? 2 : 1);
    final nameStart = j;
    while (j < length) {
      final unit = html.codeUnitAt(j);
      if (isWs(unit) || unit == 0x2f || unit == 0x3e) break;
      j++;
    }
    final name = html.substring(nameStart, j).toLowerCase();
    final capture = !isClose &&
        (_formattingElements.contains(name) ||
            name == 'annotation-xml' ||
            name == 'input');
    final attrs = capture ? <String, String>{} : null;
    var selfClosing = false;
    while (true) {
      while (j < length && isWs(html.codeUnitAt(j))) {
        j++;
      }
      if (j >= length) {
        return (
          name: name,
          end: length,
          selfClosing: false,
          eof: true,
          attrs: attrs,
        );
      }
      final unit = html.codeUnitAt(j);
      if (unit == 0x3e) {
        return (
          name: name,
          end: j + 1,
          selfClosing: selfClosing,
          eof: false,
          attrs: attrs,
        );
      }
      if (unit == 0x2f) {
        if (j + 1 < length && html.codeUnitAt(j + 1) == 0x3e) {
          return (
            name: name,
            end: j + 2,
            selfClosing: true,
            eof: false,
            attrs: attrs,
          );
        }
        j++; // slash liar: kembali ke sebelum-nama-atribut
        continue;
      }
      // Nama atribut: `=` pertama adalah bagian nama.
      final attrStart = j;
      if (unit == 0x3d) j++;
      while (j < length) {
        final u = html.codeUnitAt(j);
        if (isWs(u) || u == 0x2f || u == 0x3e || u == 0x3d) break;
        j++;
      }
      final attrName = html.substring(attrStart, j).toLowerCase();
      while (j < length && isWs(html.codeUnitAt(j))) {
        j++;
      }
      String? value;
      if (j < length && html.codeUnitAt(j) == 0x3d) {
        j++;
        while (j < length && isWs(html.codeUnitAt(j))) {
          j++;
        }
        if (j >= length) {
          return (
            name: name,
            end: length,
            selfClosing: false,
            eof: true,
            attrs: attrs,
          );
        }
        final q = html.codeUnitAt(j);
        if (q == 0x22 || q == 0x27) {
          final close = html.indexOf(html[j], j + 1);
          if (close < 0) {
            return (
              name: name,
              end: length,
              selfClosing: false,
              eof: true,
              attrs: attrs,
            );
          }
          value = html.substring(j + 1, close);
          j = close + 1;
        } else if (q == 0x3e) {
          value = ''; // nilai hilang; tag berakhir di putaran berikut
        } else {
          final valueStart = j;
          while (j < length) {
            final u = html.codeUnitAt(j);
            if (isWs(u) || u == 0x3e) break;
            j++;
          }
          value = html.substring(valueStart, j);
        }
      }
      if (attrs != null &&
          attrName.isNotEmpty &&
          (name != 'input' || attrName == 'type')) {
        // Atribut duplikat: yang pertama menang (parser).
        attrs.putIfAbsent(attrName, () => value ?? '');
      }
    }
  }

  /// Lompat isi `<script>` setia keadaan tokenizer
  /// script-data package:html, termasuk double-escape:
  /// `<!--` masuk escaped, `<script>` di dalamnya masuk
  /// double-escaped sehingga `</script>` berikutnya
  /// hanya keluar double-escape (bukan menutup), dan
  /// `-->` keluar escape ke script-data biasa. Tanpa
  /// ini div sesudah `</script>` pertama pada pola
  /// double-escape salah dihitung elemen nyata
  /// (false-reject), dan sebaliknya pola `<!-->` yang
  /// langsung keluar escape tidak boleh dianggap masih
  /// escaped (bypass). Mengembalikan false bila tidak
  /// ada penutup: sisa dokumen adalah teks script.
  bool skipScriptText() {
    // 0 data, 1 less-than, 2 end-tag-open, 3 end-tag-name,
    // 4 escape-start, 5 escape-start-dash, 6 escaped,
    // 7 escaped-dash, 8 escaped-dash-dash,
    // 9 escaped-less-than, 10 escaped-end-tag-open,
    // 11 escaped-end-tag-name, 12 double-escape-start,
    // 13 double-escaped, 14 double-dash,
    // 15 double-dash-dash, 16 double-less-than,
    // 17 double-escape-end.
    var state = 0;
    var nameLength = 0;
    var nameMatches = true;
    var tagStart = i;
    var sinceCharge = 0;

    bool isLetter(int unit) =>
        (unit >= 0x41 && unit <= 0x5a) || (unit >= 0x61 && unit <= 0x7a);
    void resetName() {
      nameLength = 0;
      nameMatches = true;
    }

    void addName(int unit) {
      final lower = unit >= 0x41 && unit <= 0x5a ? unit + 32 : unit;
      if (nameLength >= 6 || lower != 'script'.codeUnitAt(nameLength)) {
        nameMatches = false;
      }
      nameLength++;
    }

    bool isScriptName() => nameMatches && nameLength == 6;
    bool isDelimiter(int unit) =>
        isWs(unit) || unit == 0x2f || unit == 0x3e;

    var j = i;
    while (j < length) {
      if (++sinceCharge >= 4096) {
        sinceCharge = 0;
        if (!charge(4096)) return false;
      }
      final unit = html.codeUnitAt(j);
      var advance = true;
      switch (state) {
        case 0:
          if (unit == 0x3c) {
            tagStart = j;
            state = 1;
          }
        case 1:
          if (unit == 0x2f) {
            resetName();
            state = 2;
          } else if (unit == 0x21) {
            state = 4;
          } else {
            state = 0;
            advance = false;
          }
        case 2:
          if (isLetter(unit)) {
            addName(unit);
            state = 3;
          } else {
            state = 0;
            advance = false;
          }
        case 3:
          if (isLetter(unit)) {
            addName(unit);
          } else if (isScriptName() && isDelimiter(unit)) {
            i = tagStart;
            return true;
          } else {
            state = 0;
            advance = false;
          }
        case 4:
          if (unit == 0x2d) {
            state = 5;
          } else {
            state = 0;
            advance = false;
          }
        case 5:
          if (unit == 0x2d) {
            state = 8;
          } else {
            state = 0;
            advance = false;
          }
        case 6:
          if (unit == 0x2d) {
            state = 7;
          } else if (unit == 0x3c) {
            tagStart = j;
            state = 9;
          }
        case 7:
          if (unit == 0x2d) {
            state = 8;
          } else if (unit == 0x3c) {
            tagStart = j;
            state = 9;
          } else {
            state = 6;
          }
        case 8:
          if (unit == 0x2d) {
            // Tetap dash-dash.
          } else if (unit == 0x3c) {
            tagStart = j;
            state = 9;
          } else if (unit == 0x3e) {
            state = 0;
          } else {
            state = 6;
          }
        case 9:
          if (unit == 0x2f) {
            resetName();
            state = 10;
          } else if (isLetter(unit)) {
            resetName();
            addName(unit);
            state = 12;
          } else {
            state = 6;
            advance = false;
          }
        case 10:
          if (isLetter(unit)) {
            addName(unit);
            state = 11;
          } else {
            state = 6;
            advance = false;
          }
        case 11:
          if (isLetter(unit)) {
            addName(unit);
          } else if (isScriptName() && isDelimiter(unit)) {
            i = tagStart;
            return true;
          } else {
            state = 6;
            advance = false;
          }
        case 12:
          if (isLetter(unit)) {
            addName(unit);
          } else if (isDelimiter(unit)) {
            state = isScriptName() ? 13 : 6;
          } else {
            state = 6;
            advance = false;
          }
        case 13:
          if (unit == 0x2d) {
            state = 14;
          } else if (unit == 0x3c) {
            state = 16;
          }
        case 14:
          if (unit == 0x2d) {
            state = 15;
          } else if (unit == 0x3c) {
            state = 16;
          } else {
            state = 13;
          }
        case 15:
          if (unit == 0x2d) {
            // Tetap dash-dash.
          } else if (unit == 0x3c) {
            state = 16;
          } else if (unit == 0x3e) {
            state = 0;
          } else {
            state = 13;
          }
        case 16:
          if (unit == 0x2f) {
            resetName();
            state = 17;
          } else {
            state = 13;
            advance = false;
          }
        case 17:
          if (isLetter(unit)) {
            addName(unit);
          } else if (isDelimiter(unit)) {
            state = isScriptName() ? 6 : 13;
          } else {
            state = 13;
            advance = false;
          }
      }
      if (advance) j++;
    }
    return false;
  }

  /// Lompat isi raw-text/RCDATA ke tag penutup yang
  /// tepat (`</nama` + whitespace/`/`/`>`). Mengembalikan
  /// false bila tidak ada: sisa dokumen adalah teks.
  bool skipRawText(String name) {
    if (name == 'script') return skipScriptText();
    var from = i;
    while (true) {
      final candidate = html.indexOf('</', from);
      if (candidate < 0) return false;
      charge(1);
      if (budgetExceeded) return false;
      final nameEnd = candidate + 2 + name.length;
      if (nameEnd <= length &&
          html.substring(candidate + 2, nameEnd).toLowerCase() == name &&
          (nameEnd == length ||
              isWs(html.codeUnitAt(nameEnd)) ||
              html.codeUnitAt(nameEnd) == 0x2f ||
              html.codeUnitAt(nameEnd) == 0x3e)) {
        i = candidate;
        return true;
      }
      from = candidate + 2;
    }
  }

  _ScanResult handleStart(
    String name,
    bool selfClosing,
    Map<String, String>? attrs,
  ) {
    if (budgetExceeded) return _ScanResult.reject;
    final top = stack.isEmpty ? null : stack.last;

    // Mode select: hampir semua tag lain diabaikan.
    if (top != null && top.selectMode) {
      if (top.selectInTable &&
          (name == 'table' || _tableStructure.contains(name))) {
        final index = findInScope(const {'select'}, const {});
        if (index < 0 || !popUpToIndex(index)) {
          return _ScanResult.reject;
        }
        return handleStart(name, selfClosing, attrs);
      }
      switch (name) {
        case 'option':
          if (stack.last.name == 'option') popTop();
          return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
        case 'optgroup':
          if (stack.last.name == 'option') popTop();
          if (stack.isNotEmpty && stack.last.name == 'optgroup') {
            popTop();
          }
          return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
        case 'hr':
          if (stack.last.name == 'option') popTop();
          if (stack.isNotEmpty && stack.last.name == 'optgroup') {
            popTop();
          }
          noteChild(stack.isEmpty ? null : stack.last);
          return _ScanResult.ok;
        case 'script':
          if (!pushEntry(name)) return _ScanResult.reject;
          return skipRawText(name) ? _ScanResult.ok : _ScanResult.done;
        case 'template':
          return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
        case 'input':
        case 'keygen':
        case 'textarea':
          final index = findInScope(const {'select'}, const {});
          if (index < 0 || !popUpToIndex(index)) {
            return _ScanResult.reject;
          }
          return handleStart(name, selfClosing, attrs);
        case 'select':
          final index = findInScope(const {'select'}, const {});
          if (index < 0 || !popUpToIndex(index)) {
            return _ScanResult.reject;
          }
          return _ScanResult.ok;
        default:
          if (name == 'html') seenHtml = true;
          if (name == 'head') seenHead = true;
          if (name == 'body') seenBody = true;
          return _ScanResult.ok; // diabaikan parser
      }
    }

    // Konten asing: breakout mengeluarkan parser,
    // selain itu elemen asing (void/raw-text HTML tidak
    // berlaku; self-closing dihormati).
    if (top != null && top.foreign && !top.integration) {
      final isFontBreakout = name == 'font' &&
          attrs != null &&
          (attrs.containsKey('color') ||
              attrs.containsKey('face') ||
              attrs.containsKey('size'));
      if (_breakoutElements.contains(name) || isFontBreakout) {
        while (stack.isNotEmpty &&
            stack.last.foreign &&
            !stack.last.integration) {
          popTop();
          if (budgetExceeded) return _ScanResult.reject;
        }
        return handleStart(name, selfClosing, attrs);
      }
      if (selfClosing) {
        noteChild(top);
        return _ScanResult.ok;
      }
      final root =
          (name == 'svg' || name == 'math') ? name : top.root;
      var integration = false;
      if (root == 'svg' &&
          (name == 'foreignobject' ||
              name == 'desc' ||
              name == 'title')) {
        integration = true;
      } else if (root == 'math' &&
          (name == 'mi' ||
              name == 'mo' ||
              name == 'mn' ||
              name == 'ms' ||
              name == 'mtext')) {
        integration = true;
      } else if (root == 'math' && name == 'annotation-xml') {
        // Persis parser: nilai terdekode entitas (termasuk
        // `text&sol;html`) dibandingkan utuh sesudah
        // lower-case, tanpa trim — ` text/html ` BUKAN
        // titik integrasi, isinya konten asing dan
        // self-closing/`<option>` bersarang dihitung asing.
        final encoding = _decodeAttrEntities(
          attrs?['encoding'] ?? '',
        ).toLowerCase();
        integration =
            encoding == 'text/html' || encoding == 'application/xhtml+xml';
      }
      return pushEntry(
        name,
        foreign: true,
        integration: integration,
        root: root,
      )
          ? _ScanResult.ok
          : _ScanResult.reject;
    }

    final context = top?.context;

    // Mode tabel: struktur tabel, caption/sel/colgroup.
    if (context == 'colgroup') {
      if (name == 'col') {
        noteChild(top);
        return _ScanResult.ok;
      }
      if (name == 'template') {
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      }
      if (name == 'html') {
        // Diabaikan parser tanpa menutup colgroup, tetapi
        // html berikutnya juga diabaikan: seen tetap diset
        // supaya html sesudah tabel tidak mem-push entri
        // yang mereset hitungan saudara induk tabel.
        seenHtml = true;
        return _ScanResult.ok;
      }
      popTop(); // colgroup tertutup, proses ulang
      return handleStart(name, selfClosing, attrs);
    }
    if ((context == 'caption' || context == 'td' || context == 'th') &&
        _tableStructure.contains(name)) {
      final index = findInScope(
        context == 'caption' ? const {'caption'} : const {'td', 'th'},
        const {'table', 'template', 'html'},
      );
      if (index < 0 || !popUpToIndex(index)) {
        return _ScanResult.reject;
      }
      return handleStart(name, selfClosing, attrs);
    }
    if (context == 'table' ||
        context == 'tbody' ||
        context == 'thead' ||
        context == 'tfoot' ||
        context == 'tr') {
      if (name == 'caption' ||
          name == 'colgroup' ||
          name == 'thead' ||
          name == 'tbody' ||
          name == 'tfoot') {
        if (!clearBackTo(const {'table', 'template', 'html'})) {
          return _ScanResult.reject;
        }
        if (!pushEntry(name)) return _ScanResult.reject;
        if (name == 'caption' && !insertMarker()) {
          return _ScanResult.reject;
        }
        return _ScanResult.ok;
      }
      if (name == 'col') {
        if (!clearBackTo(const {'table', 'template', 'html'})) {
          return _ScanResult.reject;
        }
        if (!pushEntry('colgroup')) return _ScanResult.reject;
        noteChild(stack.last); // col di colgroup implisit
        return _ScanResult.ok;
      }
      if (name == 'tr') {
        if (context == 'tr') {
          final index = findInScope(
            const {'tr'},
            const {'table', 'template', 'html'},
          );
          if (index < 0 || !popUpToIndex(index)) {
            return _ScanResult.reject;
          }
        }
        if (!clearBackTo(
          const {'tbody', 'thead', 'tfoot', 'table', 'template', 'html'},
        )) {
          return _ScanResult.reject;
        }
        if (stack.isNotEmpty && stack.last.name == 'table') {
          if (!pushEntry('tbody')) return _ScanResult.reject;
        }
        return pushEntry('tr') ? _ScanResult.ok : _ScanResult.reject;
      }
      if (name == 'td' || name == 'th') {
        if (!clearBackTo(
          const {
            'tr',
            'tbody',
            'thead',
            'tfoot',
            'table',
            'template',
            'html',
          },
        )) {
          return _ScanResult.reject;
        }
        if (stack.isNotEmpty && stack.last.name == 'table') {
          if (!pushEntry('tbody')) return _ScanResult.reject;
        }
        if (stack.isNotEmpty &&
            const {'tbody', 'thead', 'tfoot'}
                .contains(stack.last.name)) {
          if (!pushEntry('tr')) return _ScanResult.reject;
        }
        if (!pushEntry(name)) return _ScanResult.reject;
        return insertMarker() ? _ScanResult.ok : _ScanResult.reject;
      }
      if (name == 'table') {
        final index = findInScope(
          const {'table'},
          const {'template', 'html'},
        );
        if (index >= 0) {
          if (!popUpToIndex(index)) return _ScanResult.reject;
          return handleStart(name, selfClosing, attrs);
        }
      }
      if (name == 'form' &&
          top != null &&
          const {'table', 'tbody', 'thead', 'tfoot', 'tr'}
              .contains(top.name)) {
        // Form di tabel langsung tidak masuk tumpukan,
        // tetapi form pointer tetap terpasang (isindex
        // berikutnya diabaikan sampai `</form>`). Bila
        // pointer sudah terpasang form ini diabaikan
        // parser tanpa node baru.
        if (formPointer) return _ScanResult.ok;
        formPointer = true;
        noteChild(top);
        return _ScanResult.ok;
      }
      if (name == 'plaintext') return _ScanResult.done;
      if (name == 'html' || name == 'head' || name == 'body') {
        // Mode tabel mengabaikan html/head/body (body/head
        // implisit sudah ada); mem-push yang pertama
        // membuat puncak bukan elemen mode tabel sehingga
        // br/template/teks berikutnya lolos charge foster
        // padahal parser mem-foster-nya sebelum table
        // (`<table><body><br>` x40k kuadratik). Seen tetap
        // diset: token yang sama sesudah tabel juga
        // diabaikan parser dan tidak boleh mem-push entri
        // pereset hitungan saudara.
        if (name == 'html') seenHtml = true;
        if (name == 'head') seenHead = true;
        if (name == 'body') seenBody = true;
        return _ScanResult.ok;
      }
      // Selain itu foster parenting: jatuh ke dispatch
      // normal, elemen tetap masuk tumpukan.
    }

    if ((context == 'caption' || context == 'td' || context == 'th') &&
        (name == 'html' || name == 'head' || name == 'body')) {
      // Caption/sel memproses token lain seperti in-body,
      // tetapi html/head/body tetap diabaikan parser;
      // mem-push html/head mereset hitungan saudara
      // caption/sel untuk tabel bersarang berikutnya.
      if (name == 'html') seenHtml = true;
      if (name == 'head') seenHead = true;
      if (name == 'body') seenBody = true;
      return _ScanResult.ok;
    }

    // Struktur tabel di luar tabel: diabaikan, kecuali
    // di dalam template (mode template tabel).
    if (_tableStructure.contains(name)) {
      if (context != 'template') return _ScanResult.ok;
      if (name == 'col') {
        noteChild(top);
        return _ScanResult.ok;
      }
      if (!pushEntry(name)) return _ScanResult.reject;
      if ((name == 'caption' || name == 'td' || name == 'th') &&
          !insertMarker()) {
        return _ScanResult.reject;
      }
      return _ScanResult.ok;
    }

    // Rekonstruksi active formatting untuk tag inline/
    // tak dikenal/void tertentu.
    if (!_noReconstruct.contains(name) &&
        !_formattingElements.contains(name) &&
        name != 'button' &&
        name != 'select' &&
        name != 'object' &&
        name != 'applet' &&
        name != 'marquee' &&
        name != 'svg' &&
        name != 'math' &&
        name != 'template' &&
        name != 'textarea' &&
        name != 'xmp') {
      if (!reconstruct()) return _ScanResult.reject;
    }

    switch (name) {
      case 'html':
        if (seenHtml) return _ScanResult.ok;
        seenHtml = true;
        // Hanya posisi akar sebelum head/body yang sah:
        // html pertama di div/span/button/template/
        // foreignObject/annotation-xml integrasi diabaikan
        // parser (html implisit sudah ada), dan mem-push-nya
        // mereset hitungan saudara pendahulu foster di
        // induknya. Diabaikan + seen, anaknya tetap dihitung
        // di induk yang sama persis parser.
        if (stack.isNotEmpty || seenHead || seenBody) {
          return _ScanResult.ok;
        }
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'head':
        if (seenHead || seenBody) return _ScanResult.ok;
        seenHead = true;
        // Hanya bawah html sebelum body yang sah: head
        // pertama di div/span/button/template/
        // foreignObject/annotation-xml integrasi (dan head
        // di akar tanpa html eksplisit) diabaikan parser;
        // mem-push-nya mereset hitungan saudara pendahulu
        // foster. Diabaikan + seen; isi head di akar tetap
        // dihitung di akar dan diwarisi body berikutnya.
        if (stack.isEmpty || stack.last.name != 'html') {
          return _ScanResult.ok;
        }
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'frameset':
        // Hanya akar/bawah html/frameset bersarang sebelum
        // body yang sah: frameset di button, sesudah konten
        // body, di template/foreignObject integrasi, atau di
        // mode tabel diabaikan parser, dan mem-push-nya
        // mereset hitungan saudara pendahulu foster di
        // induknya. Diabaikan tanpa push; anaknya tetap
        // dihitung di induk yang sama.
        final framesetParent = stack.isEmpty ? null : stack.last.name;
        if (seenBody ||
            (framesetParent != null &&
                framesetParent != 'html' &&
                framesetParent != 'frameset')) {
          return _ScanResult.ok;
        }
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'body':
        if (seenBody) return _ScanResult.ok;
        seenBody = true;
        // Hanya posisi akar/bawah html/menutup head yang
        // sah: body pertama di div/span/button/template/
        // foreignObject/annotation-xml integrasi/frameset
        // (dan di dalam elemen head yang sudah memaksa
        // body, mis. div di head) diabaikan parser karena
        // body implisit sudah ada. Mem-push-nya mereset
        // kolam saudara pendahulu foster ke entri body
        // baru dan, karena body elemen special, memblokir
        // tag penutup generik di bawahnya sehingga
        // saudara pendahulu di induknya hilang dari
        // hitungan (`<div>br x40k<span><body></span>` +
        // tabel foster: parser menutup span dan foster
        // memindai 40k saudara di div). Diabaikan + seen,
        // anaknya tetap dihitung di induk yang sama
        // persis parser; body sah sesudah konten di
        // akar/html tetap mewarisi pendahulunya lewat
        // pushEntry.
        final bodyParent = stack.isEmpty ? null : stack.last.name;
        if (bodyParent != null &&
            bodyParent != 'html' &&
            bodyParent != 'head') {
          return _ScanResult.ok;
        }
        if (bodyParent == 'head') popTop();
        bodyContentStarted = true;
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'plaintext':
        // Sisa dokumen teks mentah (hanya konten HTML;
        // select/asing sudah ditangani di atas).
        return _ScanResult.done;
      case 'svg':
      case 'math':
        if (!reconstruct()) return _ScanResult.reject;
        if (selfClosing) {
          // Elemen asing self-closing tetap disisipkan
          // (di-foster bila langsung di mode tabel).
          final current = stack.isEmpty ? null : stack.last;
          return chargeFoster(current, name: name)
              ? _ScanResult.ok
              : _ScanResult.reject;
        }
        return pushEntry(name, foreign: true, root: name)
            ? _ScanResult.ok
            : _ScanResult.reject;
      case 'template':
        if (!reconstruct()) return _ScanResult.reject;
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'select':
        if (!reconstruct()) return _ScanResult.reject;
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'button':
        if (countOf('button') > 0) {
          final index = findInScope(const {'button'}, _scopeBarriers);
          if (index >= 0 && !popUpToIndex(index)) {
            return _ScanResult.reject;
          }
        }
        if (!reconstruct()) return _ScanResult.reject;
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'object':
      case 'applet':
      case 'marquee':
        if (!reconstruct()) return _ScanResult.reject;
        if (!pushEntry(name)) return _ScanResult.reject;
        return insertMarker() ? _ScanResult.ok : _ScanResult.reject;
      case 'form':
        // Form pointer terpasang berarti form diabaikan
        // parser — bersarang, di template, maupun sesudah
        // form pertama terpop implisit (</div>/</table>/
        // </template>) tanpa `</form>`. Mem-push-nya
        // mereset hitungan saudara pendahulu foster di
        // induknya, jadi abaikan persis parser; pointer
        // hanya dibersihkan `</form>`.
        if (formPointer) return _ScanResult.ok;
        if (!closeParagraph()) return _ScanResult.reject;
        formPointer = true;
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'table':
        // Hanya di luar quirks table menutup p dalam
        // button scope; di quirks (atau belum terbukti
        // bukan quirks) p tetap terbuka dan table anak
        // p, jadi saudara pendahulu foster-nya isi p.
        if (tableClosesParagraph && !closeParagraph()) {
          return _ScanResult.reject;
        }
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'li':
      case 'dt':
      case 'dd':
        // Putaran spec: buang elemen non-special dan
        // address/div/p sampai li/dt/dd tertutup atau
        // elemen special lain menghentikan.
        final targets =
            name == 'li' ? const {'li'} : const {'dt', 'dd'};
        while (stack.isNotEmpty) {
          charge(1);
          if (budgetExceeded) return _ScanResult.reject;
          final current = stack.last.name;
          if (targets.contains(current)) {
            popTop();
            break;
          }
          if (_specialElements.contains(current) &&
              current != 'address' &&
              current != 'div' &&
              current != 'p') {
            break;
          }
          popTop();
        }
        if (!closeParagraph()) return _ScanResult.reject;
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'option':
        if (stack.isNotEmpty && stack.last.name == 'option') {
          popTop();
        }
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'optgroup':
        if (stack.isNotEmpty && stack.last.name == 'option') {
          popTop();
        }
        if (stack.isNotEmpty && stack.last.name == 'optgroup') {
          popTop();
        }
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      case 'rb':
      case 'rtc':
      case 'rp':
      case 'rt':
        while (stack.isNotEmpty &&
            const {'rb', 'rp', 'rt', 'rtc'}.contains(stack.last.name) &&
            stack.last.name != name) {
          popTop();
        }
        return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
      default:
        break;
    }

    if (_rawTextElements.contains(name)) {
      if (name == 'xmp' || name == 'textarea') {
        if (name == 'xmp' && !closeParagraph()) {
          return _ScanResult.reject;
        }
        if (!reconstruct()) return _ScanResult.reject;
      }
      // Self-closing elemen HTML diabaikan: tetap raw.
      if (!pushEntry(name)) return _ScanResult.reject;
      return skipRawText(name) ? _ScanResult.ok : _ScanResult.done;
    }
    if (_voidElements.contains(name)) {
      if (name == 'hr' && !closeParagraph()) {
        return _ScanResult.reject;
      }
      // `<isindex>` bukan satu node: parser
      // mengembangkannya jadi form > hr + label
      // (teks + input) + hr (6 node) dari satu token
      // murah, jadi node ekstra di-charge seperti token
      // tag lain. Di dalam form (form pointer terpasang)
      // isindex diabaikan tanpa ekspansi dan tidak
      // di-charge; di select/asing ia tidak sampai sini.
      // Foster-nya satu node form sebelum table, jadi
      // akuntansi foster di bawah tetap satu. Isindex
      // tertekan form pointer (mis. form langsung di
      // tabel) tidak menyisipkan node apa pun, jadi
      // tidak kena charge foster juga.
      if (name == 'isindex' && formPointer) {
        return _ScanResult.ok;
      }
      if (name == 'isindex' && !chargeParse(5 * 128)) {
        return _ScanResult.reject;
      }
      // Void tidak masuk tumpukan tetapi tetap node DOM:
      // di mode tabel ia di-foster seperti elemen lain,
      // kecuali input type=hidden: parser menyisipkannya
      // ke elemen mode tabel di puncak (table/tbody/tr)
      // tanpa foster, jadi men-charge-nya false-reject
      // halaman sah berisi banyak hidden field. Nilai
      // type didekode entitasnya dan dibandingkan
      // case-insensitive persis parser (`HIDDEN`,
      // `hid&#100;en` hidden; `hidden ` bukan).
      final current = stack.isEmpty ? null : stack.last;
      if (name == 'input' &&
          current != null &&
          _tableModeElements.contains(current.name) &&
          _decodeAttrEntities(attrs?['type'] ?? '').toLowerCase() ==
              'hidden') {
        noteChild(current);
        return _ScanResult.ok;
      }
      return chargeFoster(current, name: name)
          ? _ScanResult.ok
          : _ScanResult.reject;
    }
    if (name == 'a' || name == 'nobr') {
      // Adoption agency awal: a/nobr aktif lama dicabut
      // dari active + tumpukan, anak special-nya tetap.
      final existing = findActiveAfterMarker(name);
      if (existing != null) {
        final index = findById(existing.id);
        if (!removeActive(existing)) return _ScanResult.reject;
        if (index >= 0 && !spliceIndex(index)) {
          return _ScanResult.reject;
        }
      }
      if (!reconstruct()) return _ScanResult.reject;
      if (!pushEntry(name)) return _ScanResult.reject;
      return addActive(name, attrs)
          ? _ScanResult.ok
          : _ScanResult.reject;
    }
    if (_formattingElements.contains(name)) {
      if (!reconstruct()) return _ScanResult.reject;
      if (!pushEntry(name)) return _ScanResult.reject;
      return addActive(name, attrs)
          ? _ScanResult.ok
          : _ScanResult.reject;
    }
    if (name == 'p' || _closesParagraph.contains(name)) {
      if (!closeParagraph()) return _ScanResult.reject;
      if (const {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(name) &&
          stack.isNotEmpty &&
          const {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}
              .contains(stack.last.name)) {
        popTop();
      }
      return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
    }
    // Inline/tak dikenal/dll: masuk tumpukan.
    // Self-closing elemen HTML biasa tidak menutup.
    return pushEntry(name) ? _ScanResult.ok : _ScanResult.reject;
  }

  _ScanResult handleEnd(String name) {
    if (budgetExceeded) return _ScanResult.reject;
    final top = stack.isEmpty ? null : stack.last;

    if (top != null && top.selectMode) {
      if (top.selectInTable &&
          (name == 'table' || _tableStructure.contains(name))) {
        final index = findInScope(const {'select'}, const {});
        if (index < 0 || !popUpToIndex(index)) {
          return _ScanResult.reject;
        }
        return handleEnd(name);
      }
      switch (name) {
        case 'option':
          if (stack.last.name == 'option') {
            popTop();
          } else if (stack.last.name == 'optgroup' &&
              stack.length >= 2 &&
              stack[stack.length - 2].name == 'option') {
            if (!spliceIndex(stack.length - 2)) {
              return _ScanResult.reject;
            }
          }
          return _ScanResult.ok;
        case 'optgroup':
          if (stack.last.name == 'option' &&
              stack.length >= 2 &&
              stack[stack.length - 2].name == 'optgroup') {
            popTop();
          }
          if (stack.isNotEmpty && stack.last.name == 'optgroup') {
            popTop();
          }
          return _ScanResult.ok;
        case 'select':
          final index = findInScope(const {'select'}, const {});
          if (index >= 0 && !popUpToIndex(index)) {
            return _ScanResult.reject;
          }
          return _ScanResult.ok;
        case 'script':
          // Script di select memang dibuka parser dan
          // ditutup `</script>`-nya; tanpa ini entri
          // script menumpuk dan halaman sah berisi
          // banyak script di select ditolak kedalaman.
          if (stack.last.name == 'script') popTop();
          return _ScanResult.ok;
        default:
          return _ScanResult.ok; // diabaikan di select
      }
    }

    // Tag penutup konten asing: cocok dengan elemen
    // asing sebelum elemen HTML ditemui menutup sampai
    // elemen itu; selain itu aturan in-body.
    if (top != null && top.foreign && !top.integration) {
      for (var idx = stack.length - 1; idx >= 0; idx--) {
        charge(1);
        if (budgetExceeded) return _ScanResult.reject;
        final entry = stack[idx];
        if (entry.foreign && entry.name == name) {
          return popUpToIndex(idx)
              ? _ScanResult.ok
              : _ScanResult.reject;
        }
        if (!entry.foreign) break;
      }
    }

    if (name == 'br') {
      // `</br>` menyisipkan elemen br (di-foster bila di
      // mode tabel), bukan sekadar rekonstruksi.
      if (!reconstruct()) return _ScanResult.reject;
      final current = stack.isEmpty ? null : stack.last;
      return chargeFoster(current, name: name)
          ? _ScanResult.ok
          : _ScanResult.reject;
    }
    if (name == 'body' || name == 'html') {
      return _ScanResult.ok; // tidak mengeluarkan tumpukan
    }
    if (name == 'head') {
      if (stack.isNotEmpty && stack.last.name == 'head') popTop();
      return _ScanResult.ok;
    }
    if (name == 'template') {
      if (countOf('template') == 0) return _ScanResult.ok;
      // Parser tidak mem-pop melewati elemen special:
      // implied end tags di atas template (span/option/
      // rb/elemen tak dikenal/formatting, struktur
      // tabel thorough caption/colgroup/tbody/td/tr
      // dll., elemen asing selain foreignObject SVG)
      // ikut tertutup dan template terpop hanya bila
      // puncak sesudahnya template, tetapi special
      // lain di atas template (div/p/li/section/button/
      // form/table/select/foreignObject SVG) membuat
      // `</template>` diabaikan — template dan isinya
      // tetap terbuka, jadi tidak ada yang terpop,
      // termasuk implied di atas special itu
      // (`<template><div><span>br x40k</template>` +
      // foster: tabel tetap di span dengan 40k saudara
      // pendahulu). Lookahead dulu sebelum mem-pop
      // apa pun; mem-pop sampai template melewati
      // special mereset kolam saudara foster di dalam
      // special itu.
      var index = -1;
      for (var idx = stack.length - 1; idx >= 0; idx--) {
        charge(1);
        if (budgetExceeded) return _ScanResult.reject;
        final entry = stack[idx];
        if (entry.name == 'template') {
          index = idx;
          break;
        }
        final blockedForeignObject = entry.foreign &&
            entry.integration &&
            entry.name == 'foreignobject';
        final popThrough = !blockedForeignObject &&
            (entry.foreign ||
                !_specialElements.contains(entry.name) ||
                _templatePopThrough.contains(entry.name));
        if (!popThrough) break;
      }
      if (index >= 0 && !popUpToIndex(index)) {
        return _ScanResult.reject;
      }
      return _ScanResult.ok;
    }
    if (name == 'table' || _tableStructure.contains(name)) {
      if (name == 'col') return _ScanResult.ok;
      if (countOf(name) == 0) return _ScanResult.ok;
      final barriers = name == 'table'
          ? const {'template', 'html'}
          : const {'table', 'template', 'html'};
      final index = findInScope({name}, barriers);
      if (index >= 0 && !popUpToIndex(index)) {
        return _ScanResult.reject;
      }
      return _ScanResult.ok;
    }
    if (name == 'form') {
      // `</form>` membersihkan form pointer walau form
      // tidak di tumpukan (form tabel / terpop implisit)
      // atau di bawah batas scope (caption/template);
      // di select token ini diabaikan dan tidak sampai
      // sini, pointer tetap terpasang persis parser.
      formPointer = false;
      if (countOf('form') == 0) return _ScanResult.ok;
      final index = findInScope(const {'form'}, _scopeBarriers);
      if (index < 0) return _ScanResult.ok;
      // Implied end di atas form, lalu form dicabut dari
      // tumpukan; anak special-nya tetap terbuka.
      while (stack.length - 1 > index &&
          const {
            'dd',
            'dt',
            'li',
            'optgroup',
            'option',
            'p',
            'rb',
            'rp',
            'rt',
            'rtc',
          }.contains(stack.last.name)) {
        popTop();
      }
      if (stack.length - 1 == index) {
        popTop();
        return _ScanResult.ok;
      }
      return spliceIndex(index) ? _ScanResult.ok : _ScanResult.reject;
    }
    if (name == 'p') {
      // Tanpa p dalam button scope parser menyisipkan
      // elemen p kosong lalu menutupnya: di mode tabel
      // penyisipan itu di-foster.
      if (countOf('p') == 0) {
        return chargeFoster(top, name: name)
            ? _ScanResult.ok
            : _ScanResult.reject;
      }
      final index = findInScope(
        const {'p'},
        {..._scopeBarriers, 'button'},
      );
      if (index < 0) {
        return chargeFoster(top, name: name)
            ? _ScanResult.ok
            : _ScanResult.reject;
      }
      if (!popUpToIndex(index)) {
        return _ScanResult.reject;
      }
      return _ScanResult.ok;
    }
    if (name == 'li' || name == 'dd' || name == 'dt') {
      if (countOf(name) == 0) return _ScanResult.ok;
      final barriers = name == 'li'
          ? {..._scopeBarriers, 'ol', 'ul'}
          : _scopeBarriers;
      final index = findInScope({name}, barriers);
      if (index >= 0 && !popUpToIndex(index)) {
        return _ScanResult.reject;
      }
      return _ScanResult.ok;
    }
    if (const {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(name)) {
      final index = findInScope(
        const {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'},
        _scopeBarriers,
      );
      if (index >= 0 && !popUpToIndex(index)) {
        return _ScanResult.reject;
      }
      return _ScanResult.ok;
    }
    if (name == 'applet' || name == 'marquee' || name == 'object') {
      if (countOf(name) == 0) return _ScanResult.ok;
      final index = findInScope({name}, _scopeBarriers);
      if (index >= 0) {
        if (!popUpToIndex(index)) return _ScanResult.reject;
        clearToMarker();
      }
      return _ScanResult.ok;
    }
    if (_specificEndTags.contains(name)) {
      if (countOf(name) == 0) return _ScanResult.ok;
      final index = findInScope({name}, _scopeBarriers);
      if (index >= 0 && !popUpToIndex(index)) {
        return _ScanResult.reject;
      }
      return _ScanResult.ok;
    }
    if (_formattingElements.contains(name)) {
      final entry = findActiveAfterMarker(name);
      if (entry == null) {
        // Bukan formatting aktif: aturan generik di bawah.
      } else {
        final index = findById(entry.id);
        if (index < 0) {
          // Sudah keluar tumpukan: cabut dari active saja.
          return removeActive(entry)
              ? _ScanResult.ok
              : _ScanResult.reject;
        }
        // Di bawah batas scope: diabaikan parser.
        for (var idx = stack.length - 1; idx > index; idx--) {
          charge(1);
          if (_scopeBarriers.contains(stack[idx].name)) {
            return _ScanResult.ok;
          }
        }
        if (!removeActive(entry)) return _ScanResult.reject;
        // Anak special tetap terbuka (adoption agency);
        // anak inline ikut tertutup.
        var hasSpecialAbove = false;
        for (var idx = index + 1; idx < stack.length; idx++) {
          charge(1);
          if (_specialElements.contains(stack[idx].name)) {
            hasSpecialAbove = true;
            break;
          }
        }
        if (hasSpecialAbove) {
          return spliceIndex(index)
              ? _ScanResult.ok
              : _ScanResult.reject;
        }
        return popUpToIndex(index)
            ? _ScanResult.ok
            : _ScanResult.reject;
      }
    }
    // Tag penutup generik: cocok sebelum elemen special
    // lain menutup sampai elemen itu; special dulu
    // berarti diabaikan.
    if (countOf(name) == 0) return _ScanResult.ok;
    for (var idx = stack.length - 1; idx >= 0; idx--) {
      charge(1);
      if (budgetExceeded) return _ScanResult.reject;
      final entryName = stack[idx].name;
      if (entryName == name) {
        return popUpToIndex(idx) ? _ScanResult.ok : _ScanResult.reject;
      }
      if (_specialElements.contains(entryName)) {
        return _ScanResult.ok;
      }
    }
    return _ScanResult.ok;
  }

  bool textReconstructs() {
    if (stack.isEmpty) return true;
    final top = stack.last;
    if (top.selectMode) return false;
    if (top.foreign && !top.integration) return false;
    return true;
  }

  /// Teks non-whitespace langsung di mode tabel
  /// di-foster sebelum table (whitespace tinggal di
  /// tabel); teks di dalam elemen foster/klon tidak.
  /// Teks lain dicatat sebagai anak puncak/akar
  /// (menyatu dengan teks sebelumnya) untuk hitungan
  /// saudara pendahulu tabel berikutnya.
  bool chargeTextFoster(int start, int end) {
    final top = stack.isEmpty ? null : stack.last;
    if (top != null && _tableModeElements.contains(top.name)) {
      for (var k = start; k < end; k++) {
        if (!isWs(html.codeUnitAt(k))) {
          return chargeFoster(top, isText: true);
        }
      }
    }
    // Teks whitespace fase head tinggal di head/diabaikan
    // sebelum body, bukan saudara isi body; teks
    // non-whitespace fase head pindah ke body dan
    // memulai konten body (noteChild yang mencatatnya).
    final headPhaseTop = top == null ||
        top.name == 'html' ||
        top.name == 'head';
    var whitespaceOnly = false;
    if (headPhaseTop && !bodyContentStarted) {
      whitespaceOnly = true;
      for (var k = start; k < end; k++) {
        if (!isWs(html.codeUnitAt(k))) {
          whitespaceOnly = false;
          break;
        }
      }
    }
    noteChild(top, isText: true, isWhitespaceText: whitespaceOnly);
    return true;
  }

  // Teks non-whitespace di fase initial membuat
  // dokumen quirks (anything-else parser); whitespace
  // saja diabaikan dan doctype sesudahnya tetap sah.
  void noteInitialText(int start, int end) {
    if (!initialPhase) return;
    for (var k = start; k < end; k++) {
      if (!isWs(html.codeUnitAt(k))) {
        initialPhase = false;
        return;
      }
    }
  }

  while (i < length) {
    final lt = html.indexOf('<', i);
    if (lt < 0) {
      noteInitialText(i, length);
      if (!chargeParse(32 + stack.length)) return false;
      if (textReconstructs() && !reconstruct()) return false;
      if (!chargeTextFoster(i, length)) return false;
      break;
    }
    if (lt > i) {
      noteInitialText(i, lt);
      // Token karakter merekonstruksi active formatting.
      if (!chargeParse(32 + stack.length)) return false;
      if (textReconstructs() && !reconstruct()) return false;
      if (!chargeTextFoster(i, lt)) return false;
      i = lt;
    }
    if (html.startsWith('<!--', i)) {
      // Komentar adalah token DOM: charge seperti tag.
      if (!chargeParse(128 + stack.length)) return false;
      noteChild(stack.isEmpty ? null : stack.last, isComment: true);
      // Komentar: abrupt `<!-->`/`<!--->` selesai
      // seketika; selain itu berakhir di `-->`/`--!>`.
      if (html.startsWith('<!-->', i)) {
        i += 5;
        continue;
      }
      if (html.startsWith('<!--->', i)) {
        i += 6;
        continue;
      }
      // Satu lintasan mencari `--`, lalu cek `>`/`!>`:
      // dua indexOf penutup terpisah memindai sisa
      // dokumen per komentar bila salah satu penutup
      // tidak ada (`<!--x-->` x40k kuadratik 20 detik).
      // Kandidat yang bukan penutup maju satu karakter
      // supaya tumpang-tindih (`--->`, `--!-->`) tetap
      // ditemukan; posisi pindai monoton, total linear.
      var scan = i + 4;
      while (true) {
        final dash = html.indexOf('--', scan);
        if (dash < 0) return !budgetExceeded;
        if (!charge(1)) return false;
        if (dash + 2 < length && html.codeUnitAt(dash + 2) == 0x3e) {
          i = dash + 3;
          break;
        }
        if (dash + 3 < length &&
            html.codeUnitAt(dash + 2) == 0x21 &&
            html.codeUnitAt(dash + 3) == 0x3e) {
          i = dash + 4;
          break;
        }
        scan = dash + 1;
      }
      continue;
    }
    if (i + 1 >= length) break;
    final next = html.codeUnitAt(i + 1);
    final isLetter =
        (next >= 0x41 && next <= 0x5a) || (next >= 0x61 && next <= 0x7a);
    if (next == 0x21 && html.startsWith('<![CDATA[', i)) {
      if (!chargeParse(128 + stack.length)) return false;
      final top = stack.isEmpty ? null : stack.last;
      if (top != null && top.foreign) {
        noteChild(top, isText: true);
        final end = html.indexOf(']]>', i + 9);
        if (end < 0) return !budgetExceeded;
        i = end + 3;
        continue;
      }
      // CDATA di konten HTML: bogus comment.
      noteChild(top, isComment: true);
      final end = html.indexOf('>', i + 2);
      if (end < 0) break;
      i = end + 1;
      continue;
    }
    if (next == 0x21 || next == 0x3f) {
      // Doctype/bogus comment: berakhir di `>` pertama,
      // tetap token DOM yang di-charge. Bogus comment
      // (`<?...?>`, `<!foo>`) di fase initial adalah
      // komentar: doctype sesudahnya tetap menentukan
      // quirks. Doctype pertama di fase initial
      // menentukan table menutup p atau tidak (hanya
      // bila terbukti bukan quirks); doctype lain
      // diabaikan parser.
      if (!chargeParse(128 + stack.length)) return false;
      noteChild(stack.isEmpty ? null : stack.last, isComment: true);
      final end = html.indexOf('>', i + 2);
      if (end < 0) break;
      if (initialPhase &&
          next == 0x21 &&
          i + 9 <= end &&
          html.substring(i, i + 9).toLowerCase() == '<!doctype') {
        tableClosesParagraph = _doctypeProvesNotQuirks(html, i, end);
        initialPhase = false;
      }
      i = end + 1;
      continue;
    }
    if (next == 0x2f) {
      if (i + 2 < length &&
          ((html.codeUnitAt(i + 2) >= 0x41 &&
                  html.codeUnitAt(i + 2) <= 0x5a) ||
              (html.codeUnitAt(i + 2) >= 0x61 &&
                  html.codeUnitAt(i + 2) <= 0x7a))) {
        final token = parseTag(i, true);
        if (token.eof) return !budgetExceeded;
        if (!chargeParse(128 + stack.length)) return false;
        initialPhase = false;
        i = token.end;
        final result = handleEnd(token.name);
        if (result == _ScanResult.reject) return false;
        continue;
      }
      if (!chargeParse(128 + stack.length)) return false;
      if (html.startsWith('</>', i)) {
        i += 3;
        continue;
      }
      noteChild(stack.isEmpty ? null : stack.last, isComment: true);
      final end = html.indexOf('>', i + 2);
      if (end < 0) break;
      i = end + 1;
      continue;
    }
    if (!isLetter) {
      // `<` teks biasa: token karakter non-whitespace.
      initialPhase = false;
      if (textReconstructs() && !reconstruct()) return false;
      if (!chargeTextFoster(i, i + 1)) return false;
      i++;
      continue;
    }
    final token = parseTag(i, false);
    if (token.eof) return !budgetExceeded;
    if (!chargeParse(128 + stack.length)) return false;
    initialPhase = false;
    i = token.end;
    final result = handleStart(token.name, token.selfClosing, token.attrs);
    if (result == _ScanResult.reject) return false;
    if (result == _ScanResult.done) return !budgetExceeded;
  }
  return !budgetExceeded;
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
  if (!_isHtmlDepthSafe(text, fragment: true)) return null;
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
    final titleAttr = anchor.attributes['title']?.trim() ?? '';
    final title = _capText(
      titleAttr.isNotEmpty ? titleAttr : anchor.text.trim(),
      500,
    );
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
  var h1Title = '';
  for (final h1 in doc.querySelectorAll('h1')) {
    final text = h1.text.trim();
    if (text.isNotEmpty) {
      h1Title = text;
      break;
    }
  }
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
  // Hanya dari script/onclick/href DOM: pageNonton di
  // komentar HTML atau teks biasa bukan metode server.
  final methodSources = <String>[
    for (final script in doc.querySelectorAll('script')) script.text,
    for (final element in doc.querySelectorAll('[onclick]'))
      element.attributes['onclick'] ?? '',
    for (final element in doc.querySelectorAll('a[href]'))
      if ((element.attributes['href'] ?? '')
          .trim()
          .toLowerCase()
          .startsWith('javascript:'))
        element.attributes['href'] ?? '',
  ];
  for (final source in methodSources) {
    for (final match in _pageNonton.allMatches(source)) {
      final method = match.group(1)!;
      if (method == 'lite' || method == 'max' || method == 'fast') {
        methods.add(method);
      }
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
    // Atribut kosong/rusak tidak memblokir atribut
    // berikutnya: data-embed invalid fallback data-src.
    final dataEmbed = element.attributes['data-embed']?.trim() ?? '';
    final decoded = dataEmbed.isEmpty
        ? null
        : hutatsuExtBDecodeEmbed(dataEmbed);
    add(
      decoded ??
          hutatsuExtBDecodeEmbed(element.attributes['data-src'] ?? ''),
      labelOf('data-embed', element.text),
    );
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
