/// Ekstensi novel bawaan Hutatsu (P0 RB2 isi ulang 2, 21 Des 2026).
///
/// Gap terbukti audit daytona2: fresh install NOVEL kosong — tidak
/// ada ekstensi bawaan novel. Metode owner: website sumber
/// dikunjungi dan dipelajari dulu dari mesin lime sebelum kode ini
/// ditulis; yang terbukti ke situs asli 21 Des 2026:
///
/// * novelbin.com: katalog GET `/` 200 (52 buku unik, tautan
///   `/b/<slug>`, cover `images.novelbin.com/novel_150_223/<slug>.jpg`,
///   judul di atribut `title`); cari GET `/search?keyword=` 200.
/// * Detail GET `/b/<slug>` 200: judul `h1`, cover `og:image`,
///   deskripsi `.desc-text`, slug di `data-novel-id`; daftar chapter
///   di halaman detail hanya sebagian (±31 tautan).
/// * Daftar chapter penuh: GET ajax
///   `/ajax/chapter-archive?novelId=<slug>` 200 — untuk
///   *Evolution Starts Apocalypse* 996 chapter unik urut naik
///   (Chapter 1 … Chapter 999), label `span.chapter-title`.
/// * Isi chapter GET `/b/<slug>/chapter-…` 200: teks di
///   `#chr-content.chr-c` sebagai `<p>` berurutan (chapter 1 buku
///   di atas: 245 paragraf terbaca).
///
/// Kandidat novel Indonesia yang dicoba (meionovel.id,
/// sakuranovel.id) menjawab 403 Cloudflare dan novelfull.com /
/// gutendex.com juga 403 — sesuai aturan blacklist tidak di-retry
/// dan tidak masuk katalog. NovelBin berbahasa Inggris; itu
/// dinyatakan apa adanya, bukan diklaim Indonesia.
///
/// Fetcher diinjeksi (sama dengan klien film): produksi Dio,
/// test fake. Host blacklist tidak pernah diambil.
///
/// P0 RB2 isi ulang 6 (21 Des 2026, probe ulang dari lime):
/// halaman cari `/search?keyword=hogwarts` 200 berisi 20 hasil
/// asli (`.novel-title`) PLUS 10 buku sidebar rekomendasi
/// (`.row.hot-item`); cari tanpa hasil
/// (`keyword=zzzqqqxxxnothing`) 200 berisi NOL hasil tapi tetap
/// 10 buku sidebar itu. Parser lama mengambil semua tautan
/// `/b/<slug>`, jadi cari kosong menampilkan buku acak sidebar
/// seolah hasil. Sekarang tautan di dalam `.hot-item` dibuang
/// dan cari kosong menjawab jujur tidak ada yang cocok.
/// Katalog `/` tidak punya `.hot-item` (50 buku), tidak berubah.
///
/// P0 RB2 isi ulang 7 (21 Des 2026, probe ulang dari lime):
/// katalog `/` TIDAK berpaginasi (`/?page=2` 200 berisi 50 buku
/// yang sama persis, nol markup pagination), tetapi cari
/// `/search?keyword=hogwarts` berpaginasi nyata: halaman 1 =
/// 20 hasil, `&page=2` = 20 hasil BERBEDA, markup
/// `.pagination` berisi tautan `page=N`; `&page=99` = nol hasil.
/// Sebelumnya UI hanya pernah menampilkan halaman 1 hasil cari.
/// Sekarang `search(page:)` mengambil halaman berikutnya dan
/// `hasNext` dibaca dari tautan pagination yang lebih besar dari
/// halaman kini (tautan `li.disabled` diabaikan).
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'hutatsu_ext_catalog.dart';
import 'hutatsu_ext_client.dart';

/// Entri katalog novel bawaan yang terbukti hidup.
class HutatsuNovelSite {
  const HutatsuNovelSite({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.language,
    required this.note,
  });

  final String id;
  final String name;
  final Uri baseUrl;

  /// Bahasa konten (BCP-47 sederhana).
  final String language;
  final String note;
}

/// Situs novel bawaan: hanya yang rantai katalog→detail→chapter→
/// teksnya terbukti ke website asli (lihat header berkas).
final List<HutatsuNovelSite> hutatsuNovelSites = <HutatsuNovelSite>[
  HutatsuNovelSite(
    id: 'novelbin',
    name: 'NovelBin',
    baseUrl: Uri.parse('https://novelbin.com/'),
    language: 'en',
    note:
        'Katalog/detail/ajax chapter/teks terbukti 21 Des 2026 '
        'dari lime. Konten Inggris, katalog campuran situs.',
  ),
];

/// Satu buku di katalog/cari.
class HutatsuNovelItem {
  const HutatsuNovelItem({
    required this.title,
    required this.slug,
    required this.detailUrl,
    required this.coverUrl,
  });

  final String title;
  final String slug;
  final Uri detailUrl;
  final Uri? coverUrl;
}

/// Satu chapter dari arsip chapter.
class HutatsuNovelChapter {
  const HutatsuNovelChapter({required this.title, required this.url});

  final String title;
  final Uri url;
}

/// Detail buku + daftar chapter penuhnya.
class HutatsuNovelDetail {
  const HutatsuNovelDetail({
    required this.title,
    required this.slug,
    required this.coverUrl,
    required this.synopsis,
    required this.chapters,
  });

  final String? title;
  final String slug;
  final Uri? coverUrl;
  final String? synopsis;
  final List<HutatsuNovelChapter> chapters;
}

/// Hasil katalog/cari: item atau pesan jujur.
class HutatsuNovelCatalogResult {
  const HutatsuNovelCatalogResult({
    required this.items,
    required this.error,
    this.page = 1,
    this.hasNext = false,
  });

  final List<HutatsuNovelItem> items;
  final String? error;

  /// Halaman hasil ini (1-based; katalog selalu 1).
  final int page;

  /// Situs masih punya halaman hasil sesudah halaman ini
  /// (tautan `.pagination` NovelBin, isi ulang 7).
  final bool hasNext;
}

/// Hasil detail: detail atau pesan jujur.
class HutatsuNovelDetailResult {
  const HutatsuNovelDetailResult({required this.detail, required this.error});

  final HutatsuNovelDetail? detail;
  final String? error;
}

/// Hasil teks chapter: paragraf terbaca atau pesan jujur.
class HutatsuNovelTextResult {
  const HutatsuNovelTextResult({
    required this.title,
    required this.paragraphs,
    required this.error,
  });

  final String? title;
  final List<String> paragraphs;
  final String? error;
}

String _collapse(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Slug buku dari URL `/b/<slug>` (tanpa segmen chapter), atau
/// null bila bukan URL buku NovelBin.
String? novelBinSlugOf(Uri url) {
  final segments = url.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length != 2 || segments.first != 'b') return null;
  return segments[1];
}

/// Parse katalog/cari NovelBin: tautan `/b/<slug>` + judul
/// (atribut `title`, fallback teks/`alt` cover) + cover `<img>`
/// di dalam tautan yang sama. Tautan chapter (`/b/<slug>/chapter-…`),
/// duplikat slug, dan buku sidebar rekomendasi (`.hot-item`,
/// bukan hasil cari) dibuang; urutan halaman dipertahankan.
List<HutatsuNovelItem> parseNovelBinCatalog(String html, Uri base) {
  final document = html_parser.parse(html);
  final seen = <String>{};
  final items = <HutatsuNovelItem>[];
  for (final anchor in document.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href']?.trim() ?? '';
    if (href.isEmpty) continue;
    // Sidebar "hot" bukan katalog/hasil cari (isi ulang 6).
    Element? ancestor = anchor.parent;
    var inHotSidebar = false;
    while (ancestor != null) {
      if (ancestor.classes.contains('hot-item')) {
        inHotSidebar = true;
        break;
      }
      ancestor = ancestor.parent;
    }
    if (inHotSidebar) continue;
    final url = base.resolve(href);
    final slug = novelBinSlugOf(url);
    if (slug == null || !seen.add(slug)) continue;
    final img = anchor.querySelector('img');
    var title = _collapse(anchor.attributes['title'] ?? '');
    if (title.isEmpty) title = _collapse(img?.attributes['alt'] ?? '');
    if (title.isEmpty) title = _collapse(anchor.text);
    if (title.isEmpty) continue;
    final coverRaw =
        img?.attributes['data-src']?.trim() ?? img?.attributes['src']?.trim();
    items.add(
      HutatsuNovelItem(
        title: title,
        slug: slug,
        detailUrl: url,
        coverUrl: (coverRaw == null || coverRaw.isEmpty)
            ? null
            : base.resolve(coverRaw),
      ),
    );
  }
  return items;
}

/// Parse metadata detail NovelBin (tanpa daftar chapter — itu dari
/// arsip ajax). Slug diambil dari `data-novel-id`, fallback URL.
({String? title, String slug, Uri? coverUrl, String? synopsis})
parseNovelBinDetailMeta(String html, Uri url) {
  final document = html_parser.parse(html);
  final slug =
      document.querySelector('[data-novel-id]')?.attributes['data-novel-id'] ??
      novelBinSlugOf(url) ??
      '';
  final title = _collapse(document.querySelector('h1')?.text ?? '');
  final coverRaw = document
      .querySelector('meta[property="og:image"]')
      ?.attributes['content']
      ?.trim();
  final desc = document.querySelector('.desc-text');
  final synopsis = desc == null ? '' : _collapse(desc.text);
  return (
    title: title.isEmpty ? null : title,
    slug: slug,
    coverUrl: (coverRaw == null || coverRaw.isEmpty)
        ? null
        : url.resolve(coverRaw),
    synopsis: synopsis.isEmpty ? null : synopsis,
  );
}

/// Parse arsip chapter ajax: tautan `/b/<slug>/chapter-…` urut
/// naik seperti dikirim situs, label dari teks tautan
/// (`span.chapter-title`), duplikat URL dibuang.
List<HutatsuNovelChapter> parseNovelBinChapters(String html, Uri base) {
  final document = html_parser.parse(html);
  final seen = <String>{};
  final chapters = <HutatsuNovelChapter>[];
  for (final anchor in document.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href']?.trim() ?? '';
    if (href.isEmpty) continue;
    final url = base.resolve(href);
    final segments = url.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length != 3 ||
        segments.first != 'b' ||
        !segments[2].startsWith('chapter')) {
      continue;
    }
    if (!seen.add(url.toString())) continue;
    final label = _collapse(anchor.text);
    chapters.add(
      HutatsuNovelChapter(
        title: label.isEmpty ? segments[2] : label,
        url: url,
      ),
    );
  }
  return chapters;
}

/// Parse isi chapter: paragraf `<p>` di `#chr-content`. Script/
/// style/iklan di dalam wadah tidak ikut: hanya teks `<p>` yang
/// tidak kosong. Judul dari `<title>` halaman bila ada.
({String? title, List<String> paragraphs}) parseNovelBinChapterText(
  String html,
) {
  final document = html_parser.parse(html);
  final title = _collapse(document.querySelector('title')?.text ?? '');
  final container = document.querySelector('#chr-content');
  final paragraphs = <String>[];
  if (container != null) {
    for (final Element p in container.querySelectorAll('p')) {
      final text = _collapse(p.text);
      if (text.isNotEmpty) paragraphs.add(text);
    }
  }
  return (title: title.isEmpty ? null : title, paragraphs: paragraphs);
}

/// Apakah halaman cari NovelBin masih punya halaman sesudah
/// [currentPage]: ada tautan `.pagination` ke `page=N` dengan
/// N > halaman kini dan `li` induknya tidak `disabled`
/// (probe isi ulang 7: halaman 1 menautkan page=2…, halaman
/// terakhir/99 tidak menautkan halaman yang lebih besar).
bool parseNovelBinHasNext(String html, int currentPage) {
  final document = html_parser.parse(html);
  for (final anchor in document.querySelectorAll('.pagination a[href]')) {
    final li = anchor.parent;
    if (li != null && li.classes.contains('disabled')) continue;
    final href = anchor.attributes['href'] ?? '';
    final match = RegExp(r'[?&]page=(\d+)').firstMatch(href);
    if (match == null) continue;
    final target = int.tryParse(match.group(1)!);
    if (target != null && target > currentPage) return true;
  }
  return false;
}

/// Klien novel bawaan: katalog/cari → detail+chapter → teks,
/// langsung dari website sumber, nol input pengguna.
class HutatsuNovelClient {
  HutatsuNovelClient({required HutatsuExtFetcher fetch}) : _fetch = fetch;

  final HutatsuExtFetcher _fetch;

  Future<HutatsuNovelCatalogResult> _catalogPage(
    HutatsuNovelSite site,
    Uri url, {
    required String emptyError,
    int page = 1,
  }) async {
    if (isHutatsuExtBlacklistedHost(url.host)) {
      return const HutatsuNovelCatalogResult(
        items: [],
        error: 'Situs blacklist, tidak diambil.',
      );
    }
    try {
      final res = await _fetch(url);
      if (!res.ok) {
        return HutatsuNovelCatalogResult(
          items: const [],
          error: '${site.name} menjawab HTTP ${res.statusCode}.',
        );
      }
      final items = parseNovelBinCatalog(res.body, res.finalUrl);
      return HutatsuNovelCatalogResult(
        items: items,
        error: items.isEmpty ? emptyError : null,
        page: page,
        hasNext: items.isNotEmpty &&
            parseNovelBinHasNext(res.body, page),
      );
    } catch (e) {
      return HutatsuNovelCatalogResult(
        items: const [],
        error: 'Gagal mengambil katalog ${site.name}: $e',
      );
    }
  }

  /// Katalog halaman pertama situs.
  Future<HutatsuNovelCatalogResult> catalog(HutatsuNovelSite site) =>
      _catalogPage(
        site,
        site.baseUrl,
        emptyError:
            '${site.name} tidak memberi item katalog yang terbaca.',
      );

  /// Cari judul di situs (`/search?keyword=` terbukti 200).
  /// Kata kunci kosong tidak diambil ke jaringan; cari tanpa
  /// hasil menjawab jujur (bukan buku sidebar, isi ulang 6).
  Future<HutatsuNovelCatalogResult> search(
    HutatsuNovelSite site,
    String query, {
    int page = 1,
  }) {
    final keyword = query.trim();
    final pageNo = page < 1 ? 1 : page;
    if (keyword.isEmpty) {
      return Future.value(
        const HutatsuNovelCatalogResult(
          items: [],
          error: 'Kata kunci pencarian kosong.',
        ),
      );
    }
    return _catalogPage(
      site,
      site.baseUrl.resolve(
        '/search?keyword=${Uri.encodeQueryComponent(keyword)}'
        '${pageNo > 1 ? '&page=$pageNo' : ''}',
      ),
      emptyError: pageNo > 1
          ? 'Tidak ada hasil lagi untuk "$keyword" di ${site.name}.'
          : 'Tidak ada novel yang cocok dengan "$keyword" di '
              '${site.name}.',
      page: pageNo,
    );
  }

  /// Detail buku + daftar chapter penuh dari arsip ajax. Bila ajax
  /// gagal/kosong, chapter yang terlihat di halaman detail dipakai
  /// apa adanya (jujur sebagian), bukan dikarang.
  Future<HutatsuNovelDetailResult> detail(
    HutatsuNovelSite site,
    Uri detailUrl,
  ) async {
    if (isHutatsuExtBlacklistedHost(detailUrl.host)) {
      return const HutatsuNovelDetailResult(
        detail: null,
        error: 'Situs blacklist, tidak diambil.',
      );
    }
    try {
      final res = await _fetch(detailUrl);
      if (!res.ok) {
        return HutatsuNovelDetailResult(
          detail: null,
          error: 'Detail menjawab HTTP ${res.statusCode} dari '
              '${detailUrl.host}.',
        );
      }
      final meta = parseNovelBinDetailMeta(res.body, res.finalUrl);
      var chapters = parseNovelBinChapters(res.body, res.finalUrl);
      if (meta.slug.isNotEmpty) {
        try {
          final ajax = await _fetch(
            site.baseUrl.resolve(
              '/ajax/chapter-archive?novelId=${Uri.encodeQueryComponent(meta.slug)}',
            ),
            referer: res.finalUrl.toString(),
          );
          if (ajax.ok) {
            final full = parseNovelBinChapters(ajax.body, ajax.finalUrl);
            if (full.length > chapters.length) chapters = full;
          }
        } catch (_) {
          // Ajax gagal: daftar sebagian dari detail tetap dipakai.
        }
      }
      return HutatsuNovelDetailResult(
        detail: HutatsuNovelDetail(
          title: meta.title,
          slug: meta.slug,
          coverUrl: meta.coverUrl,
          synopsis: meta.synopsis,
          chapters: chapters,
        ),
        error: chapters.isEmpty
            ? 'Daftar chapter belum terbaca dari ${site.name}.'
            : null,
      );
    } catch (e) {
      return HutatsuNovelDetailResult(
        detail: null,
        error: 'Gagal mengambil detail: $e',
      );
    }
  }

  /// Teks satu chapter, paragraf terbaca dari `#chr-content`.
  Future<HutatsuNovelTextResult> chapterText(Uri chapterUrl) async {
    if (isHutatsuExtBlacklistedHost(chapterUrl.host)) {
      return const HutatsuNovelTextResult(
        title: null,
        paragraphs: [],
        error: 'Situs blacklist, tidak diambil.',
      );
    }
    try {
      final res = await _fetch(chapterUrl);
      if (!res.ok) {
        return HutatsuNovelTextResult(
          title: null,
          paragraphs: const [],
          error: 'Chapter menjawab HTTP ${res.statusCode} dari '
              '${chapterUrl.host}.',
        );
      }
      final parsed = parseNovelBinChapterText(res.body);
      return HutatsuNovelTextResult(
        title: parsed.title,
        paragraphs: parsed.paragraphs,
        error: parsed.paragraphs.isEmpty
            ? 'Teks chapter belum terbaca dari halaman ini.'
            : null,
      );
    } catch (e) {
      return HutatsuNovelTextResult(
        title: null,
        paragraphs: const [],
        error: 'Gagal mengambil chapter: $e',
      );
    }
  }
}
