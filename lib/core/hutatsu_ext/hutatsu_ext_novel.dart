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
///
/// P0 RB2 isi ulang 8 (21 Des 2026, probe ulang dari lime):
/// menu genre situs berisi 50 genre (`/genre/<slug>`); halaman
/// genre `/genre/fantasy` 200 berisi 20 `.novel-title` + 10
/// sidebar `.hot-item` + `.pagination` (`?page=2` = 20 judul
/// BERBEDA, overlap 0; halaman jauh di luar jangkauan = 404;
/// genre tak dikenal = 404). Sebelumnya genre tidak terjangkau
/// sama sekali dari aplikasi. Sekarang `genre(page:)` mengambil
/// halaman genre + pagination-nya, slug di luar daftar situs
/// dijawab jujur tanpa fetch.
///
/// P0 RB2 isi ulang 13 (21 Des 2026, probe ulang dari lime):
/// halaman penulis `/a/<nama>` 200 — Guiltythree 2 buku asli
/// (Shadow Slave + Free Fall), Gu Zhen Ren 3 buku asli, plus
/// 10 sidebar `.hot-item`; penulis tak dikenal juga 200 tetapi
/// NOL buku asli (hanya sidebar), `?page=2` di luar jangkauan
/// nol buku asli. Baris buku penulis/cari/genre menaruh cover
/// `img.cover` di kolom sebelah judul (bukan di dalam tautan),
/// jadi cover hasil cari/genre selama ini kosong. Sekarang
/// `author(page:)` mengambil buku penulis itu saja (sidebar
/// dibuang, kosong dijawab jujur) dan parser mengambil cover
/// dari baris yang sama bila tautan judul tidak memuat gambar.
///
/// P0 RB2 isi ulang 14 (21 Des 2026, probe ulang dari lime):
/// menu situs menautkan empat daftar urut `/sort/<slug>` —
/// Latest Release (`latest`), Hot Novel (`top-hot-novel`),
/// Completed Novel (`completed`), Most Popular
/// (`top-view-novel`); tiap halaman 20 judul asli (baris
/// `.row`, cover `img.cover` di kolom sebelah judul) + 10
/// sidebar `.hot-item` + `.pagination` (`?page=2` = 20 judul
/// berikutnya — khusus `latest` situs sendiri overlap 12
/// judul dengan halaman 1, dedupe slug di UI yang menutup;
/// `top-hot-novel?page=99` nol judul asli; slug
/// urut tak dikenal 404). Sebelumnya daftar-daftar itu tidak
/// terjangkau dari aplikasi, katalog hanya campuran halaman
/// utama. Sekarang `sort(page:)` mengambil daftar urut itu
/// saja (sidebar dibuang, slug di luar daftar situs dijawab
/// jujur tanpa fetch).
/// P0 RB2 isi ulang 17 (21 Des 2026, probe ulang dari lime):
/// halaman penulis punya dua `select.list-filter-select` yang
/// sama dengan genre — "Sort novels" (`?sort=LASTEST|NEW|
/// ALL_TIME|RATING|CHAPTERS`, bawaan tanpa parameter) dan
/// "Filter by status" (`/a/<nama>/ongoing|completed`).
/// Guiltythree: bawaan Shadow Slave + Free Fall, ongoing
/// hanya Shadow Slave, completed hanya Free Fall, RATING
/// membalik urutan (Free Fall dulu); Gu Zhen Ren completed
/// hanya Reverend Insanity, ongoing 2 buku lain. Sebelumnya
/// keduanya tidak terjangkau dari halaman penulis aplikasi.
/// Sekarang `author(order:, status:)` mengambil kombinasi
/// itu; nilai di luar enam urutan/tiga status situs tidak
/// pernah ditawarkan.
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../logging/error_reporting.dart';
import '../playback/source_health_store.dart' show SourceOutcome;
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

/// Satu genre novel di situs sumber.
class HutatsuNovelGenre {
  const HutatsuNovelGenre({required this.slug, required this.name});

  /// Segmen URL `/genre/<slug>` di situs.
  final String slug;
  final String name;
}

/// Seluruh genre menu NovelBin (probe isi ulang 8: 50 genre
/// tertaut dari katalog situs, urutan situs dipertahankan).
const List<HutatsuNovelGenre> hutatsuNovelGenres = <HutatsuNovelGenre>[
  HutatsuNovelGenre(slug: 'action', name: 'Action'),
  HutatsuNovelGenre(slug: 'adventure', name: 'Adventure'),
  HutatsuNovelGenre(slug: 'comedy', name: 'Comedy'),
  HutatsuNovelGenre(slug: 'drama', name: 'Drama'),
  HutatsuNovelGenre(slug: 'eastern', name: 'Eastern'),
  HutatsuNovelGenre(slug: 'fan-fiction', name: 'Fan-fiction'),
  HutatsuNovelGenre(slug: 'fantasy', name: 'Fantasy'),
  HutatsuNovelGenre(slug: 'game', name: 'Game'),
  HutatsuNovelGenre(slug: 'gender-bender', name: 'Gender bender'),
  HutatsuNovelGenre(slug: 'general', name: 'General'),
  HutatsuNovelGenre(slug: 'harem', name: 'Harem'),
  HutatsuNovelGenre(slug: 'historical', name: 'Historical'),
  HutatsuNovelGenre(slug: 'horror', name: 'Horror'),
  HutatsuNovelGenre(slug: 'isekai', name: 'Isekai'),
  HutatsuNovelGenre(slug: 'josei', name: 'Josei'),
  HutatsuNovelGenre(slug: 'litrpg', name: 'Litrpg'),
  HutatsuNovelGenre(slug: 'magic', name: 'Magic'),
  HutatsuNovelGenre(slug: 'magical-realism', name: 'Magical realism'),
  HutatsuNovelGenre(slug: 'martial-arts', name: 'Martial arts'),
  HutatsuNovelGenre(slug: 'mature', name: 'Mature'),
  HutatsuNovelGenre(slug: 'mecha', name: 'Mecha'),
  HutatsuNovelGenre(slug: 'military', name: 'Military'),
  HutatsuNovelGenre(slug: 'movies', name: 'Movies'),
  HutatsuNovelGenre(slug: 'mystery', name: 'Mystery'),
  HutatsuNovelGenre(slug: 'psychological', name: 'Psychological'),
  HutatsuNovelGenre(slug: 'realistic', name: 'Realistic'),
  HutatsuNovelGenre(slug: 'reincarnation', name: 'Reincarnation'),
  HutatsuNovelGenre(slug: 'romance', name: 'Romance'),
  HutatsuNovelGenre(slug: 'school-life', name: 'School life'),
  HutatsuNovelGenre(slug: 'sci-fi', name: 'Sci-fi'),
  HutatsuNovelGenre(slug: 'seinen', name: 'Seinen'),
  HutatsuNovelGenre(slug: 'shoujo', name: 'Shoujo'),
  HutatsuNovelGenre(slug: 'shoujo-ai', name: 'Shoujo ai'),
  HutatsuNovelGenre(slug: 'shounen', name: 'Shounen'),
  HutatsuNovelGenre(slug: 'shounen-ai', name: 'Shounen ai'),
  HutatsuNovelGenre(slug: 'slice-of-life', name: 'Slice of life'),
  HutatsuNovelGenre(slug: 'smut', name: 'Smut'),
  HutatsuNovelGenre(slug: 'sports', name: 'Sports'),
  HutatsuNovelGenre(slug: 'supernatural', name: 'Supernatural'),
  HutatsuNovelGenre(slug: 'system', name: 'System'),
  HutatsuNovelGenre(slug: 'thriller', name: 'Thriller'),
  HutatsuNovelGenre(slug: 'tragedy', name: 'Tragedy'),
  HutatsuNovelGenre(slug: 'urban', name: 'Urban'),
  HutatsuNovelGenre(slug: 'wuxia', name: 'Wuxia'),
  HutatsuNovelGenre(slug: 'xianxia', name: 'Xianxia'),
  HutatsuNovelGenre(slug: 'xuanhuan', name: 'Xuanhuan'),
  HutatsuNovelGenre(slug: 'yaoi', name: 'Yaoi'),
  HutatsuNovelGenre(slug: 'yuri', name: 'Yuri'),
  HutatsuNovelGenre(slug: 'adult', name: 'Adult'),
  HutatsuNovelGenre(slug: 'ecchi', name: 'Ecchi'),
];

/// Satu daftar urut novel di situs sumber.
class HutatsuNovelSort {
  const HutatsuNovelSort({required this.slug, required this.name});

  /// Segmen URL `/sort/<slug>` di situs.
  final String slug;

  /// Label Indonesia untuk chip katalog.
  final String name;
}

/// Empat daftar urut menu NovelBin (probe isi ulang 14:
/// Latest Release, Hot Novel, Completed Novel, Most
/// Popular — urutan menu situs dipertahankan).
const List<HutatsuNovelSort> hutatsuNovelSorts = <HutatsuNovelSort>[
  HutatsuNovelSort(slug: 'latest', name: 'Terbaru'),
  HutatsuNovelSort(slug: 'top-hot-novel', name: 'Hot'),
  HutatsuNovelSort(slug: 'completed', name: 'Tamat'),
  HutatsuNovelSort(slug: 'top-view-novel', name: 'Terpopuler'),
];

/// Filter status pada daftar urut situs (`select`
/// `.list-filter-select` "Filter by status" di tiap halaman
/// urut NovelBin, probe isi ulang 15: All novels / Ongoing
/// only / Completed only menautkan `/sort/<slug>`,
/// `/sort/<slug>/ongoing`, `/sort/<slug>/completed`).
enum HutatsuNovelSortStatus {
  all('', 'Semua status'),
  ongoing('ongoing', 'Berjalan'),
  completed('completed', 'Tamat saja');

  const HutatsuNovelSortStatus(this.slug, this.name);

  /// Segmen URL sesudah slug daftar urut; kosong = semua.
  final String slug;

  /// Label Indonesia untuk chip katalog.
  final String name;
}

/// Urutan daftar genre situs (`select` `.list-filter-select`
/// "Sort novels" di tiap halaman genre NovelBin, probe isi
/// ulang 16: Popular this week tanpa parameter, Last
/// updated `?sort=LASTEST` [ejaan situs], Recently added
/// `?sort=NEW`, Top (most viewed) `?sort=ALL_TIME`, Top
/// rated `?sort=RATING`, Most chapters `?sort=CHAPTERS`).
/// Halaman genre juga punya filter status yang sama dengan
/// daftar urut (`/genre/<slug>/ongoing|completed`).
enum HutatsuNovelGenreOrder {
  popularWeek('', 'Populer minggu ini'),
  lastUpdated('LASTEST', 'Terakhir diperbarui'),
  recentlyAdded('NEW', 'Baru ditambah'),
  topViewed('ALL_TIME', 'Paling dilihat'),
  topRated('RATING', 'Rating tertinggi'),
  mostChapters('CHAPTERS', 'Chapter terbanyak');

  const HutatsuNovelGenreOrder(this.value, this.name);

  /// Nilai parameter `?sort=` situs; kosong = bawaan situs.
  final String value;

  /// Label Indonesia untuk chip katalog.
  final String name;
}

/// Satu buku di katalog/cari.
class HutatsuNovelItem {
  const HutatsuNovelItem({
    required this.title,
    required this.slug,
    required this.detailUrl,
    required this.coverUrl,
    this.latestChapter,
  });

  final String title;
  final String slug;
  final Uri detailUrl;
  final Uri? coverUrl;

  /// Chapter terakhir yang dinyatakan baris katalog situs
  /// (`.col-chap a span.chr-text`, probe isi 28); seksi top
  /// tanpa chapter = null jujur, tidak dikarang.
  final String? latestChapter;
}

/// Satu chapter dari arsip chapter.
class HutatsuNovelChapter {
  const HutatsuNovelChapter({required this.title, required this.url});

  final String title;
  final Uri url;
}

/// Detail buku + daftar chapter penuhnya. Metadata
/// (penulis/status/genre/nama lain/rating) dari blok info
/// detail situs (probe live 21 Des 2026 isi ulang 12:
/// `ul.info.info-meta` NovelBin) — sebelumnya ada di situs
/// tetapi tidak pernah ditampilkan aplikasi.
class HutatsuNovelDetail {
  const HutatsuNovelDetail({
    required this.title,
    required this.slug,
    required this.coverUrl,
    required this.synopsis,
    required this.chapters,
    this.author,
    this.status,
    this.alternativeNames,
    this.genres = const [],
    this.rating,
    this.ratingCount,
  });

  final String? title;
  final String slug;
  final Uri? coverUrl;
  final String? synopsis;
  final List<HutatsuNovelChapter> chapters;

  /// Penulis dari situs (`Author:`), null bila situs kosong.
  final String? author;

  /// Status mentah situs (`Ongoing`/`Completed`/…).
  final String? status;

  /// Nama alternatif situs, null bila tidak ada.
  final String? alternativeNames;

  /// Genre buku ini saja (chip di blok info detail, bukan
  /// menu genre global situs); hanya slug yang dikenal
  /// daftar genre situs supaya chip bisa dijelajahi.
  final List<HutatsuNovelGenre> genres;

  /// Rating situs skala 10 (`itemprop=ratingValue`).
  final double? rating;

  /// Jumlah penilaian situs (`itemprop=reviewCount`).
  final int? ratingCount;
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
/// di dalam tautan yang sama. Tautan chapter baris katalog
/// (`.col-chap`, isi 28) digabung jadi [HutatsuNovelItem.latestChapter]
/// buku yang sama (seksi top datang lebih dulu tanpa chapter);
/// duplikat slug dan buku sidebar rekomendasi (`.hot-item`,
/// bukan hasil cari) dibuang; urutan halaman dipertahankan.
List<HutatsuNovelItem> parseNovelBinCatalog(String html, Uri base) {
  final document = html_parser.parse(html);
  final seen = <String>{};
  final items = <HutatsuNovelItem>[];
  final indexBySlug = <String, int>{};
  final pendingChapter = <String, String>{};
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
    if (slug == null) {
      // Tautan chapter baris katalog: /b/<slug>/chapter-…
      final segments = url.pathSegments.where((e) => e.isNotEmpty).toList();
      if (segments.length == 3 &&
          segments.first == 'b' &&
          segments[2].startsWith('chapter')) {
        var chapter = _collapse(
          anchor.querySelector('.chr-text')?.text ?? '',
        );
        if (chapter.isEmpty) {
          chapter = _collapse(anchor.attributes['title'] ?? '');
        }
        if (chapter.isEmpty) chapter = _collapse(anchor.text);
        if (chapter.isNotEmpty) {
          final idx = indexBySlug[segments[1]];
          if (idx != null) {
            final old = items[idx];
            if (old.latestChapter == null) {
              items[idx] = HutatsuNovelItem(
                title: old.title,
                slug: old.slug,
                detailUrl: old.detailUrl,
                coverUrl: old.coverUrl,
                latestChapter: chapter,
              );
            }
          } else {
            pendingChapter.putIfAbsent(segments[1], () => chapter);
          }
        }
      }
      continue;
    }
    if (!seen.add(slug)) continue;
    var img = anchor.querySelector('img');
    if (img == null) {
      // Baris cari/genre/penulis: cover di kolom sebelah judul,
      // satu `.row` satu buku (probe isi ulang 13). Baris yang
      // memuat >1 buku tidak dipakai supaya cover tidak tertukar.
      Element? row = anchor.parent;
      while (row != null && !row.classes.contains('row')) {
        row = row.parent;
      }
      if (row != null) {
        final rowSlugs = <String>{};
        for (final a in row.querySelectorAll('a[href]')) {
          final s = novelBinSlugOf(base.resolve(a.attributes['href'] ?? ''));
          if (s != null) rowSlugs.add(s);
        }
        if (rowSlugs.length == 1) {
          img = row.querySelector('img.cover') ?? row.querySelector('img');
        }
      }
    }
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
        latestChapter: pendingChapter[slug],
      ),
    );
    indexBySlug[slug] = items.length - 1;
  }
  return items;
}

/// Parse metadata detail NovelBin (tanpa daftar chapter — itu dari
/// arsip ajax). Slug diambil dari `data-novel-id`, fallback URL.
/// Penulis/status/nama lain/genre HANYA dari blok info detail
/// `ul.info.info-meta` (probe live 21 Des 2026: Shadow Slave
/// Author Guiltythree, Genre Action/Adventure/Fantasy/Romance/
/// Supernatural, Status Ongoing, rating 8.8 dari 152511;
/// Reverend Insanity Completed + nama alternatif) — tautan
/// genre menu global situs (50 genre) tidak boleh bocor jadi
/// genre buku ini. Rating dari `itemprop` schema.org.
({
  String? title,
  String slug,
  Uri? coverUrl,
  String? synopsis,
  String? author,
  String? status,
  String? alternativeNames,
  List<HutatsuNovelGenre> genres,
  double? rating,
  int? ratingCount,
})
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
  String? author;
  String? status;
  String? alternativeNames;
  final genres = <HutatsuNovelGenre>[];
  final knownGenres = {for (final g in hutatsuNovelGenres) g.slug: g};
  for (final li in document.querySelectorAll('ul.info-meta li')) {
    final label = _collapse(li.querySelector('h3')?.text ?? '')
        .replaceAll(':', '')
        .trim()
        .toLowerCase();
    // Nilai = teks li tanpa label h3-nya.
    final cloneText = _collapse(li.text);
    final labelText = _collapse(li.querySelector('h3')?.text ?? '');
    var value = cloneText;
    if (labelText.isNotEmpty && value.startsWith(labelText)) {
      value = value.substring(labelText.length).trim();
    }
    switch (label) {
      case 'author':
        final linkText = _collapse(li.querySelector('a')?.text ?? '');
        author = (linkText.isNotEmpty ? linkText : value).isEmpty
            ? null
            : (linkText.isNotEmpty ? linkText : value);
      case 'status':
        status = value.isEmpty ? null : value;
      case 'alternative names':
        alternativeNames = value.isEmpty ? null : value;
      case 'genre':
        for (final a in li.querySelectorAll('a[href]')) {
          final href = a.attributes['href']?.trim() ?? '';
          final segments = url
              .resolve(href)
              .pathSegments
              .where((seg) => seg.isNotEmpty)
              .toList();
          if (segments.length != 2 || segments.first != 'genre') continue;
          final genre = knownGenres[segments[1]];
          if (genre != null && !genres.any((g) => g.slug == genre.slug)) {
            genres.add(genre);
          }
        }
    }
  }
  final ratingRaw = double.tryParse(
    _collapse(
      document.querySelector('[itemprop="ratingValue"]')?.text ?? '',
    ),
  );
  // Rating di luar skala 10 situs = junk, bukan rating jujur.
  final rating = (ratingRaw != null && ratingRaw > 0 && ratingRaw <= 10)
      ? ratingRaw
      : null;
  final ratingCountRaw = int.tryParse(
    _collapse(
      document.querySelector('[itemprop="reviewCount"]')?.text ?? '',
    ).replaceAll(RegExp(r'[^0-9]'), ''),
  );
  final ratingCount =
      (ratingCountRaw != null && ratingCountRaw > 0) ? ratingCountRaw : null;
  return (
    title: title.isEmpty ? null : title,
    slug: slug,
    coverUrl: (coverRaw == null || coverRaw.isEmpty)
        ? null
        : url.resolve(coverRaw),
    synopsis: synopsis.isEmpty ? null : synopsis,
    author: author,
    status: status,
    alternativeNames: alternativeNames,
    genres: genres,
    rating: rating,
    ratingCount: ratingCount,
  );
}

/// Parse arsip chapter ajax: tautan `/b/<slug>/chapter-…` urut
/// naik seperti dikirim situs, label dari teks tautan
/// (`span.chapter-title`), duplikat URL dibuang. Slug typo
/// situs tetap chapter bila berlabel `Chapter N`
/// (probe live 21 Des 2026 Shadow Slave 3.276 chapter:
/// `chatper-276`, `chaoter-2843`, `translate` = Chapter 2244
/// hilang dari daftar sebelum perbaikan ini).
List<HutatsuNovelChapter> parseNovelBinChapters(String html, Uri base) {
  final document = html_parser.parse(html);
  final seen = <String>{};
  final chapters = <HutatsuNovelChapter>[];
  for (final anchor in document.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href']?.trim() ?? '';
    if (href.isEmpty) continue;
    final url = base.resolve(href);
    final segments = url.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length != 3 || segments.first != 'b') continue;
    final label = _collapse(anchor.text);
    final isChapter = segments[2].startsWith('chapter') ||
        anchor.querySelector('.chapter-title') != null ||
        RegExp(r'^chapter\s+\d', caseSensitive: false).hasMatch(label);
    if (!isChapter) continue;
    if (!seen.add(url.toString())) continue;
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
    final pageGroup = match.group(1);
    if (pageGroup == null) continue;
    final target = int.tryParse(pageGroup);
    if (target != null && target > currentPage) return true;
  }
  return false;
}

/// AY22: pencatat kesehatan sumber bawaan novel. Dipanggil
/// sekali per pengambilan jaringan nyata (katalog/cari/genre/
/// detail/chapter): sukses berisi = ok, sukses kosong terbaca =
/// empty (sumber hidup), HTTP gagal/lempar = error. Blacklist
/// dan masukan kosong lokal tidak dicatat — bukan kegagalan
/// sumber. Tanpa callback, klien berperilaku seperti semula.
typedef HutatsuNovelHealthRecorder =
    void Function(String siteId, SourceOutcome outcome, int responseMs);

/// Klien novel bawaan: katalog/cari → detail+chapter → teks,
/// langsung dari website sumber, nol input pengguna.
class HutatsuNovelClient {
  HutatsuNovelClient({
    required HutatsuExtFetcher fetch,
    HutatsuNovelHealthRecorder? onHealth,
  }) : _fetch = fetch,
       _onHealth = onHealth;

  final HutatsuExtFetcher _fetch;
  final HutatsuNovelHealthRecorder? _onHealth;

  void _record(String siteId, SourceOutcome outcome, Stopwatch sw) =>
      _onHealth?.call(siteId, outcome, sw.elapsedMilliseconds);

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
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(url);
      if (!res.ok) {
        _record(site.id, SourceOutcome.error, sw);
        return HutatsuNovelCatalogResult(
          items: const [],
          error: '${site.name} menjawab HTTP ${res.statusCode}.',
        );
      }
      final items = parseNovelBinCatalog(res.body, res.finalUrl);
      _record(
        site.id,
        items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        sw,
      );
      return HutatsuNovelCatalogResult(
        items: items,
        error: items.isEmpty ? emptyError : null,
        page: page,
        hasNext: items.isNotEmpty &&
            parseNovelBinHasNext(res.body, page),
      );
    } catch (e) {
      _record(site.id, SourceOutcome.error, sw);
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

  /// Jelajahi satu genre situs (`/genre/<slug>` terbukti 200,
  /// urutan `?sort=` + filter status `/ongoing|completed`
  /// probe isi ulang 16: Fantasy Rating/Terakhir/Berbaru
  /// overlap 0/20 dengan bawaan, Tamat saja 5/20,
  /// 20 judul/halaman + pagination, isi ulang 8). Slug di luar
  /// daftar genre situs tidak diambil ke jaringan; halaman di
  /// luar jangkauan (situs 404/kosong) menjawab jujur.
  Future<HutatsuNovelCatalogResult> genre(
    HutatsuNovelSite site,
    HutatsuNovelGenre genre, {
    int page = 1,
    HutatsuNovelGenreOrder order = HutatsuNovelGenreOrder.popularWeek,
    HutatsuNovelSortStatus status = HutatsuNovelSortStatus.all,
  }) {
    final pageNo = page < 1 ? 1 : page;
    if (!hutatsuNovelGenres.any((g) => g.slug == genre.slug)) {
      return Future.value(
        HutatsuNovelCatalogResult(
          items: const [],
          error: 'Genre "${genre.name}" tidak ada di ${site.name}.',
        ),
      );
    }
    final query = <String>[
      if (order.value.isNotEmpty) 'sort=${order.value}',
      if (pageNo > 1) 'page=$pageNo',
    ];
    final label = '${genre.name}'
        '${order == HutatsuNovelGenreOrder.popularWeek ? '' : ' ${order.name}'}'
        '${status == HutatsuNovelSortStatus.all ? '' : ' ${status.name}'}';
    return _catalogPage(
      site,
      site.baseUrl.resolve(
        '/genre/${genre.slug}'
        '${status.slug.isEmpty ? '' : '/${status.slug}'}'
        '${query.isEmpty ? '' : '?${query.join('&')}'}',
      ),
      emptyError: pageNo > 1
          ? 'Tidak ada novel lagi di genre $label '
              'di ${site.name}.'
          : 'Tidak ada novel di genre $label di ${site.name}.',
      page: pageNo,
    );
  }

  /// Buku-buku satu penulis (`/a/<nama>` terbukti 200, isi
  /// ulang 13) dengan urutan `?sort=` + filter status
  /// `/ongoing|completed` situs (probe isi ulang 17:
  /// Guiltythree ongoing hanya Shadow Slave, completed
  /// hanya Free Fall, RATING membalik urutan). Nama kosong
  /// tidak diambil ke jaringan; penulis tak dikenal dijawab
  /// situs 200 tanpa buku asli (hanya sidebar hot) dan itu
  /// dijawab jujur kosong, bukan sidebar.
  Future<HutatsuNovelCatalogResult> author(
    HutatsuNovelSite site,
    String name, {
    int page = 1,
    HutatsuNovelGenreOrder order = HutatsuNovelGenreOrder.popularWeek,
    HutatsuNovelSortStatus status = HutatsuNovelSortStatus.all,
  }) {
    final authorName = name.trim();
    final pageNo = page < 1 ? 1 : page;
    if (authorName.isEmpty) {
      return Future.value(
        const HutatsuNovelCatalogResult(
          items: [],
          error: 'Nama penulis kosong.',
        ),
      );
    }
    final query = <String>[
      if (order.value.isNotEmpty) 'sort=${order.value}',
      if (pageNo > 1) 'page=$pageNo',
    ];
    final label = '"$authorName"'
        '${order == HutatsuNovelGenreOrder.popularWeek ? '' : ' ${order.name}'}'
        '${status == HutatsuNovelSortStatus.all ? '' : ' ${status.name}'}';
    return _catalogPage(
      site,
      site.baseUrl.resolve(
        '/a/${Uri.encodeComponent(authorName)}'
        '${status.slug.isEmpty ? '' : '/${status.slug}'}'
        '${query.isEmpty ? '' : '?${query.join('&')}'}',
      ),
      emptyError: pageNo > 1
          ? 'Tidak ada buku lagi oleh $label di ${site.name}.'
          : 'Tidak ada buku oleh $label yang terbaca '
              'di ${site.name}.',
      page: pageNo,
    );
  }

  /// Daftar urut situs (`/sort/<slug>` terbukti 200, 20
  /// judul/halaman + pagination, isi ulang 14) dengan filter
  /// status situs (`/sort/<slug>/ongoing|completed`, probe
  /// isi ulang 15: Hot+Tamat hanya overlap 1/20 dengan Hot,
  /// Terpopuler+Tamat 5/20 — daftar nyata berbeda). Slug di
  /// luar daftar urut situs tidak diambil ke jaringan;
  /// halaman di luar jangkauan (situs kosong) menjawab jujur.
  Future<HutatsuNovelCatalogResult> sort(
    HutatsuNovelSite site,
    HutatsuNovelSort sort, {
    int page = 1,
    HutatsuNovelSortStatus status = HutatsuNovelSortStatus.all,
  }) {
    final pageNo = page < 1 ? 1 : page;
    if (!hutatsuNovelSorts.any((g) => g.slug == sort.slug)) {
      return Future.value(
        HutatsuNovelCatalogResult(
          items: const [],
          error: 'Daftar urut "${sort.name}" tidak ada di ${site.name}.',
        ),
      );
    }
    final label = status == HutatsuNovelSortStatus.all
        ? sort.name
        : '${sort.name} ${status.name}';
    return _catalogPage(
      site,
      site.baseUrl.resolve(
        '/sort/${sort.slug}'
        '${status.slug.isEmpty ? '' : '/${status.slug}'}'
        '${pageNo > 1 ? '?page=$pageNo' : ''}',
      ),
      emptyError: pageNo > 1
          ? 'Tidak ada novel lagi di daftar $label '
              'di ${site.name}.'
          : 'Tidak ada novel di daftar $label di ${site.name}.',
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
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(detailUrl);
      if (!res.ok) {
        _record(site.id, SourceOutcome.error, sw);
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
        } catch (e) {
          // Ajax gagal: daftar sebagian dari detail tetap dipakai.
          ErrorReporting.warning(
            'swallowed ${e.runtimeType} in novel chapter ajax fetch',
            context: 'hutatsu_ext',
          );
        }
      }
      _record(
        site.id,
        chapters.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        sw,
      );
      return HutatsuNovelDetailResult(
        detail: HutatsuNovelDetail(
          title: meta.title,
          slug: meta.slug,
          coverUrl: meta.coverUrl,
          synopsis: meta.synopsis,
          chapters: chapters,
          author: meta.author,
          status: meta.status,
          alternativeNames: meta.alternativeNames,
          genres: meta.genres,
          rating: meta.rating,
          ratingCount: meta.ratingCount,
        ),
        error: chapters.isEmpty
            ? 'Daftar chapter belum terbaca dari ${site.name}.'
            : null,
      );
    } catch (e) {
      _record(site.id, SourceOutcome.error, sw);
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
    final siteId = hutatsuNovelSites
        .where((s) => s.baseUrl.host == chapterUrl.host)
        .map((s) => s.id)
        .firstOrNull;
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(chapterUrl);
      if (!res.ok) {
        if (siteId != null) _record(siteId, SourceOutcome.error, sw);
        return HutatsuNovelTextResult(
          title: null,
          paragraphs: const [],
          error: 'Chapter menjawab HTTP ${res.statusCode} dari '
              '${chapterUrl.host}.',
        );
      }
      final parsed = parseNovelBinChapterText(res.body);
      if (siteId != null) {
        _record(
          siteId,
          parsed.paragraphs.isEmpty
              ? SourceOutcome.empty
              : SourceOutcome.ok,
          sw,
        );
      }
      return HutatsuNovelTextResult(
        title: parsed.title,
        paragraphs: parsed.paragraphs,
        error: parsed.paragraphs.isEmpty
            ? 'Teks chapter belum terbaca dari halaman ini.'
            : null,
      );
    } catch (e) {
      if (siteId != null) _record(siteId, SourceOutcome.error, sw);
      return HutatsuNovelTextResult(
        title: null,
        paragraphs: const [],
        error: 'Gagal mengambil chapter: $e',
      );
    }
  }
}
