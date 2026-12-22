import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_mode.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/di/injector.dart';
import '../../core/hutatsu_ext/hutatsu_ext.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/source_health_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/types/id_url_types.dart';
import '../player/player_screen.dart';
import 'film_embed_player_screen.dart';
import 'source_health_line.dart';

/// Pembuka satu server film terpilih. Produksi: embed ke
/// [FilmEmbedPlayerScreen], stream langsung ke player internal.
/// Seam ini hanya untuk test wiring ketukan server.
typedef FilmSourceOpener =
    void Function(
      BuildContext context,
      HutatsuExtSource source,
      List<HutatsuExtSource> allSources,
    );

/// Baris meta kartu film: rating dan/atau kualitas yang
/// dinyatakan kartu situs sendiri (isi ulang 25/26), satu
/// baris supaya tinggi kartu tidak berubah. Keduanya
/// kosong = null, tidak ada teks kosong.
String? filmCardMetaLabel(HutatsuExtListItem item) {
  final parts = <String>[
    if (item.rating != null) '★ ${item.rating!.toStringAsFixed(1)}',
    if (item.quality != null) item.quality!,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Petakan sumber langsung (HLS/file) ke [VideoSource] player
/// internal. Embed sengaja tidak ikut: URL-nya halaman HTML,
/// bukan stream, dan memaksanya ke mpv hanya gagal parse.
List<VideoSource> filmDirectVideoSources(
  List<HutatsuExtSource> sources, {
  required Uri referer,
}) {
  return <VideoSource>[
    for (final s in sources)
      if (s.kind != HutatsuExtSourceKind.embed)
        VideoSource(
          url: WebUrl(s.url.toString()),
          label: '${s.label} · ${s.url.host}',
          container: s.kind == HutatsuExtSourceKind.directHls
              ? SourceContainer.hls
              : SourceContainer.unknown,
          headers: <String, String>{
            'User-Agent': HutatsuExtClient.userAgent,
            'Referer': referer.toString(),
          },
        ),
  ];
}

/// Fetcher produksi ekstensi film bawaan: Dio aplikasi, UA browser
/// mobile (situs film menolak UA kosong), form POST untuk ajax
/// MuviPro, Referer halaman detail.
Future<HutatsuExtHttpResponse> hutatsuExtDioFetch(
  Uri url, {
  Map<String, String>? formBody,
  String? referer,
}) async {
  final dio = sl.isRegistered<Dio>() ? sl<Dio>() : Dio();
  final res = await dio.request<String>(
    url.toString(),
    data: formBody,
    options: Options(
      method: formBody == null ? 'GET' : 'POST',
      responseType: ResponseType.plain,
      contentType: formBody == null
          ? null
          : Headers.formUrlEncodedContentType,
      headers: <String, String>{
        'User-Agent': HutatsuExtClient.userAgent,
        'Referer': ?referer,
        if (formBody != null) 'X-Requested-With': 'XMLHttpRequest',
      },
      validateStatus: (_) => true,
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
    ),
  );
  return HutatsuExtHttpResponse(
    statusCode: res.statusCode ?? 0,
    body: res.data ?? '',
    finalUrl: res.realUri,
  );
}

/// Katalog film/drakor bawaan satu situs: fresh install nol input
/// langsung mengambil katalog nyata dari website sumber, ketuk
/// judul membuka detail + daftar server embed nyata.
///
/// TV: item katalog, baris server, dan kartu Film terkait
/// dibungkus [TvFocusable] (autofocus item/server pertama,
/// highlight D-pad terlihat, OK membuka) — InkWell/ListTile
/// polos tidak punya pendaratan fokus di TV, sama seperti
/// katalog novel (isi ulang 4). Chip genre/negara/tahun dan
/// TextField cari memakai FocusNode D-pad (atas/bawah keluar
/// field, bukan terjebak gerakan kursor EditableText).
/// Metadata
/// sutradara/pemeran/durasi/negara adalah teks, bukan target
/// fokus. HP tidak berubah.
bool get _filmIsTv =>
    sl.isRegistered<AppMode>() && sl<AppMode>().isTv;


class FilmCatalogScreen extends StatefulWidget {
  const FilmCatalogScreen({
    super.key,
    required this.entry,
    this.client,
    this.onOpenSource,
  });

  final HutatsuExtCatalogEntry entry;

  /// Injeksi test; bawaan Dio produksi.
  final HutatsuExtClient? client;

  /// Injeksi test wiring server; bawaan player produksi.
  final FilmSourceOpener? onOpenSource;

  @override
  State<FilmCatalogScreen> createState() => _FilmCatalogScreenState();
}

class _FilmCatalogScreenState extends State<FilmCatalogScreen> {
  HutatsuExtClient? _clientCache;

  // Klien dibuat sekali pada akses pertama lalu disimpan:
  // injeksi widget yang berubah sesudah itu tidak mengganti
  // klien yang sedang dipakai layar ini. AY20: kesehatan
  // sumber bawaan film tercatat ke SourceHealthStore
  // (dashboard membaca catatan yang sama, pola novel AY22);
  // tanpa store terdaftar, katalog tetap jalan.
  HutatsuExtClient get _client => _clientCache ??=
      widget.client ??
      HutatsuExtClient(
        fetch: hutatsuExtDioFetch,
        onHealth: (siteId, outcome, responseMs) {
          if (sl.isRegistered<SourceHealthStore>()) {
            sl<SourceHealthStore>().record(
              EntityId(siteId),
              outcome,
              responseMs: responseMs,
            );
          }
        },
      );
  final TextEditingController _search = TextEditingController();
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  /// Di TV, D-pad atas/bawah harus keluar dari TextField cari:
  /// EditableText memakan panah vertikal sebagai gerakan
  /// kursor sehingga fokus terjebak di field (terbukti test
  /// isi ulang 23; Focus leluhur tidak tercapai karena
  /// Shortcuts EditableText menangani lebih dulu, jadi
  /// intercept di FocusNode field sendiri). HP tidak berubah.
  late final FocusNode _searchFocus = FocusNode(
    onKeyEvent: (node, event) {
      if (!_filmIsTv || event is! KeyDownEvent) {
        return KeyEventResult.ignored;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        node.focusInDirection(TraversalDirection.down);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        node.focusInDirection(TraversalDirection.up);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
  );
  HutatsuExtCatalogResult? _result;
  bool _loading = true;
  bool _loadingMore = false;
  String _query = '';
  String? _genreSlug;
  String? _countrySlug;
  int? _year;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _search.dispose();
    _revision.dispose();
    super.dispose();
  }

  /// Mutasi state layar lewat ValueNotifier: jalankan perubahan
  /// field biasa, lalu naikkan revisi supaya ValueListenableBuilder
  /// di build menggambar ulang. Guard mounted sama seperti
  /// sebelumnya — callback async yang tiba sesudah dispose tidak
  /// menyentuh notifier yang sudah dibuang.
  void _update(void Function() fn) {
    if (!mounted) return;
    fn();
    _revision.value++;
  }
  // AY21: baris kesehatan tercatat layar katalog kosong/error
  // (helper bersama pola novel); fallback ditawarkan,
  // aplikasi tidak berpindah sendiri.
  String _healthLine() => sourceHealthLine(
        widget.entry.name,
        sl.isRegistered<SourceHealthStore>()
            ? sl<SourceHealthStore>().recordOf(
                EntityId(widget.entry.id),
              )
            : null,
      );

  Future<void> _load() async {
    _update(() => _loading = true);
    final result = await _client.catalog(widget.entry);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genreSlug = null;
      _countrySlug = null;
      _year = null;
      _page = result.page;
    });
  }

  /// Jelajah genre situs sumber (isi ulang 11); chip "Semua"
  /// kembali ke katalog fresh-install. Genre menggantikan
  /// mode cari dan sebaliknya.
  Future<void> _runGenre(String? slug) async {
    if (slug == null) {
      await _load();
      return;
    }
    _update(() => _loading = true);
    final result = await _client.genre(widget.entry, slug);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genreSlug = slug;
      _countrySlug = null;
      _year = null;
      _page = result.page;
    });
  }

  /// Jelajah negara asal situs sumber (isi ulang 19); chip
  /// negara yang sedang aktif diketuk lagi kembali ke
  /// katalog fresh-install. Negara menggantikan mode
  /// genre/cari dan sebaliknya.
  Future<void> _runCountry(String slug) async {
    if (_countrySlug == slug) {
      await _load();
      return;
    }
    _update(() => _loading = true);
    final result = await _client.country(widget.entry, slug);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genreSlug = null;
      _countrySlug = slug;
      _year = null;
      _page = result.page;
    });
  }

  /// Jelajah tahun rilis situs sumber (isi ulang 20); chip
  /// tahun yang sedang aktif diketuk lagi kembali ke
  /// katalog fresh-install. Tahun menggantikan mode
  /// genre/negara/cari dan sebaliknya.
  Future<void> _runYear(int year) async {
    if (_year == year) {
      await _load();
      return;
    }
    _update(() => _loading = true);
    final result = await _client.year(widget.entry, year);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genreSlug = null;
      _countrySlug = null;
      _year = year;
      _page = result.page;
    });
  }

  /// Cari judul di situs sumber (isi ulang 10); kata kosong
  /// kembali ke katalog fresh-install.
  Future<void> _runSearch() async {
    final query = _search.text.trim();
    if (query.isEmpty) {
      await _load();
      return;
    }
    _update(() => _loading = true);
    final result = await _client.search(widget.entry, query);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = query;
      _genreSlug = null;
      _countrySlug = null;
      _year = null;
      _page = result.page;
    });
  }

  /// Muat halaman berikutnya (katalog utama, hasil cari, atau
  /// genre; katalog utama isi ulang 18) dan gabungkan tanpa
  /// duplikat URL detail — halaman katalog situs overlap besar
  /// (sidebar/trending sama), jadi halaman yang isinya semua
  /// duplikat menghentikan pagination dengan pesan jujur,
  /// bukan tombol yang berputar selamanya. Gagal/kosong:
  /// hasil yang sudah tampil tidak hilang, pesan jujur tampil.
  Future<void> _loadMore() async {
    final current = _result;
    if (current == null ||
        !current.hasNext ||
        _loadingMore ||
        _loading) {
      return;
    }
    _update(() => _loadingMore = true);
    final year = _year;
    final countrySlug = _countrySlug;
    final genreSlug = _genreSlug;
    final HutatsuExtCatalogResult next;
    if (year != null) {
      next = await _client.year(widget.entry, year, page: _page + 1);
    } else if (countrySlug != null) {
      next = await _client.country(
        widget.entry,
        countrySlug,
        page: _page + 1,
      );
    } else if (genreSlug != null) {
      next = await _client.genre(
        widget.entry,
        genreSlug,
        page: _page + 1,
      );
    } else if (_query.isNotEmpty) {
      next = await _client.search(widget.entry, _query, page: _page + 1);
    } else {
      next = await _client.catalog(widget.entry, page: _page + 1);
    }
    if (!mounted) return;
    if (next.items.isEmpty) {
      _update(() {
        _loadingMore = false;
        _result = HutatsuExtCatalogResult(
          entry: current.entry,
          items: current.items,
          error: current.error,
          page: _page,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            next.error ??
                (_year != null
                    ? 'Tidak ada judul lagi di tahun ini.'
                    : _countrySlug != null
                        ? 'Tidak ada judul lagi di negara ini.'
                    : _genreSlug != null
                        ? 'Tidak ada judul lagi di genre ini.'
                    : _query.isNotEmpty
                        ? 'Tidak ada hasil lagi untuk "$_query".'
                        : 'Tidak ada judul lagi di katalog '
                            '${widget.entry.name}.'),
          ),
        ),
      );
      return;
    }
    final seen = current.items.map((i) => i.detailUrl.toString()).toSet();
    final fresh = next.items
        .where((i) => seen.add(i.detailUrl.toString()))
        .toList(growable: false);
    if (fresh.isEmpty) {
      _update(() {
        _loadingMore = false;
        _result = HutatsuExtCatalogResult(
          entry: current.entry,
          items: current.items,
          error: current.error,
          page: _page,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Halaman berikutnya ${widget.entry.name} isinya sama, '
            'tidak ada judul baru.',
          ),
        ),
      );
      return;
    }
    _update(() {
      _loadingMore = false;
      _page = next.page;
      _result = HutatsuExtCatalogResult(
        entry: current.entry,
        items: [...current.items, ...fresh],
        error: null,
        page: next.page,
        hasNext: next.hasNext,
      );
    });
  }

  Future<void> _open(HutatsuExtListItem item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _FilmWatchScreen(
          entry: widget.entry,
          item: item,
          client: _client,
          onOpenSource: widget.onOpenSource,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: _revision,
    builder: (context, _, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final result = _result;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(widget.entry.name, style: AppText.barTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _runSearch(),
              decoration: InputDecoration(
                hintText: 'Cari judul film…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: _loading ? null : _runSearch,
                ),
              ),
            ),
          ),
          if (hutatsuFilmGenresFor(widget.entry).isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                children: [
                  ChoiceChip(
                    label: const Text('Semua'),
                    selected: _genreSlug == null &&
                        _countrySlug == null &&
                        _year == null &&
                        _query.isEmpty,
                    onSelected: _loading ? null : (_) => _runGenre(null),
                  ),
                  for (final genre in hutatsuFilmGenresFor(widget.entry)) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(genre.name),
                      selected: _genreSlug == genre.slug,
                      onSelected:
                          _loading ? null : (_) => _runGenre(genre.slug),
                    ),
                  ],
                ],
              ),
            ),
          if (hutatsuFilmCountriesFor(widget.entry).isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                children: [
                  for (final country
                      in hutatsuFilmCountriesFor(widget.entry)) ...[
                    if (country !=
                        hutatsuFilmCountriesFor(widget.entry).first)
                      const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(country.name),
                      selected: _countrySlug == country.slug,
                      onSelected: _loading
                          ? null
                          : (_) => _runCountry(country.slug),
                    ),
                  ],
                ],
              ),
            ),
          if (hutatsuFilmYearsFor(widget.entry).isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                children: [
                  for (final year in hutatsuFilmYearsFor(widget.entry)) ...[
                    if (year != hutatsuFilmYearsFor(widget.entry).first)
                      const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('$year'),
                      selected: _year == year,
                      onSelected:
                          _loading ? null : (_) => _runYear(year),
                    ),
                  ],
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : result == null || result.items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      result?.error ?? 'Katalog kosong.',
                      style: AppText.body,
                      textAlign: TextAlign.center,
                    ),
                    if (result?.error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _healthLine(),
                        style: AppText.caption,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: switch ((_year, _countrySlug)) {
                        (final int year, _) => () {
                            _update(() => _year = null);
                            _runYear(year);
                          },
                        (_, final String slug) => () {
                            _update(() => _countrySlug = null);
                            _runCountry(slug);
                          },
                        _ when _genreSlug != null =>
                          () => _runGenre(_genreSlug),
                        _ when _query.isEmpty => _load,
                        _ => _runSearch,
                      },
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              gridDelegate:
                  const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.52,
                  ),
              itemCount: result.items.length,
              itemBuilder: (context, i) {
                final item = result.items[i];
                final tile = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: item.coverUrl == null
                            ? ColoredBox(color: AppColors.surface2)
                            : CachedNetworkImage(
                                imageUrl: item.coverUrl.toString(),
                                cacheManager:
                                    AppImageCache.cacheManagerOrDefault,
                                fit: BoxFit.cover,
                                width: double.infinity,
                                placeholder: (c, u) => ColoredBox(
                                  color: AppColors.surface2,
                                ),
                                errorWidget: (c, u, e) => ColoredBox(
                                  color: AppColors.surface2,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      style: AppText.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (filmCardMetaLabel(item) != null)
                      Text(
                        filmCardMetaLabel(item)!,
                        style: AppText.caption,
                      ),
                  ],
                );
                if (_filmIsTv) {
                  return TvFocusable(
                    autofocus: i == 0,
                    waitForKeyUp: true,
                    variant: TvFocusVariant.float,
                    borderRadius: 12,
                    semanticLabel: item.title,
                    onTap: () => _open(item),
                    child: tile,
                  );
                }
                return InkWell(
                  onTap: () => _open(item),
                  child: tile,
                );
              },
            ),
          ),
          if (result?.hasNext ?? false)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: FilledButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(
                  _loadingMore
                      ? 'Memuat…'
                      : 'Muat hasil berikutnya (halaman ${_page + 1})',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilmWatchScreen extends StatefulWidget {
  const _FilmWatchScreen({
    required this.entry,
    required this.item,
    required this.client,
    this.onOpenSource,
  });

  final HutatsuExtCatalogEntry entry;
  final HutatsuExtListItem item;
  final HutatsuExtClient client;
  final FilmSourceOpener? onOpenSource;

  @override
  State<_FilmWatchScreen> createState() => _FilmWatchScreenState();
}

class _FilmWatchScreenState extends State<_FilmWatchScreen> {
  HutatsuExtWatchResult? _result;
  bool _loading = true;
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _revision.dispose();
    super.dispose();
  }

  /// Mutasi state layar lewat ValueNotifier: jalankan perubahan
  /// field biasa, lalu naikkan revisi supaya ValueListenableBuilder
  /// di build menggambar ulang. Guard mounted sama seperti
  /// sebelumnya — callback async yang tiba sesudah dispose tidak
  /// menyentuh notifier yang sudah dibuang.
  void _update(void Function() fn) {
    if (!mounted) return;
    fn();
    _revision.value++;
  }

  Future<void> _load() async {
    final result = await widget.client.watch(
      widget.entry,
      widget.item.detailUrl,
    );
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
    });
  }

  // AY21: baris kesehatan tercatat saat server kosong/error.
  String _healthLine() => sourceHealthLine(
        widget.entry.name,
        sl.isRegistered<SourceHealthStore>()
            ? sl<SourceHealthStore>().recordOf(
                EntityId(widget.entry.id),
              )
            : null,
      );

  void _openRelated(HutatsuExtListItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _FilmWatchScreen(
          entry: widget.entry,
          item: item,
          client: widget.client,
          onOpenSource: widget.onOpenSource,
        ),
      ),
    );
  }

  void _openSource(
    HutatsuExtSource source,
    List<HutatsuExtSource> allSources,
  ) {
    final opener = widget.onOpenSource;
    if (opener != null) {
      opener(context, source, allSources);
      return;
    }
    if (source.kind == HutatsuExtSourceKind.embed) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FilmEmbedPlayerScreen(
            title: widget.item.title,
            source: source,
            referer: widget.item.detailUrl,
          ),
        ),
      );
      return;
    }
    final direct = filmDirectVideoSources(
      allSources,
      referer: widget.item.detailUrl,
    );
    final selected = direct.firstWhere(
      (v) => v.url.toString() == source.url.toString(),
      orElse: () => direct.first,
    );
    final detailUrl = widget.item.detailUrl.toString();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          sourceId: SourceId('hutatsu-ext:${widget.entry.id}'),
          episodes: [
            Episode(
              id: EntityId(detailUrl),
              title: widget.item.title,
              url: WebUrl(detailUrl),
            ),
          ],
          startIndex: 0,
          resume: sl.isRegistered<ResumeStore>()
              ? sl<ResumeStore>()
              : ResumeStore(),
          resolveSources: (_) async => direct,
          initialSource: selected,
          showTitle: widget.item.title,
          isMovie: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: _revision,
    builder: (context, _, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final result = _result;
    final detail = result?.detail;
    final synopsis = detail?.synopsis;
    final sources = result?.sources ?? const <HutatsuExtSource>[];
    final related = detail?.related ?? const <HutatsuExtListItem>[];
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(widget.item.title, style: AppText.barTitle),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              children: [
                if (synopsis != null) ...[
                  Text(synopsis, style: AppText.body),
                  const SizedBox(height: 16),
                ],
                // Metadata yang dinyatakan halaman detail situs
                // sendiri (P0 RB2 isi ulang 22); field kosong
                // tidak ditampilkan, tidak dikarang.
                if (detail != null &&
                    (detail.directors.isNotEmpty ||
                        detail.cast.isNotEmpty ||
                        detail.duration != null ||
                        detail.country != null)) ...[
                  if (detail.directors.isNotEmpty)
                    Text(
                      'Sutradara: ${detail.directors.join(', ')}',
                      style: AppText.body,
                    ),
                  if (detail.cast.isNotEmpty)
                    Text(
                      'Pemeran: ${detail.cast.join(', ')}',
                      style: AppText.body,
                    ),
                  if (detail.duration != null || detail.country != null)
                    Text(
                      [
                        if (detail.duration != null)
                          'Durasi: ${detail.duration}',
                        if (detail.country != null)
                          'Negara: ${detail.country}',
                      ].join(' \u00b7 '),
                      style: AppText.body,
                    ),
                  const SizedBox(height: 16),
                ],
                Text('Server putar', style: AppText.headline),
                const SizedBox(height: 8),
                if (result == null || result.sources.isEmpty) ...[
                  Text(
                    result?.error ?? 'Server belum terbaca.',
                    style: AppText.caption,
                  ),
                  if (result?.error != null) ...[
                    const SizedBox(height: 4),
                    Text(_healthLine(), style: AppText.caption),
                  ],
                ],
                for (final (i, source)
                    in sources.indexed)
                  if (_filmIsTv)
                    TvFocusable(
                      autofocus: i == 0,
                      waitForKeyUp: true,
                      variant: TvFocusVariant.row,
                      semanticLabel: source.label,
                      onTap: () => _openSource(source, sources),
                      child: ListTile(
                        leading: const Icon(Icons.play_circle_outline),
                        title: Text(source.label, style: AppText.body),
                        subtitle: Text(
                          '${source.url.host} · '
                          '${source.kind == HutatsuExtSourceKind.embed ? 'embed' : 'stream langsung'}',
                          style: AppText.caption,
                        ),
                        trailing: const Icon(Icons.play_arrow_rounded),
                      ),
                    )
                  else
                    ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text(source.label, style: AppText.body),
                      subtitle: Text(
                        '${source.url.host} · '
                        '${source.kind == HutatsuExtSourceKind.embed ? 'embed' : 'stream langsung'}',
                        style: AppText.caption,
                      ),
                      trailing: const Icon(Icons.play_arrow_rounded),
                      onTap: () => _openSource(source, sources),
                    ),
                if (related.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text('Film terkait', style: AppText.headline),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 218,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: related.length,
                      separatorBuilder: (c, i) =>
                          const SizedBox(width: 12),
                      itemBuilder: (context, i) {
                        final item = related[i];
                        final card = SizedBox(
                          width: 104,
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius:
                                    BorderRadius.circular(12),
                                child: item.coverUrl == null
                                    ? ColoredBox(
                                        color: AppColors.surface2,
                                        child: const SizedBox(
                                          width: 104,
                                          height: 140,
                                        ),
                                      )
                                    : CachedNetworkImage(
                                        imageUrl:
                                            item.coverUrl.toString(),
                                        cacheManager: AppImageCache
                                            .cacheManagerOrDefault,
                                        fit: BoxFit.cover,
                                        width: 104,
                                        height: 140,
                                        placeholder: (c, u) =>
                                            ColoredBox(
                                          color: AppColors.surface2,
                                        ),
                                        errorWidget: (c, u, e) =>
                                            ColoredBox(
                                          color: AppColors.surface2,
                                        ),
                                      ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.title,
                                style: AppText.body,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (filmCardMetaLabel(item) != null)
                                Text(
                                  filmCardMetaLabel(item)!,
                                  style: AppText.caption,
                                ),
                            ],
                          ),
                        );
                        if (_filmIsTv) {
                          return TvFocusable(
                            waitForKeyUp: true,
                            variant: TvFocusVariant.float,
                            borderRadius: 12,
                            semanticLabel: item.title,
                            onTap: () => _openRelated(item),
                            child: card,
                          );
                        }
                        return InkWell(
                          onTap: () => _openRelated(item),
                          child: card,
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
