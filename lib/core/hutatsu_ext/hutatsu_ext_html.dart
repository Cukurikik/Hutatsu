/// Parser generik rantai GET ekstensi resmi klaster C.
///
/// Murni parsing HTML yang sudah diambil pemanggil: modul ini tidak
/// melakukan network, tidak menjalankan JS pihak ketiga, dan tidak
/// mengarang data. Bentuk halaman yang ditangani berasal dari inspeksi
/// klaster film/drakor:
///
/// * daftar/cari → item judul + cover + URL detail;
/// * detail → metadata + cover + daftar episode;
/// * episode/server → daftar sumber (iframe, `data-embed`,
///   `data-iframe` base64);
/// * penanda MuviPro ajax (`#muvipro_player_content_id[data-id]`,
///   `data-post`/`data-type`, tab `#p1..#pN`) — sumbernya sendiri
///   dimuat POST `admin-ajax.php` dan BELUM diuji ke situs asli;
/// * iframe drakor `player/bunny.php?v=<base64>` → URL HLS `.m3u8`.
///
/// Subtitle: parser hanya mengembalikan `<track>` yang benar-benar ada
/// di HTML. Mode hardsub/softsub-ui dinyatakan katalog, bukan dikarang
/// jadi file `.srt`/`.vtt` di sini.
library;

import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// Item halaman daftar/pencarian.
class HutatsuExtListItem {
  const HutatsuExtListItem({
    required this.title,
    required this.detailUrl,
    required this.coverUrl,
    this.rating,
    this.quality,
  });

  final String title;
  final Uri detailUrl;
  final Uri? coverUrl;

  /// Rating yang dinyatakan kartu situs sendiri
  /// (`.gmr-rating-item` MuviPro, probe nyata isi ulang 25:
  /// lk21 6.5/6.242, klikxxi.app 8, idlix 8.3, klikxxi.cc 6.8,
  /// indoxxidlix sama lk21; kitanonton2/drakorid/
  /// bioskopkeren tanpa rating numerik = null jujur).
  /// Rating hanya ada di kartu katalog/terkait, halaman
  /// detail sendiri tidak menyatakannya.
  final double? rating;

  /// Kualitas yang dinyatakan lencana kartu situs sendiri
  /// (probe live isi ulang 26, katalog 8 situs): MuviPro
  /// `.gmr-quality-item` (lk21 HD/HDTS/HDCAM, klikxxi.app
  /// HD, idlix HD, klikxxi.cc HD, indoxxidlix HD/HDTS/
  /// HDCAM), bioskopkeren `.bk-lencana` (HD/CAM),
  /// kitanonton2 `.mli-quality` (HD); drakorid tanpa
  /// lencana kualitas = null jujur. Hanya token kualitas
  /// dikenal yang diterima — lencana lain di elemen yang
  /// sama (klikxxi.cc "17+", bioskopkeren "8 Eps") dibuang.
  final String? quality;
}

/// Metadata halaman detail.
class HutatsuExtDetail {
  const HutatsuExtDetail({
    required this.title,
    required this.coverUrl,
    required this.synopsis,
    required this.year,
    required this.genres,
    required this.episodeUrls,
    required this.episodeNumbers,
    this.related = const <HutatsuExtListItem>[],
    this.directors = const <String>[],
    this.cast = const <String>[],
    this.duration,
    this.country,
  });

  final String? title;
  final Uri? coverUrl;
  final String? synopsis;
  final int? year;
  final List<String> genres;

  /// URL episode yang benar-benar terlihat sebagai tautan.
  final List<Uri> episodeUrls;

  /// Nomor episode dari `data-episode` (pemilih episode drakor),
  /// terurut naik dan tanpa duplikat.
  final List<int> episodeNumbers;

  /// Film terkait yang dinyatakan halaman detail sendiri
  /// (P0 RB2 isi ulang 21, probe nyata 21 Des 2026 dari lime):
  /// MuviPro lk21/klikxxi.app/idlix/klikxxi.cc/indoxxidlix
  /// memuat `.gmr-grid > h3.gmr-related-title` ("Related
  /// Movies"/"Film Terkait") + kartu `.gmr-box-archive`
  /// (15/5/5/10/15 judul ber-cover). kitanonton2 dan drakorid
  /// tidak punya bagian terkait (drakorid hanya "Populer
  /// Minggu Ini", bukan terkait) dan bioskopkeren detailnya
  /// 403 — ketiganya kosong jujur, bukan diisi sidebar.
  final List<HutatsuExtListItem> related;

  /// Metadata detail yang dinyatakan halaman sendiri (P0 RB2
  /// isi ulang 22, probe nyata 21 Des 2026 dari lime, katalog
  /// -> detail 8 situs klaster C): MuviPro lk21/klikxxi.app/
  /// idlix/klikxxi.cc/indoxxidlix baris `.gmr-moviedata`
  /// Director/Direksi + Cast/Pemain + Duration/Durasi +
  /// Country/Negara; kitanonton2 `<p><strong>Actors:/Directors:/
  /// Duration:</strong>` (Countries-nya sampah "BioskopKeren
  /// Cinema21", dibuang); drakorid `<p>Director:/Duration:/
  /// Country:</p>` (pemeran hanya daftar "Daftar Pemeran"
  /// tanpa label baris, kosong jujur); bioskopkeren `.bk-info`
  /// Sutradara/Aktor pemeran/Durasi Film/Negara asal (sebagian
  /// detail 403, kosong jujur). Tautan /director/ global TIDAK
  /// dipakai: sidebar/terkait mencemarinya (probe klikxxi.app
  /// 5 director global vs 1 di baris metadata).
  final List<String> directors;
  final List<String> cast;

  /// Durasi apa adanya dari situs ("105 Min", "106 menit"),
  /// hanya bila memuat angka ("Duration: Min" dibuang).
  final String? duration;
  final String? country;
}

/// Jenis sumber yang terlihat di halaman episode/server.
enum HutatsuExtSourceKind { embed, directHls, directStream }

/// Satu sumber putar yang terlihat di HTML.
class HutatsuExtSource {
  const HutatsuExtSource({
    required this.label,
    required this.url,
    required this.kind,
  });

  final String label;
  final Uri url;
  final HutatsuExtSourceKind kind;
}

/// Penanda player MuviPro ajax di halaman film/episode.
///
/// Sumber belum ada di HTML; ekstensi nanti melakukan satu POST form
/// ke [ajaxEndpointPath] dengan [ajaxBody]. Mekanisme ini terbaca dari
/// JS tema saat inspeksi dan belum diuji ke situs asli.
class HutatsuExtMuviProMarker {
  const HutatsuExtMuviProMarker({
    required this.postId,
    required this.dataType,
    required this.tabs,
  });

  /// `data-id` / `data-post` / `data-post-id` kontainer player.
  final String postId;

  /// `data-type` bila dinyatakan halaman, selain itu null.
  final String? dataType;

  /// Tab server yang terlihat, mis. `['p1', 'p2', 'p3']`.
  final List<String> tabs;

  static const String ajaxEndpointPath = '/wp-admin/admin-ajax.php';
  static const String ajaxAction = 'muvipro_player_content';

  /// Body form POST untuk satu tab server.
  Map<String, String> ajaxBody(String tab) => <String, String>{
        'action': ajaxAction,
        'tab': tab,
        'post_id': postId,
      };
}

String _collapse(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

Uri? _resolve(String? raw, Uri base) {
  if (raw == null) return null;
  final value = raw.trim();
  if (value.isEmpty || value.startsWith('#')) return null;
  final lower = value.toLowerCase();
  if (lower.startsWith('javascript:') ||
      lower.startsWith('mailto:') ||
      lower.startsWith('data:') ||
      lower.startsWith('blob:')) {
    return null;
  }
  final resolved = base.resolve(value);
  if (resolved.scheme != 'http' && resolved.scheme != 'https') return null;
  if (resolved.host.isEmpty) return null;
  return resolved;
}

String? _attr(Element element, List<String> names) {
  for (final name in names) {
    final value = element.attributes[name]?.trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

Uri? _coverOf(Element scope, Uri base) {
  final img = scope.localName == 'img' ? scope : scope.querySelector('img');
  if (img == null) return null;
  return _resolve(
    _attr(img, const <String>['data-src', 'data-lazy-src', 'src']),
    base,
  );
}

/// Decode base64 (standar atau URL-safe, padding boleh hilang) menjadi
/// teks UTF-8. Mengembalikan null bila bukan base64/UTF-8 yang sah —
/// tidak pernah melempar untuk input halaman yang kotor.
String? hutatsuExtTryDecodeBase64(String raw) {
  var value = raw.trim().replaceAll('-', '+').replaceAll('_', '/');
  if (value.isEmpty) return null;
  final remainder = value.length % 4;
  if (remainder == 1) return null;
  if (remainder != 0) value = value.padRight(value.length + 4 - remainder, '=');
  try {
    return utf8.decode(base64Decode(value));
  } on FormatException {
    return null;
  }
}

/// Parse halaman daftar/pencarian menjadi item judul + cover.
///
/// Item wajib punya tautan detail http(s) dan cover di dalam tautan
/// atau wadah terdekatnya — tautan navigasi tanpa cover dibuang.
/// Duplikat URL detail digabung, cover yang terisi dipertahankan.
List<HutatsuExtListItem> parseHutatsuExtListPage(String html, Uri base) {
  final document = html_parser.parse(html);
  return _parseListAnchors(document.querySelectorAll('a[href]'), base);
}

/// Rating kartu MuviPro: hanya `.gmr-rating-item` di dalam
/// kartu leluhur tautan ini sendiri (`.gmr-box-archive`
/// cari/genre/terkait, `.gmr-item-modulepost` katalog
/// beranda — probe live isi ulang 25: klikxxi.app 32
/// rating semua di modulepost) —
/// rating kartu lain/sidebar tidak bocor. Nilai di luar
/// (0, 10] atau non-numerik dibuang (kosong jujur).
double? _cardRatingOf(Element anchor) {
  Element? scope = anchor.parent;
  var hops = 0;
  while (scope != null && hops < 6) {
    if (scope.classes.contains('gmr-box-archive') ||
        scope.classes.contains('gmr-item-modulepost')) {
      final el = scope.querySelector('.gmr-rating-item');
      if (el == null) return null;
      final match =
          RegExp(r'\d+(?:[.,]\d+)?').firstMatch(_collapse(el.text));
      final value =
          match == null ? null : double.tryParse(match.group(0)!.replaceAll(',', '.'));
      if (value == null || value <= 0 || value > 10) return null;
      return value;
    }
    scope = scope.parent;
    hops++;
  }
  return null;
}

/// Kualitas kartu: hanya lencana di dalam tautan/kartu
/// leluhur tautan ini sendiri (MuviPro archive/modulepost,
/// bioskopkeren `.bk-kartu`, kitanonton2 `.ml-item`) —
/// lencana kartu lain/sidebar tidak bocor. Whitelist token
/// kualitas dikenal; teks lain di elemen lencana yang sama
/// (umur "17+", episode "8 Eps") bukan kualitas.
String? _cardQualityOf(Element anchor) {
  const known = <String>{
    'HD', 'CAM', 'HDCAM', 'HDTS', 'TS', 'SD', 'WEB-DL',
    'WEBRIP', 'BLURAY', 'HDRIP', 'DVDRIP', '4K',
  };
  String? fromScope(Element scope, String selector) {
    for (final el in scope.querySelectorAll(selector)) {
      final text = _collapse(el.text).toUpperCase();
      if (known.contains(text)) return text;
    }
    return null;
  }

  final own = fromScope(anchor, '.mli-quality, .bk-lencana');
  if (own != null) return own;
  Element? scope = anchor.parent;
  var hops = 0;
  while (scope != null && hops < 6) {
    if (scope.classes.contains('gmr-box-archive') ||
        scope.classes.contains('gmr-item-modulepost')) {
      return fromScope(scope, '.gmr-quality-item');
    }
    if (scope.classes.contains('bk-kartu')) {
      return fromScope(scope, '.bk-lencana');
    }
    if (scope.classes.contains('ml-item')) {
      return fromScope(scope, '.mli-quality');
    }
    scope = scope.parent;
    hops++;
  }
  return null;
}

List<HutatsuExtListItem> _parseListAnchors(
  Iterable<Element> anchors,
  Uri base,
) {
  final byUrl = <String, HutatsuExtListItem>{};
  for (final anchor in anchors) {
    final detailUrl = _resolve(anchor.attributes['href'], base);
    if (detailUrl == null) continue;
    if (detailUrl.path == '/' || detailUrl.path.isEmpty) continue;
    // Kartu promo mengarah keluar situs (bit.ly/telegram/dll) bukan
    // judul katalog situs ini — bentuk nyata klikxxi/klikxxi-cc.
    if (detailUrl.host != base.host) continue;

    var coverUrl = _coverOf(anchor, base);
    Element? scope = anchor.parent;
    var hops = 0;
    // Naik ke wadah kartu terdekat saja: berhenti di struktur halaman
    // (nav/body/...) atau wadah berisi banyak tautan, supaya cover
    // kartu lain tidak bocor ke tautan navigasi.
    const pageStructure = <String>{
      'body',
      'html',
      'nav',
      'header',
      'footer',
      'main',
    };
    while (coverUrl == null && scope != null && hops < 3) {
      if (pageStructure.contains(scope.localName)) break;
      if (scope.querySelectorAll('a[href]').length > 4) break;
      coverUrl = _coverOf(scope, base);
      scope = scope.parent;
      hops++;
    }
    if (coverUrl == null) continue;

    final img = anchor.querySelector('img');
    final heading = anchor.querySelector('h1, h2, h3, h4');
    var title = _collapse(
      _attr(anchor, const <String>['title']) ??
          (img == null ? '' : (img.attributes['alt'] ?? '')),
    );
    if (title.isEmpty && heading != null) title = _collapse(heading.text);
    if (title.isEmpty) title = _collapse(anchor.text);
    // Bentuk nyata 21 Des 2026: MuviPro memberi title="Permalink to: X" /
    // "Permalink ke: X", dan kartu promo/navigasi ikut terbawa cover.
    title = title
        .replaceFirst(RegExp(r'^Permalink (?:to|ke):\s*'), '')
        .trim();
    if (title.length < 3) continue;
    const junkTitles = <String>{
      'hd', 'hdcam', 'hdts', 'klikxxi', 'lk21', 'idlix', 'drakor app',
      'rebahin official', 'kita nonton official', 'telegram', 'install',
      'emas188',
    };
    if (junkTitles.contains(title.toLowerCase())) continue;
    if (title.toLowerCase().endsWith(' official')) continue;
    if (title.toLowerCase().contains('download apk')) continue;

    final rating = _cardRatingOf(anchor);
    final quality = _cardQualityOf(anchor);
    final key = detailUrl.toString();
    final existing = byUrl[key];
    if (existing == null) {
      byUrl[key] = HutatsuExtListItem(
        title: title,
        detailUrl: detailUrl,
        coverUrl: coverUrl,
        rating: rating,
        quality: quality,
      );
    } else if ((existing.rating == null && rating != null) ||
        (existing.quality == null && quality != null)) {
      byUrl[key] = HutatsuExtListItem(
        title: existing.title,
        detailUrl: existing.detailUrl,
        coverUrl: existing.coverUrl,
        rating: existing.rating ?? rating,
        quality: existing.quality ?? quality,
      );
    }
  }
  return List<HutatsuExtListItem>.unmodifiable(byUrl.values);
}

/// Parse halaman hasil cari film (P0 RB2 isi ulang 10, probe
/// nyata 21 Des 2026 dari lime, `/?s=avengers` vs kata kosong):
/// * MuviPro (lk21/klikxxi/indoxxidlix/idlix): hasil asli hanya
///   di kartu `.gmr-box-archive`; sidebar/rekomendasi di luar
///   itu ikut terbaca parser generik (klikxxi-cc 28 item dan
///   indoxxidlix 12 item saat cari kosong) — jadi scope ke
///   kartu archive saja. Cari kosong ditandai `.no-results` /
///   body `search-no-results` dan dijawab nol hasil jujur.
/// * Situs tanpa kartu archive (kitanonton2 hasil generik sudah
///   jujur; drakorid mengabaikan query dan mengembalikan
///   katalog): saring judul yang memuat semua kata kunci,
///   supaya katalog/sidebar tidak menyamar jadi hasil cari.
List<HutatsuExtListItem> parseHutatsuExtSearchPage(
  String html,
  Uri base,
  String query,
) {
  final document = html_parser.parse(html);
  final bodyClasses = document.body?.classes ?? const <String>{};
  if (bodyClasses.contains('search-no-results') ||
      document.querySelector('.no-results') != null) {
    return const <HutatsuExtListItem>[];
  }
  final archiveCards = document.querySelectorAll('.gmr-box-archive');
  if (archiveCards.isNotEmpty) {
    return _parseListAnchors(
      archiveCards.expand((card) => card.querySelectorAll('a[href]')),
      base,
    );
  }
  String normalize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  final tokens = normalize(query)
      .split(' ')
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) return const <HutatsuExtListItem>[];
  return parseHutatsuExtListPage(html, base)
      .where((item) {
        final title = ' ${normalize(item.title)} ';
        return tokens.every((t) => title.contains(t));
      })
      .toList(growable: false);
}

/// Parse halaman genre film (P0 RB2 isi ulang 11, probe nyata
/// 21 Des 2026 dari lime): MuviPro (lk21/klikxxi/indoxxidlix/
/// idlix) kartu genre hanya di `.gmr-box-archive` — sidebar
/// di luar itu bukan isi genre, scope sama seperti cari.
/// Situs tanpa kartu archive (bioskopkeren `article.bk-kartu`,
/// kitanonton2) memakai parser daftar generik yang mewajibkan
/// cover, jadi tautan menu genre tanpa cover tidak ikut.
List<HutatsuExtListItem> parseHutatsuExtGenrePage(String html, Uri base) {
  final document = html_parser.parse(html);
  final archiveCards = document.querySelectorAll('.gmr-box-archive');
  if (archiveCards.isNotEmpty) {
    return _parseListAnchors(
      archiveCards.expand((card) => card.querySelectorAll('a[href]')),
      base,
    );
  }
  return parseHutatsuExtListPage(html, base);
}

/// True bila pagination daftar (katalog/cari/genre) menyatakan halaman sesudah
/// [page] (tautan `.page-numbers` MuviPro terbukti nyata:
/// indoxxidlix `/?s=avengers` memuat nomor 1..2, halaman 2
/// berisi 5 kartu archive berbeda, halaman 3 = 404).
bool hutatsuExtListHasNext(String html, int page) {
  final document = html_parser.parse(html);
  for (final el in document.querySelectorAll('.page-numbers')) {
    // bioskopkeren menulis total "1,363" (pemisah ribuan koma,
    // probe isi ulang 18); buang non-digit sebelum parse.
    // Teks "»"/"Last »" tanpa digit tetap null.
    final digits = _collapse(el.text).replaceAll(RegExp(r'[^0-9]'), '');
    final n = int.tryParse(digits);
    if (n != null && n > page) return true;
    final href = el.attributes['href'] ?? '';
    final m = RegExp(r'/page/(\d+)/').firstMatch(href);
    final linkedGroup = m?.group(1);
    final linked =
        linkedGroup == null ? null : int.tryParse(linkedGroup);
    if (linked != null && linked > page) return true;
  }
  // kitanonton2: `#pagination .pagination a` nomor + href
  // `/page/N/` (genre action terbukti Last=193, p2 beda isi).
  for (final el
      in document.querySelectorAll('#pagination .pagination a')) {
    final n = int.tryParse(_collapse(el.text));
    if (n != null && n > page) return true;
    final href = el.attributes['href'] ?? '';
    final m = RegExp(r'/page/(\d+)/').firstMatch(href);
    final linkedGroup = m?.group(1);
    final linked =
        linkedGroup == null ? null : int.tryParse(linkedGroup);
    if (linked != null && linked > page) return true;
  }
  return false;
}

String? _metaContent(Document document, String property) {
  final element = document.querySelector('meta[property="$property"]') ??
      document.querySelector('meta[name="$property"]');
  final content = element?.attributes['content']?.trim();
  return (content == null || content.isEmpty) ? null : content;
}

/// Parse halaman detail: judul, cover, sinopsis, tahun, genre, episode.
///
/// Semua field boleh null/kosong bila halaman tidak menyatakannya —
/// parser tidak menebak dari `<title>` episode yang kotor kecuali
/// sebagai pilihan terakhir untuk judul.
HutatsuExtDetail parseHutatsuExtDetailPage(String html, Uri base) {
  final document = html_parser.parse(html);

  var title = _metaContent(document, 'og:title') ??
      _collapse(document.querySelector('h1')?.text ?? '');
  if (title.isEmpty) {
    title = _collapse(document.querySelector('title')?.text ?? '');
  }

  var coverUrl = _resolve(_metaContent(document, 'og:image'), base);
  if (coverUrl == null) {
    final poster = document.querySelector(
      'img.poster, .poster img, .cover img, img.cover',
    );
    if (poster != null) coverUrl = _coverOf(poster, base);
  }

  var synopsis = _metaContent(document, 'og:description');
  if (synopsis == null) {
    final element = document.querySelector(
      '.synopsis, .desc, .description, .entry-content p',
    );
    final text = element == null ? '' : _collapse(element.text);
    synopsis = text.isEmpty ? null : text;
  }

  int? year;
  final yearElement = document.querySelector('.year, [itemprop="datePublished"]');
  final yearSources = <String>[
    if (yearElement != null) yearElement.text,
    title,
  ];
  for (final source in yearSources) {
    final match = RegExp(r'\b(19|20)\d{2}\b').firstMatch(source);
    final matchedYear = match?.group(0);
    if (matchedYear != null) {
      year = int.parse(matchedYear);
      break;
    }
  }

  final genres = <String>{};
  for (final anchor in document.querySelectorAll(
    'a[rel~="tag"], .genre a, .genres a, a[href*="/genre/"], '
    'a[href*="/category/"]',
  )) {
    final text = _collapse(anchor.text);
    if (text.isNotEmpty && text.length <= 40) genres.add(text);
  }

  final episodeUrls = <String, Uri>{};
  final episodePattern = RegExp(r'/(eps|episode|watch)[-/]');
  for (final anchor in document.querySelectorAll('a[href]')) {
    final url = _resolve(anchor.attributes['href'], base);
    if (url == null) continue;
    if (episodePattern.hasMatch(url.path)) {
      episodeUrls[url.toString()] = url;
    }
  }

  final episodeNumbers = <int>{};
  for (final element in document.querySelectorAll('[data-episode]')) {
    final number = int.tryParse(element.attributes['data-episode'] ?? '');
    if (number != null && number > 0) episodeNumbers.add(number);
  }

  // Film terkait: hanya kartu archive di dalam wadah judul
  // terkait situs sendiri. Kartu archive/sidebar di luar wadah
  // itu bukan terkait dan tidak ikut; judul ini sendiri dibuang.
  var related = const <HutatsuExtListItem>[];
  final relatedHeading = document.querySelector('.gmr-related-title');
  final relatedScope = relatedHeading?.parent;
  if (relatedScope != null) {
    final cards = relatedScope.querySelectorAll('.gmr-box-archive');
    if (cards.isNotEmpty) {
      related = _parseListAnchors(
        cards.expand((card) => card.querySelectorAll('a[href]')),
        base,
      ).where((item) => item.detailUrl.path != base.path).toList(
            growable: false,
          );
    }
  }

  // Metadata label: nilai hanya dari baris label situs sendiri
  // (div/p/li/span yang teksnya persis "Label: nilai"), bukan
  // tautan global/sidebar/menu. Baris pertama per field menang.
  final directors = <String>[];
  final cast = <String>[];
  String? duration;
  String? country;
  final labelPattern = RegExp(
    r'^(Director|Directors|Direksi|Sutradara|Cast|Pemain|Pemeran|'
    r'Aktor pemeran|Actors|Duration|Durasi Film|Durasi|Country|'
    r'Countries|Negara asal|Negara)\s*:\s*(.+)$',
    caseSensitive: false,
  );
  List<String> names(String value) => value
      .split(',')
      .map(_collapse)
      .where((n) => n.isNotEmpty && n.length <= 60)
      .take(12)
      .toList(growable: false);
  for (final element in document.querySelectorAll('div, p, li')) {
    // Hanya baris daun: wadah besar yang memuat banyak baris
    // label lain bukan satu baris metadata.
    if (element.querySelectorAll('div, p, li').isNotEmpty) continue;
    final text = _collapse(element.text);
    if (text.length > 220) continue;
    final match = labelPattern.firstMatch(text);
    if (match == null) continue;
    final labelGroup = match.group(1);
    final valueGroup = match.group(2);
    if (labelGroup == null || valueGroup == null) continue;
    final label = labelGroup.toLowerCase();
    final value = _collapse(valueGroup);
    if (value.isEmpty || value.contains('http')) continue;
    if (label == 'director' ||
        label == 'directors' ||
        label == 'direksi' ||
        label == 'sutradara') {
      if (directors.isEmpty) directors.addAll(names(value));
    } else if (label == 'cast' ||
        label == 'pemain' ||
        label == 'pemeran' ||
        label == 'aktor pemeran' ||
        label == 'actors') {
      if (cast.isEmpty) cast.addAll(names(value));
    } else if (label.startsWith('duration') || label.startsWith('durasi')) {
      if (duration == null && RegExp(r'\d').hasMatch(value)) {
        duration = value;
      }
    } else {
      // Negara sampah kitanonton2 ("BioskopKeren Cinema21")
      // bukan negara; kosong jujur.
      if (country == null &&
          !value.toLowerCase().contains('bioskopkeren') &&
          !value.toLowerCase().contains('cinema21')) {
        country = value;
      }
    }
  }

  return HutatsuExtDetail(
    title: title.isEmpty ? null : title,
    coverUrl: coverUrl,
    synopsis: synopsis,
    year: year,
    genres: List<String>.unmodifiable(genres),
    episodeUrls: List<Uri>.unmodifiable(episodeUrls.values),
    episodeNumbers: List<int>.unmodifiable(episodeNumbers.toList()..sort()),
    related: List<HutatsuExtListItem>.unmodifiable(related),
    directors: List<String>.unmodifiable(directors),
    cast: List<String>.unmodifiable(cast),
    duration: duration,
    country: country,
  );
}

HutatsuExtSourceKind _kindOf(Uri url) {
  final path = url.path.toLowerCase();
  if (path.endsWith('.m3u8')) return HutatsuExtSourceKind.directHls;
  if (path.endsWith('.mp4') || path.endsWith('.mkv') || path.endsWith('.webm')) {
    return HutatsuExtSourceKind.directStream;
  }
  return HutatsuExtSourceKind.embed;
}

/// Parse daftar sumber dari halaman episode/server.
///
/// Menangani iframe `src`, `data-embed`, `data-iframe` base64
/// (kitanonton), serta `<video>`/`<source>` langsung. Sumber duplikat
/// digabung; nilai yang tidak terdecode jadi URL http(s) dibuang.
List<HutatsuExtSource> parseHutatsuExtSources(String html, Uri base) {
  final document = html_parser.parse(html);
  final byUrl = <String, HutatsuExtSource>{};

  void add(Uri? url, String? label) {
    if (url == null) return;
    final key = url.toString();
    if (byUrl.containsKey(key)) return;
    byUrl[key] = HutatsuExtSource(
      label: (label == null || label.trim().isEmpty)
          ? 'Server ${byUrl.length + 1}'
          : _collapse(label),
      url: url,
      kind: _kindOf(url),
    );
  }

  for (final iframe in document.querySelectorAll('iframe')) {
    add(
      _resolve(_attr(iframe, const <String>['src', 'data-src']), base),
      _attr(iframe, const <String>['data-server', 'data-label', 'title']),
    );
  }
  for (final element in document.querySelectorAll('[data-embed]')) {
    add(
      _resolve(element.attributes['data-embed'], base),
      _attr(element, const <String>['data-server', 'data-label', 'title']),
    );
  }
  for (final element in document.querySelectorAll('[data-iframe]')) {
    final decoded = hutatsuExtTryDecodeBase64(
      element.attributes['data-iframe'] ?? '',
    );
    // data-iframe wajib URL absolut http(s); teks base64 lain yang
    // kebetulan terdecode tidak boleh ter-resolve jadi URL relatif.
    final decodedUrl = (decoded != null &&
            (decoded.startsWith('https://') ||
                decoded.startsWith('http://')))
        ? _resolve(decoded, base)
        : null;
    add(
      decodedUrl,
      _attr(element, const <String>['data-server', 'data-label', 'title']) ??
          _collapse(element.text),
    );
  }
  for (final element in document.querySelectorAll('video[src], source[src]')) {
    add(_resolve(element.attributes['src'], base), null);
  }
  return List<HutatsuExtSource>.unmodifiable(byUrl.values);
}

/// Cari penanda player MuviPro ajax di halaman film/episode.
///
/// Mengembalikan daftar kosong bila halaman bukan MuviPro-ajax
/// (mis. varian embed-langsung idlix atau drakor).
List<HutatsuExtMuviProMarker> parseHutatsuExtMuviProMarkers(String html) {
  final document = html_parser.parse(html);
  final tabs = <String>{};
  for (final element in document.querySelectorAll('.tab-content-ajax[id]')) {
    final id = element.attributes['id']?.trim() ?? '';
    if (RegExp(r'^p\d+$').hasMatch(id)) tabs.add(id);
  }
  for (final anchor in document.querySelectorAll('a[href^="#p"]')) {
    final href = anchor.attributes['href']?.trim() ?? '';
    if (RegExp(r'^#p\d+$').hasMatch(href)) tabs.add(href.substring(1));
  }
  final sortedTabs = tabs.toList()
    ..sort((a, b) => int.parse(a.substring(1)).compareTo(int.parse(b.substring(1))));

  final markers = <String, HutatsuExtMuviProMarker>{};
  for (final element in document.querySelectorAll(
    '#muvipro_player_content_id, [data-post], [data-post-id]',
  )) {
    final postId = _attr(
      element,
      const <String>['data-id', 'data-post', 'data-post-id'],
    );
    if (postId == null || !RegExp(r'^\d+$').hasMatch(postId)) continue;
    markers[postId] = HutatsuExtMuviProMarker(
      postId: postId,
      dataType: _attr(element, const <String>['data-type']),
      tabs: List<String>.unmodifiable(sortedTabs),
    );
  }
  return List<HutatsuExtMuviProMarker>.unmodifiable(markers.values);
}

/// Ekstrak URL HLS dari halaman watch drakor.
///
/// Iframe `player/bunny.php?c=<base64 poster>&v=<base64 sumber>`:
/// parameter `v` terdecode menjadi URL `.m3u8` bertoken. URL HLS yang
/// terlihat langsung juga diambil. Token ber-expiry — pemanggil wajib
/// mengambil halaman watch segar per episode, bukan meng-cache URL ini.
List<Uri> extractHutatsuExtDrakorHlsSources(String html, Uri base) {
  final document = html_parser.parse(html);
  final found = <String, Uri>{};

  void addCandidate(String? raw) {
    if (raw == null) return;
    final url = _resolve(raw, base);
    if (url == null) return;
    if (!url.path.toLowerCase().endsWith('.m3u8')) return;
    found[url.toString()] = url;
  }

  for (final iframe in document.querySelectorAll('iframe')) {
    final src = _attr(iframe, const <String>['src', 'data-src']);
    if (src == null) continue;
    addCandidate(src);
    final parsed = Uri.tryParse(src);
    final encoded = parsed?.queryParameters['v'];
    if (encoded != null) {
      addCandidate(hutatsuExtTryDecodeBase64(encoded));
    }
  }
  for (final source in parseHutatsuExtSources(html, base)) {
    if (source.kind == HutatsuExtSourceKind.directHls) {
      found[source.url.toString()] = source.url;
    }
  }
  return List<Uri>.unmodifiable(found.values);
}

/// URL file subtitle yang BENAR-BENAR dinyatakan `<track>` di HTML.
///
/// Klaster C tidak terbukti punya file terpisah; hasil kosong adalah
/// jawaban jujur (hardsub menyatu / softsub-ui), bukan kegagalan.
List<Uri> parseHutatsuExtSubtitleTrackUrls(String html, Uri base) {
  final document = html_parser.parse(html);
  final found = <String, Uri>{};
  for (final track in document.querySelectorAll('track[src]')) {
    final url = _resolve(track.attributes['src'], base);
    if (url != null) found[url.toString()] = url;
  }
  return List<Uri>.unmodifiable(found.values);
}
