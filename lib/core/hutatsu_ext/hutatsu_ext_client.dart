/// Klien ekstensi film/drakor bawaan Hutatsu (P0 RB2, 21 Des 2026).
///
/// Berbeda dari seam artefak terkelola (index belum diterbitkan),
/// ekstensi bawaan ini mengambil data langsung dari website sumber
/// resmi klaster C — nol input pengguna, nol unduhan artefak.
/// Mekanisme terbukti ke situs asli 21 Des 2026 dari mesin lime:
/// * lk21layarkacafilm (redirect lk21layarkaca21film.com): katalog
///   GET `/`, detail `/trending/SLUG-TAHUN/`, penanda
///   `#muvipro_player_content_id` data-id, lalu POST
///   `/wp-admin/admin-ajax.php` `action=muvipro_player_content&
///   tab=pN&post_id=ID` -> iframe embed per server (3 server
///   terbukti: abyssplayer, morencius, hgcloud).
/// * klikxxi.app: pola MuviPro sama, 5 tab, POST terbukti
///   mengembalikan iframe streamasia.
/// * bioskopkeren.top: katalog `article.bk-kartu` terbukti;
///   halaman detail menjawab 403 ke klien non-browser saat probe,
///   jadi servernya dilaporkan jujur kosong, bukan dikarang.
/// * drakorid.to: katalog `/nonton/SLUG-TAHUN/`, detail memuat
///   nomor episode 1..N; HLS per episode diambil segar.
///
/// P0 RB2 isi ulang 10 (21 Des 2026, probe ulang dari lime):
/// sebelumnya katalog film hanya halaman pertama, judul di
/// luar itu tidak terjangkau. Cari WordPress `/?s=<kata>`
/// terbukti nyata: lk21 15 hasil avengers, klikxxi.app 8,
/// kitanonton2 14, idlix 9, indoxxidlix 27 (15 kartu archive
/// + sidebar), klikxxi-cc 30; kata kosong: `.no-results`
/// (lk21/idlix/indoxxidlix) atau nol generik
/// (klikxxi.app/kitanonton2), tetapi sidebar bocor di
/// klikxxi-cc (28) dan indoxxidlix (12) — parser cari
/// men-scope ke `.gmr-box-archive`. drakorid mengabaikan
/// query (katalog 5 item apa pun katanya) dan bioskopkeren
/// menjawab 403 untuk cari: keduanya dijawab jujur, bukan
/// dikarang. Pagination cari `/page/N/?s=<kata>` terbukti
/// indoxxidlix halaman 2 = 5 kartu, halaman 3 = 404.
///
/// Fetcher diinjeksi supaya test memakai fake; produksi memakai Dio
/// aplikasi. Host blacklist tidak pernah diambil.
library;

import '../logging/error_reporting.dart';
import '../playback/source_health_store.dart' show SourceOutcome;
import 'hutatsu_ext_catalog.dart';
import 'hutatsu_ext_html.dart';

/// Satu respons HTTP mentah dari fetcher.
class HutatsuExtHttpResponse {
  const HutatsuExtHttpResponse({
    required this.statusCode,
    required this.body,
    required this.finalUrl,
  });
  final int statusCode;
  final String body;
  final Uri finalUrl;
  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// Fetcher GET/POST form. Produksi: Dio; test: fake.
typedef HutatsuExtFetcher = Future<HutatsuExtHttpResponse> Function(
  Uri url, {
  Map<String, String>? formBody,
  String? referer,
});

/// Hasil katalog satu situs bawaan.
class HutatsuExtCatalogResult {
  const HutatsuExtCatalogResult({
    required this.entry,
    required this.items,
    required this.error,
    this.page = 1,
    this.hasNext = false,
  });
  final HutatsuExtCatalogEntry entry;
  final List<HutatsuExtListItem> items;

  /// Pesan jujur bila gagal/kosong; null bila ada item.
  final String? error;

  /// Halaman hasil ini (katalog/cari/genre).
  final int page;

  /// Pagination situs menyatakan halaman berikutnya ada.
  final bool hasNext;
}

/// Hasil detail + server satu judul.
class HutatsuExtWatchResult {
  const HutatsuExtWatchResult({
    required this.detail,
    required this.sources,
    required this.error,
  });
  final HutatsuExtDetail? detail;
  final List<HutatsuExtSource> sources;
  final String? error;
}

/// Satu genre film yang bisa dijelajahi di katalog bawaan.
class HutatsuFilmGenre {
  const HutatsuFilmGenre({required this.slug, required this.name});

  /// Slug kanonik Hutatsu (bahasa Inggris, sama di semua situs).
  final String slug;
  final String name;
}

/// Genre film bawaan (P0 RB2 isi ulang 11, probe menu genre
/// nyata 21 Des 2026 dari lime): sebelumnya katalog film hanya
/// halaman pertama + cari, genre situs tidak terjangkau.
/// Skema URL per situs terbukti beda: MuviPro
/// `/category/<slug>/` (lk21 15 kartu, klikxxi.app 24,
/// klikxxi.cc 15, indoxxidlix 15; redirect mirror situs
/// sendiri), idlix `/<slug>/` (30 kartu), kitanonton2
/// `/genre/<slug>/`, bioskopkeren `/genre/<slug-id>/`
/// (aksi/fantasi/petualangan/misteri/animasi 200 berisi 40
/// `article.bk-kartu`; komedi/kengerian/percintaan/
/// cerita-seru/drama/kejahatan/cerita-fiksi menjawab 403
/// saat probe — dijawab jujur, bukan dikarang). drakorid
/// tidak punya halaman genre (404) dan tidak diberi chip.
const List<HutatsuFilmGenre> hutatsuFilmGenres = <HutatsuFilmGenre>[
  HutatsuFilmGenre(slug: 'action', name: 'Aksi'),
  HutatsuFilmGenre(slug: 'adventure', name: 'Petualangan'),
  HutatsuFilmGenre(slug: 'animation', name: 'Animasi'),
  HutatsuFilmGenre(slug: 'comedy', name: 'Komedi'),
  HutatsuFilmGenre(slug: 'crime', name: 'Kejahatan'),
  HutatsuFilmGenre(slug: 'drama', name: 'Drama'),
  HutatsuFilmGenre(slug: 'fantasy', name: 'Fantasi'),
  HutatsuFilmGenre(slug: 'horror', name: 'Horor'),
  HutatsuFilmGenre(slug: 'mystery', name: 'Misteri'),
  HutatsuFilmGenre(slug: 'romance', name: 'Romansa'),
  HutatsuFilmGenre(slug: 'science-fiction', name: 'Fiksi Ilmiah'),
  HutatsuFilmGenre(slug: 'thriller', name: 'Thriller'),
];

const Map<String, String> _bioskopKerenGenreSlugs = <String, String>{
  'action': 'aksi',
  'adventure': 'petualangan',
  'animation': 'animasi',
  'comedy': 'komedi',
  'crime': 'kejahatan',
  'drama': 'drama',
  'fantasy': 'fantasi',
  'horror': 'kengerian',
  'mystery': 'misteri',
  'romance': 'percintaan',
  'science-fiction': 'cerita-fiksi',
  'thriller': 'cerita-seru',
};

/// Path halaman genre [genreSlug] di situs [entry], atau null
/// bila situs/genre tidak terbukti punya halaman genre
/// (drakorid, slug di luar daftar) — null tidak pernah
/// diambil ke jaringan.
String? hutatsuFilmGenrePath(
  HutatsuExtCatalogEntry entry,
  String genreSlug, {
  int page = 1,
}) {
  if (!hutatsuFilmGenres.any((g) => g.slug == genreSlug)) return null;
  final pageNo = page < 1 ? 1 : page;
  final suffix = pageNo <= 1 ? '' : 'page/$pageNo/';
  switch (entry.id) {
    case 'lk21layarkacafilm':
    case 'klikxxi-app':
    case 'klikxxi-cc':
    case 'indoxxidlix':
      return '/category/$genreSlug/$suffix';
    case 'idlix':
      return '/$genreSlug/$suffix';
    case 'kitanonton2':
      return '/genre/$genreSlug/$suffix';
    case 'bioskopkeren':
      final local = _bioskopKerenGenreSlugs[genreSlug];
      return local == null ? null : '/genre/$local/$suffix';
    default:
      return null;
  }
}

/// Genre yang terbukti bisa dijelajahi di situs [entry]
/// (kosong untuk drakorid — UI tidak menampilkan chip).
List<HutatsuFilmGenre> hutatsuFilmGenresFor(HutatsuExtCatalogEntry entry) =>
    hutatsuFilmGenres
        .where((g) => hutatsuFilmGenrePath(entry, g.slug) != null)
        .toList(growable: false);

/// Satu negara asal film yang bisa dijelajahi di katalog
/// bawaan (P0 RB2 isi ulang 19).
class HutatsuFilmCountry {
  const HutatsuFilmCountry({required this.slug, required this.name});

  /// Slug kanonik Hutatsu (sama di semua situs kecuali
  /// pemetaan lokal di [hutatsuFilmCountryPath]).
  final String slug;
  final String name;
}

/// Negara film bawaan (probe menu negara nyata 21 Des 2026
/// dari lime, UA browser mobile, sebelum kode): lk21,
/// klikxxi.app, kitanonton2, idlix, klikxxi.cc, indoxxidlix
/// menjawab `/country/<slug>/` 200 berisi kartu + pagination
/// `.page-numbers` (kitanonton2 `#pagination`) untuk
/// korea/japan/usa/india/thailand/china/philippines, dan
/// indonesia 200 di semua kecuali klikxxi.app (404 — chip
/// Indonesia tidak ditampilkan di situs itu, jujur bukan
/// dikarang). kitanonton2 memakai slug `south-korea` untuk
/// Korea (`/country/korea/` 404 di sana). bioskopkeren
/// menjawab 403 untuk semua `/country/...` dan drakorid 404
/// — keduanya tidak diberi chip negara.
const List<HutatsuFilmCountry> hutatsuFilmCountries =
    <HutatsuFilmCountry>[
  HutatsuFilmCountry(slug: 'indonesia', name: 'Indonesia'),
  HutatsuFilmCountry(slug: 'korea', name: 'Korea'),
  HutatsuFilmCountry(slug: 'japan', name: 'Jepang'),
  HutatsuFilmCountry(slug: 'usa', name: 'Amerika'),
  HutatsuFilmCountry(slug: 'india', name: 'India'),
  HutatsuFilmCountry(slug: 'thailand', name: 'Thailand'),
  HutatsuFilmCountry(slug: 'china', name: 'Tiongkok'),
  HutatsuFilmCountry(slug: 'philippines', name: 'Filipina'),
];

/// Path halaman negara [countrySlug] di situs [entry], atau
/// null bila situs/negara tidak terbukti punya halaman
/// negara (bioskopkeren 403, drakorid 404, Indonesia di
/// klikxxi.app 404, slug di luar daftar) — null tidak
/// pernah diambil ke jaringan.
String? hutatsuFilmCountryPath(
  HutatsuExtCatalogEntry entry,
  String countrySlug, {
  int page = 1,
}) {
  if (!hutatsuFilmCountries.any((c) => c.slug == countrySlug)) {
    return null;
  }
  final pageNo = page < 1 ? 1 : page;
  final suffix = pageNo <= 1 ? '' : 'page/$pageNo/';
  switch (entry.id) {
    case 'lk21layarkacafilm':
    case 'idlix':
    case 'klikxxi-cc':
    case 'indoxxidlix':
      return '/country/$countrySlug/$suffix';
    case 'klikxxi-app':
      // Probe 21 Des 2026: /country/indonesia/ 404 di
      // klikxxi.app, negara lain 200.
      return countrySlug == 'indonesia'
          ? null
          : '/country/$countrySlug/$suffix';
    case 'kitanonton2':
      final local = countrySlug == 'korea' ? 'south-korea' : countrySlug;
      return '/country/$local/$suffix';
    default:
      return null;
  }
}

/// Negara yang terbukti bisa dijelajahi di situs [entry]
/// (kosong untuk bioskopkeren/drakorid — UI tidak
/// menampilkan chip; klikxxi.app tanpa Indonesia).
List<HutatsuFilmCountry> hutatsuFilmCountriesFor(
  HutatsuExtCatalogEntry entry,
) =>
    hutatsuFilmCountries
        .where((c) => hutatsuFilmCountryPath(entry, c.slug) != null)
        .toList(growable: false);


/// Tahun rilis film bawaan yang bisa dijelajahi di katalog
/// (P0 RB2 isi ulang 20, probe menu tahun nyata 21 Des 2026
/// dari lime, UA browser mobile, sebelum kode): lk21 menu
/// 2017-2025 dan `/year/2026/` 200 15 kartu; klikxxi.app
/// `/year/<tahun>/` 200 (2026/2025 24 kartu, 2017 1 kartu
/// nyata, 2010 404); idlix menu `/year/...` 200 30 kartu
/// untuk 2017-2025 tetapi 2026 kosong `.no-results`
/// (chip 2026 tidak ditampilkan di idlix, jujur bukan
/// dikarang); klikxxi.cc menu 2020-2026, `/year/2017/`
/// 200 15 kartu; indoxxidlix menu 2017-2025 dan 2026 200
/// 15 kartu; kitanonton2 menu `/release-year/2010-2025/`
/// dan 2026 200. bioskopkeren menjawab 403 untuk semua
/// `/year/...` dan drakorid 404 — keduanya tanpa chip
/// tahun. Pagination `/page/N/` di bawah path tahun
/// terbukti 2025 p2 200 di keenam situs.
const List<int> hutatsuFilmYears = <int>[
  2026, 2025, 2024, 2023, 2022, 2021, 2020, 2019, 2018, 2017,
];

/// Path halaman tahun [year] di situs [entry], atau null
/// bila situs/tahun tidak terbukti punya halaman tahun
/// (bioskopkeren 403, drakorid 404, 2026 di idlix kosong,
/// tahun di luar daftar) — null tidak pernah diambil ke
/// jaringan.
String? hutatsuFilmYearPath(
  HutatsuExtCatalogEntry entry,
  int year, {
  int page = 1,
}) {
  if (!hutatsuFilmYears.contains(year)) return null;
  final pageNo = page < 1 ? 1 : page;
  final suffix = pageNo <= 1 ? '' : 'page/$pageNo/';
  switch (entry.id) {
    case 'lk21layarkacafilm':
    case 'klikxxi-app':
    case 'klikxxi-cc':
    case 'indoxxidlix':
      return '/year/$year/$suffix';
    case 'idlix':
      // Probe 21 Des 2026: /year/2026/ kosong .no-results
      // di idlix, 2017-2025 berisi 30 kartu.
      return year == 2026 ? null : '/year/$year/$suffix';
    case 'kitanonton2':
      return '/release-year/$year/$suffix';
    default:
      return null;
  }
}

/// Tahun yang terbukti bisa dijelajahi di situs [entry]
/// (kosong untuk bioskopkeren/drakorid — UI tidak
/// menampilkan chip; idlix tanpa 2026).
List<int> hutatsuFilmYearsFor(HutatsuExtCatalogEntry entry) =>
    hutatsuFilmYears
        .where((y) => hutatsuFilmYearPath(entry, y) != null)
        .toList(growable: false);

/// AY20: pencatat kesehatan sumber bawaan film, pola yang
/// sama dengan novel AY22. Dipanggil sekali per pengambilan
/// jaringan nyata (katalog/cari/genre/negara/tahun/watch):
/// sukses berisi = ok, sukses kosong terbaca = empty
/// (sumber hidup), HTTP gagal/lempar = error. Blacklist,
/// kata kunci kosong, dan path jelajah tak tersedia lokal
/// tidak dicatat — bukan kegagalan sumber. Satu POST tab
/// watch yang gagal tidak dicatat terpisah: verdict watch
/// adalah sumber terbaca atau tidak. Tanpa callback,
/// klien berperilaku seperti semula.
typedef HutatsuFilmHealthRecorder =
    void Function(String siteId, SourceOutcome outcome, int responseMs);

class HutatsuExtClient {
  HutatsuExtClient({
    required HutatsuExtFetcher fetch,
    HutatsuFilmHealthRecorder? onHealth,
  }) : _fetch = fetch,
       _onHealth = onHealth;

  final HutatsuExtFetcher _fetch;
  final HutatsuFilmHealthRecorder? _onHealth;

  void _record(String siteId, SourceOutcome outcome, Stopwatch sw) =>
      _onHealth?.call(siteId, outcome, sw.elapsedMilliseconds);

  static const String userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
      'Chrome/120 Mobile Safari/537.36';

  /// Katalog situs [entry]; [page] > 1 memakai pola WordPress
  /// `/page/N/` (P0 RB2 isi ulang 18, probe nyata 21 Des 2026
  /// dari lime: lk21/idlix/klikxxi-cc/indoxxidlix/bioskopkeren
  /// pagination `.page-numbers` 1..N dan halaman 2 berisi judul
  /// baru di luar overlap sidebar/trending; klikxxi.app dan
  /// kitanonton2 beranda kurasi hanya `rel=next` di head dan
  /// `/page/2/` isinya identik, drakorid `/page/2/` 404 — ketiganya
  /// tidak diberi hasNext katalog, dijawab jujur bukan dikarang).
  /// Sebelumnya [page]/hasNext hasil katalog selalu 1/false
  /// sehingga katalog utama tidak pernah bisa dimuat lanjut.
  Future<HutatsuExtCatalogResult> catalog(
    HutatsuExtCatalogEntry entry, {
    int page = 1,
  }) async {
    final pageNo = page < 1 ? 1 : page;
    final base = entry.primaryBaseUrl;
    if (isHutatsuExtBlacklistedHost(base.host)) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Situs blacklist, tidak diambil.',
        page: pageNo,
      );
    }
    final url = pageNo <= 1 ? base : base.resolve('/page/$pageNo/');
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(url);
      if (!res.ok) {
        _record(entry.id, SourceOutcome.error, sw);
        return HutatsuExtCatalogResult(
          entry: entry,
          items: const [],
          error: '${entry.name} menjawab HTTP ${res.statusCode}.',
          page: pageNo,
        );
      }
      final items = parseHutatsuExtListPage(res.body, res.finalUrl);
      _record(
        entry.id,
        items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        sw,
      );
      return HutatsuExtCatalogResult(
        entry: entry,
        items: items,
        error: items.isEmpty
            ? pageNo > 1
                ? 'Tidak ada judul lagi di katalog ${entry.name}.'
                : '${entry.name} tidak memberi item katalog yang terbaca.'
            : null,
        page: pageNo,
        hasNext: items.isNotEmpty &&
            hutatsuExtListHasNext(res.body, pageNo),
      );
    } catch (e) {
      _record(entry.id, SourceOutcome.error, sw);
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Gagal mengambil katalog ${entry.name}: $e',
        page: pageNo,
      );
    }
  }

  /// Cari judul di situs (`/?s=<kata>` WordPress terbukti
  /// nyata isi ulang 10; halaman berikutnya
  /// `/page/N/?s=<kata>`). Kata kosong tidak diambil ke
  /// jaringan; cari tanpa hasil menjawab jujur (sidebar
  /// bukan hasil, lihat [parseHutatsuExtSearchPage]).
  Future<HutatsuExtCatalogResult> search(
    HutatsuExtCatalogEntry entry,
    String query, {
    int page = 1,
  }) async {
    final keyword = query.trim();
    final pageNo = page < 1 ? 1 : page;
    if (keyword.isEmpty) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Kata kunci pencarian kosong.',
        page: pageNo,
      );
    }
    final base = entry.primaryBaseUrl;
    if (isHutatsuExtBlacklistedHost(base.host)) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Situs blacklist, tidak diambil.',
        page: pageNo,
      );
    }
    final url = pageNo <= 1
        ? base.replace(queryParameters: {'s': keyword})
        : base.resolve(
            '/page/$pageNo/?s=${Uri.encodeQueryComponent(keyword)}',
          );
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(url);
      if (!res.ok) {
        _record(entry.id, SourceOutcome.error, sw);
        return HutatsuExtCatalogResult(
          entry: entry,
          items: const [],
          error: '${entry.name} menjawab HTTP ${res.statusCode} '
              'untuk pencarian.',
          page: pageNo,
        );
      }
      final items = parseHutatsuExtSearchPage(res.body, res.finalUrl, keyword);
      _record(
        entry.id,
        items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        sw,
      );
      return HutatsuExtCatalogResult(
        entry: entry,
        items: items,
        error: items.isEmpty
            ? pageNo > 1
                ? 'Tidak ada hasil lagi untuk "$keyword" di ${entry.name}.'
                : 'Tidak ada film yang cocok dengan "$keyword" di '
                    '${entry.name}.'
            : null,
        page: pageNo,
        hasNext: items.isNotEmpty &&
            hutatsuExtListHasNext(res.body, pageNo),
      );
    } catch (e) {
      _record(entry.id, SourceOutcome.error, sw);
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Gagal mencari di ${entry.name}: $e',
        page: pageNo,
      );
    }
  }

/// Jelajah satu genre di situs sumber (isi ulang 11).
  /// Genre/situs tanpa halaman genre terbukti dijawab jujur
  /// tanpa fetch; HTTP gagal (403 bioskopkeren sebagian
  /// genre, 500 klikxxi-cc flaky) pesan jujur; pagination
  /// `/page/N/` di bawah path genre.
  Future<HutatsuExtCatalogResult> genre(
    HutatsuExtCatalogEntry entry,
    String genreSlug, {
    int page = 1,
  }) async {
    final pageNo = page < 1 ? 1 : page;
    final name = hutatsuFilmGenres
        .where((g) => g.slug == genreSlug)
        .map((g) => g.name)
        .firstOrNull;
    final path = hutatsuFilmGenrePath(entry, genreSlug, page: pageNo);
    if (path == null) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: '${entry.name} tidak menyediakan jelajah genre '
            '${name ?? genreSlug}.',
        page: pageNo,
      );
    }
    final base = entry.primaryBaseUrl;
    if (isHutatsuExtBlacklistedHost(base.host)) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Situs blacklist, tidak diambil.',
        page: pageNo,
      );
    }
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(base.resolve(path));
      if (!res.ok) {
        _record(entry.id, SourceOutcome.error, sw);
        return HutatsuExtCatalogResult(
          entry: entry,
          items: const [],
          error: '${entry.name} menjawab HTTP ${res.statusCode} '
              'untuk genre ${name ?? genreSlug}.',
          page: pageNo,
        );
      }
      final items = parseHutatsuExtGenrePage(res.body, res.finalUrl);
      _record(
        entry.id,
        items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        sw,
      );
      return HutatsuExtCatalogResult(
        entry: entry,
        items: items,
        error: items.isEmpty
            ? pageNo > 1
                ? 'Tidak ada judul lagi di genre '
                    '${name ?? genreSlug} ${entry.name}.'
                : 'Genre ${name ?? genreSlug} di ${entry.name} '
                    'tidak memberi judul yang terbaca.'
            : null,
        page: pageNo,
        hasNext: items.isNotEmpty &&
            hutatsuExtListHasNext(res.body, pageNo),
      );
    } catch (e) {
      _record(entry.id, SourceOutcome.error, sw);
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Gagal mengambil genre ${name ?? genreSlug} '
            '${entry.name}: $e',
        page: pageNo,
      );
    }
  }

  /// Jelajah satu negara asal di situs sumber (isi ulang
  /// 19). Negara/situs tanpa halaman negara terbukti
  /// dijawab jujur tanpa fetch; HTTP gagal pesan jujur;
  /// pagination `/page/N/` di bawah path negara. Parser
  /// sama dengan genre: kartu archive saja, sidebar
  /// dibuang.
  Future<HutatsuExtCatalogResult> country(
    HutatsuExtCatalogEntry entry,
    String countrySlug, {
    int page = 1,
  }) async {
    final pageNo = page < 1 ? 1 : page;
    final name = hutatsuFilmCountries
        .where((c) => c.slug == countrySlug)
        .map((c) => c.name)
        .firstOrNull;
    final path = hutatsuFilmCountryPath(entry, countrySlug, page: pageNo);
    if (path == null) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: '${entry.name} tidak menyediakan jelajah negara '
            '${name ?? countrySlug}.',
        page: pageNo,
      );
    }
    final base = entry.primaryBaseUrl;
    if (isHutatsuExtBlacklistedHost(base.host)) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Situs blacklist, tidak diambil.',
        page: pageNo,
      );
    }
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(base.resolve(path));
      if (!res.ok) {
        _record(entry.id, SourceOutcome.error, sw);
        return HutatsuExtCatalogResult(
          entry: entry,
          items: const [],
          error: '${entry.name} menjawab HTTP ${res.statusCode} '
              'untuk negara ${name ?? countrySlug}.',
          page: pageNo,
        );
      }
      final items = parseHutatsuExtGenrePage(res.body, res.finalUrl);
      _record(
        entry.id,
        items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        sw,
      );
      return HutatsuExtCatalogResult(
        entry: entry,
        items: items,
        error: items.isEmpty
            ? pageNo > 1
                ? 'Tidak ada judul lagi di negara '
                    '${name ?? countrySlug} ${entry.name}.'
                : 'Negara ${name ?? countrySlug} di ${entry.name} '
                    'tidak memberi judul yang terbaca.'
            : null,
        page: pageNo,
        hasNext: items.isNotEmpty &&
            hutatsuExtListHasNext(res.body, pageNo),
      );
    } catch (e) {
      _record(entry.id, SourceOutcome.error, sw);
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Gagal mengambil negara ${name ?? countrySlug} '
            '${entry.name}: $e',
        page: pageNo,
      );
    }
  }

  /// Jelajah satu tahun rilis di situs sumber (isi ulang
  /// 20). Tahun/situs tanpa halaman tahun terbukti dijawab
  /// jujur tanpa fetch; HTTP gagal pesan jujur; pagination
  /// `/page/N/` di bawah path tahun. Parser sama dengan
  /// genre/negara: kartu archive saja, sidebar dibuang.
  Future<HutatsuExtCatalogResult> year(
    HutatsuExtCatalogEntry entry,
    int year, {
    int page = 1,
  }) async {
    final pageNo = page < 1 ? 1 : page;
    final path = hutatsuFilmYearPath(entry, year, page: pageNo);
    if (path == null) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: '${entry.name} tidak menyediakan jelajah tahun '
            '$year.',
        page: pageNo,
      );
    }
    final base = entry.primaryBaseUrl;
    if (isHutatsuExtBlacklistedHost(base.host)) {
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Situs blacklist, tidak diambil.',
        page: pageNo,
      );
    }
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(base.resolve(path));
      if (!res.ok) {
        _record(entry.id, SourceOutcome.error, sw);
        return HutatsuExtCatalogResult(
          entry: entry,
          items: const [],
          error: '${entry.name} menjawab HTTP ${res.statusCode} '
              'untuk tahun $year.',
          page: pageNo,
        );
      }
      final items = parseHutatsuExtGenrePage(res.body, res.finalUrl);
      _record(
        entry.id,
        items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        sw,
      );
      return HutatsuExtCatalogResult(
        entry: entry,
        items: items,
        error: items.isEmpty
            ? pageNo > 1
                ? 'Tidak ada judul lagi di tahun '
                    '$year ${entry.name}.'
                : 'Tahun $year di ${entry.name} '
                    'tidak memberi judul yang terbaca.'
            : null,
        page: pageNo,
        hasNext: items.isNotEmpty &&
            hutatsuExtListHasNext(res.body, pageNo),
      );
    } catch (e) {
      _record(entry.id, SourceOutcome.error, sw);
      return HutatsuExtCatalogResult(
        entry: entry,
        items: const [],
        error: 'Gagal mengambil tahun $year '
            '${entry.name}: $e',
        page: pageNo,
      );
    }
  }

  /// Detail satu judul + server putarnya. MuviPro: satu POST ajax
  /// per tab server; embed langsung: iframe/data-embed di HTML.
  Future<HutatsuExtWatchResult> watch(
    HutatsuExtCatalogEntry entry,
    Uri detailUrl,
  ) async {
    if (isHutatsuExtBlacklistedHost(detailUrl.host)) {
      return const HutatsuExtWatchResult(
        detail: null,
        sources: [],
        error: 'Situs blacklist, tidak diambil.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      final res = await _fetch(detailUrl);
      if (!res.ok) {
        _record(entry.id, SourceOutcome.error, sw);
        return HutatsuExtWatchResult(
          detail: null,
          sources: const [],
          error: 'Detail menjawab HTTP ${res.statusCode} dari '
              '${detailUrl.host}.',
        );
      }
      final detail = parseHutatsuExtDetailPage(res.body, res.finalUrl);
      final sources = <HutatsuExtSource>[
        ...parseHutatsuExtSources(res.body, res.finalUrl),
      ];
      final markers = parseHutatsuExtMuviProMarkers(res.body);
      for (final marker in markers) {
        final ajaxUrl = res.finalUrl.resolve(
          HutatsuExtMuviProMarker.ajaxEndpointPath,
        );
        for (final tab in marker.tabs) {
          try {
            final ajax = await _fetch(
              ajaxUrl,
              formBody: marker.ajaxBody(tab),
              referer: res.finalUrl.toString(),
            );
            if (!ajax.ok) continue;
            for (final s in parseHutatsuExtSources(ajax.body, ajaxUrl)) {
              sources.add(
                HutatsuExtSource(
                  label: 'Server ${tab.replaceFirst('p', '')}',
                  url: s.url,
                  kind: s.kind,
                ),
              );
            }
          } catch (e) {
            // Satu tab gagal tidak menggugurkan server lain.
            ErrorReporting.warning(
              'swallowed ${e.runtimeType} in film server tab fetch',
              context: 'hutatsu_ext',
            );
          }
        }
      }
      final seen = <String>{};
      final unique = <HutatsuExtSource>[
        for (final s in sources)
          if (seen.add(s.url.toString())) s,
      ];
      _record(
        entry.id,
        unique.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        sw,
      );
      return HutatsuExtWatchResult(
        detail: detail,
        sources: List.unmodifiable(unique),
        error: unique.isEmpty
            ? 'Server putar belum terbaca dari halaman ini '
                '(mekanisme ${entry.mechanism.name}).'
            : null,
      );
    } catch (e) {
      _record(entry.id, SourceOutcome.error, sw);
      return HutatsuExtWatchResult(
        detail: null,
        sources: const [],
        error: 'Gagal mengambil detail: $e',
      );
    }
  }
}
