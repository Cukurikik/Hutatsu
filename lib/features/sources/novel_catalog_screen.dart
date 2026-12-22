import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_mode.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/di/injector.dart';
import '../../core/hutatsu_ext/hutatsu_ext.dart';
import '../../core/playback/source_health_store.dart';
import '../../core/types/id_url_types.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import 'film_catalog_screen.dart';
import 'novel_chapter_offline.dart';
import 'source_health_line.dart';

/// Katalog novel bawaan satu situs: fresh install nol input
/// langsung mengambil katalog nyata dari website sumber, ketuk
/// judul membuka detail + daftar chapter nyata, ketuk chapter
/// membuka teks chapter yang benar-benar diambil dari situs itu.
/// Pola yang sama dengan katalog film bawaan (RB2).
///
/// TV: item katalog dan baris chapter dibungkus [TvFocusable]
/// (autofocus item pertama, highlight D-pad terlihat, OK membuka)
/// — InkWell/ListTile polos tidak punya pendaratan fokus di TV.
/// HP tidak berubah.
bool get _novelIsTv =>
    sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
class NovelCatalogScreen extends StatefulWidget {
  const NovelCatalogScreen({
    super.key,
    required this.site,
    this.client,
    this.embedded = false,
    this.offline,
    this.initialGenre,
    this.initialAuthor,
  });

  /// Genre awal (dari chip genre di detail buku, isi ulang
  /// 12): katalog langsung membuka jelajah genre itu, bukan
  /// katalog semua. Null = katalog biasa fresh install.
  final HutatsuNovelGenre? initialGenre;

  /// Penulis awal (dari chip penulis di detail buku, isi ulang
  /// 13): katalog langsung membuka buku-buku penulis itu.
  final String? initialAuthor;

  final HutatsuNovelSite site;

  /// Ditanam di Home mode Novel (fresh install nol input): tanpa
  /// Scaffold/AppBar sendiri, katalog langsung jadi isi Home.
  final bool embedded;

  /// Injeksi test; bawaan Dio produksi (fetcher film bawaan).
  final HutatsuNovelClient? client;

  /// Injeksi test unduh/offline/bookmark/history; bawaan store
  /// produksi dari sl bila terdaftar.
  final NovelChapterOffline? offline;

  @override
  State<NovelCatalogScreen> createState() => _NovelCatalogScreenState();
}

class _NovelCatalogScreenState extends State<NovelCatalogScreen> {
  HutatsuNovelClient? _clientCache;

  // Klien dibuat sekali pada akses pertama lalu disimpan:
  // injeksi widget yang berubah sesudah itu tidak mengganti
  // klien yang sedang dipakai layar ini. AY22: kesehatan
  // sumber bawaan tercatat ke SourceHealthStore (dashboard
  // kesehatan membaca catatan yang sama); tanpa store
  // terdaftar, katalog tetap jalan seperti semula.
  HutatsuNovelClient get _client => _clientCache ??=
      widget.client ??
      HutatsuNovelClient(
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
  /// isi ulang 24, pola film isi ulang 23; Focus leluhur
  /// tidak tercapai karena Shortcuts EditableText menangani
  /// lebih dulu, jadi intercept di FocusNode field sendiri).
  /// HP tidak berubah.
  late final FocusNode _searchFocus = FocusNode(
    onKeyEvent: (node, event) {
      if (!_novelIsTv || event is! KeyDownEvent) {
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
  HutatsuNovelCatalogResult? _result;
  bool _loading = true;
  bool _loadingMore = false;
  String _query = '';
  HutatsuNovelGenre? _genre;
  HutatsuNovelSort? _sort;
  HutatsuNovelSortStatus _sortStatus = HutatsuNovelSortStatus.all;
  HutatsuNovelGenreOrder _genreOrder =
      HutatsuNovelGenreOrder.popularWeek;
  String? _author;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    final genre = widget.initialGenre;
    final author = widget.initialAuthor?.trim();
    if (author != null && author.isNotEmpty) {
      _author = author;
      _loadInitialAuthor(author);
    } else if (genre == null) {
      _load();
    } else {
      _genre = genre;
      _loadInitialGenre(genre);
    }
  }

  Future<void> _loadInitialGenre(HutatsuNovelGenre genre) async {
    final result = await _client.genre(widget.site, genre);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genre = genre;
      _sort = null;
      _sortStatus = HutatsuNovelSortStatus.all;
      _genreOrder = HutatsuNovelGenreOrder.popularWeek;
      _author = null;
      _page = result.page;
    });
  }

  Future<void> _loadInitialAuthor(String author) async {
    final result = await _client.author(widget.site, author);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genre = null;
      _sort = null;
      _sortStatus = HutatsuNovelSortStatus.all;
      _genreOrder = HutatsuNovelGenreOrder.popularWeek;
      _author = author;
      _page = result.page;
    });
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

  Future<void> _load() async {
    _update(() => _loading = true);
    final result = await _client.catalog(widget.site);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genre = null;
      _sort = null;
      _sortStatus = HutatsuNovelSortStatus.all;
      _genreOrder = HutatsuNovelGenreOrder.popularWeek;
      _author = null;
      _page = 1;
    });
  }

  Future<void> _runSearch() async {
    final query = _search.text.trim();
    if (query.isEmpty) {
      await _load();
      return;
    }
    _update(() => _loading = true);
    final result = await _client.search(widget.site, query);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = query;
      _genre = null;
      _sort = null;
      _sortStatus = HutatsuNovelSortStatus.all;
      _genreOrder = HutatsuNovelGenreOrder.popularWeek;
      _author = null;
      _page = result.page;
    });
  }

  /// Jelajahi genre situs (menu genre NovelBin terbukti nyata
  /// isi ulang 8); null = kembali ke katalog semua. Memilih
  /// genre membersihkan mode cari, dan sebaliknya.
  Future<void> _openGenre(HutatsuNovelGenre? genre) async {
    if (genre == null) {
      _search.clear();
      await _load();
      return;
    }
    _update(() => _loading = true);
    final result = await _client.genre(widget.site, genre);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genre = genre;
      _sort = null;
      _sortStatus = HutatsuNovelSortStatus.all;
      _genreOrder = HutatsuNovelGenreOrder.popularWeek;
      _author = null;
      _page = result.page;
    });
  }

  /// Jelajahi daftar urut situs (menu Latest/Hot/Completed/
  /// Most Popular NovelBin terbukti nyata isi ulang 14);
  /// null = kembali ke katalog semua. Memilih daftar urut
  /// membersihkan mode cari/genre/penulis, dan sebaliknya.
  Future<void> _openSort(HutatsuNovelSort? sort) async {
    if (sort == null) {
      _search.clear();
      await _load();
      return;
    }
    _update(() => _loading = true);
    final result = await _client.sort(widget.site, sort);
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _query = '';
      _genre = null;
      _sort = sort;
      _sortStatus = HutatsuNovelSortStatus.all;
      _genreOrder = HutatsuNovelGenreOrder.popularWeek;
      _author = null;
      _page = result.page;
    });
  }

  /// Filter status daftar urut/genre/penulis (select
  /// "Filter by status" situs: All/Ongoing only/Completed
  /// only, probe isi ulang 15-17). Mengganti status memuat
  /// ulang halaman pertama daftar yang sama dengan status
  /// baru, urutan genre/penulis yang aktif dipertahankan.
  Future<void> _openSortStatus(HutatsuNovelSortStatus status) async {
    final sort = _sort;
    final genre = _genre;
    final author = _author;
    if ((sort == null && genre == null && author == null) ||
        status == _sortStatus) {
      return;
    }
    _update(() => _loading = true);
    final HutatsuNovelCatalogResult result;
    if (author != null) {
      result = await _client.author(
        widget.site,
        author,
        order: _genreOrder,
        status: status,
      );
    } else if (sort != null) {
      result = await _client.sort(widget.site, sort, status: status);
    } else if (genre != null) {
      result = await _client.genre(
        widget.site,
        genre,
        order: _genreOrder,
        status: status,
      );
    } else {
      // Tidak tercapai: guard di atas sudah menolak ketiganya
      // kosong. Kembalikan loading supaya layar tidak macet.
      _update(() => _loading = false);
      return;
    }
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _sortStatus = status;
      _page = result.page;
    });
  }

  /// Urutan daftar genre/penulis (select "Sort novels"
  /// situs: Populer minggu ini/Terakhir diperbarui/Baru
  /// ditambah/Paling dilihat/Rating tertinggi/Chapter
  /// terbanyak, probe isi ulang 16-17). Mengganti urutan
  /// memuat ulang halaman pertama genre/penulis yang sama,
  /// filter status yang aktif dipertahankan.
  Future<void> _openGenreOrder(HutatsuNovelGenreOrder order) async {
    final genre = _genre;
    final author = _author;
    if ((genre == null && author == null) || order == _genreOrder) {
      return;
    }
    _update(() => _loading = true);
    final HutatsuNovelCatalogResult result;
    if (author != null) {
      result = await _client.author(
        widget.site,
        author,
        order: order,
        status: _sortStatus,
      );
    } else if (genre != null) {
      result = await _client.genre(
        widget.site,
        genre,
        order: order,
        status: _sortStatus,
      );
    } else {
      // Tidak tercapai: guard di atas sudah menolak keduanya
      // kosong. Kembalikan loading supaya layar tidak macet.
      _update(() => _loading = false);
      return;
    }
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
      _genreOrder = order;
      _page = result.page;
    });
  }

  /// Muat halaman hasil cari/genre berikutnya (pagination NovelBin
  /// terbukti nyata isi ulang 7) dan gabungkan tanpa duplikat
  /// slug. Gagal/kosong: hasil yang sudah tampil tidak hilang,
  /// pesan jujur tampil, tombol berhenti ditawarkan.
  Future<void> _loadMore() async {
    final current = _result;
    if (current == null ||
        (_query.isEmpty &&
            _genre == null &&
            _sort == null &&
            _author == null) ||
        !current.hasNext ||
        _loadingMore ||
        _loading) {
      return;
    }
    _update(() => _loadingMore = true);
    final genre = _genre;
    final sort = _sort;
    final author = _author;
    final next = author != null
        ? await _client.author(
            widget.site,
            author,
            page: _page + 1,
            order: _genreOrder,
            status: _sortStatus,
          )
        : sort != null
        ? await _client.sort(
            widget.site,
            sort,
            page: _page + 1,
            status: _sortStatus,
          )
        : genre != null
        ? await _client.genre(
            widget.site,
            genre,
            page: _page + 1,
            order: _genreOrder,
            status: _sortStatus,
          )
        : await _client.search(widget.site, _query, page: _page + 1);
    if (!mounted) return;
    if (next.items.isEmpty) {
      _update(() {
        _loadingMore = false;
        _result = HutatsuNovelCatalogResult(
          items: current.items,
          error: current.error,
          page: _page,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            next.error ??
                'Tidak ada hasil lagi untuk '
                    '"${_author ?? _sort?.name ?? _genre?.name ?? _query}".',
          ),
        ),
      );
      return;
    }
    final seen = current.items.map((i) => i.slug).toSet();
    _update(() {
      _loadingMore = false;
      _page = next.page;
      _result = HutatsuNovelCatalogResult(
        items: [
          ...current.items,
          ...next.items.where((i) => seen.add(i.slug)),
        ],
        error: null,
        page: next.page,
        hasNext: next.hasNext,
      );
    });
  }

  Future<void> _open(HutatsuNovelItem item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _NovelDetailScreen(
          site: widget.site,
          item: item,
          client: _client,
          offline: widget.offline ?? NovelChapterOffline.fromSlOrNull(),
        ),
      ),
    );
  }

  // AY21: delegasi helper bersama sourceHealthLine (teks
  // persis sama, satu pintu dengan film katalog+watch).
  String _healthLine() => sourceHealthLine(
        widget.site.name,
        sl.isRegistered<SourceHealthStore>()
            ? sl<SourceHealthStore>().recordOf(
                EntityId(widget.site.id),
              )
            : null,
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: _revision,
    builder: (context, _, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final result = _result;
    final body = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _runSearch(),
              decoration: InputDecoration(
                hintText: 'Cari judul novel…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: _loading ? null : _runSearch,
                ),
              ),
            ),
          ),
          if (_author != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Buku oleh $_author',
                  style: AppText.headline,
                ),
              ),
            ),
          SizedBox(
            height: 44,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                children: [
                ChoiceChip(
                  label: const Text('Semua'),
                  selected:
                      _genre == null &&
                      _sort == null &&
                      _query.isEmpty &&
                      _author == null,
                  onSelected: _loading ? null : (_) => _openGenre(null),
                ),
                for (final sort in hutatsuNovelSorts) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(sort.name),
                    selected: _sort?.slug == sort.slug,
                    onSelected:
                        _loading ? null : (_) => _openSort(sort),
                  ),
                ],
                for (final genre in hutatsuNovelGenres) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(genre.name),
                    selected: _genre?.slug == genre.slug,
                    onSelected:
                        _loading ? null : (_) => _openGenre(genre),
                  ),
                ],
                ],
              ),
            ),
          ),
          if (_genre != null || _author != null)
            SizedBox(
              height: 44,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Row(
                  children: [
                    for (final order in HutatsuNovelGenreOrder.values) ...[
                      if (order != HutatsuNovelGenreOrder.popularWeek)
                        const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(order.name),
                        selected: _genreOrder == order,
                        onSelected: _loading
                            ? null
                            : (_) => _openGenreOrder(order),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_sort != null || _genre != null || _author != null)
            SizedBox(
              height: 44,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Row(
                  children: [
                    for (final status in HutatsuNovelSortStatus.values) ...[
                      if (status != HutatsuNovelSortStatus.all)
                        const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(status.name),
                        selected: _sortStatus == status,
                        onSelected: _loading
                            ? null
                            : (_) => _openSortStatus(status),
                      ),
                    ],
                  ],
                ),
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
                          // AY22: status kesehatan tercatat terlihat;
                          // fallback ditawarkan, aplikasi tidak
                          // berpindah sumber diam-diam.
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
                            onPressed: _load,
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Expanded(
                        child: GridView.builder(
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
                                    ? ColoredBox(
                                        color: AppColors.surface2,
                                        child: const Center(
                                          child: Icon(
                                            Icons.menu_book_outlined,
                                          ),
                                        ),
                                      )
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
                            if (item.latestChapter != null)
                              Text(
                                item.latestChapter!,
                                style: AppText.caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        );
                      if (_novelIsTv) {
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
                      if ((_query.isNotEmpty ||
                              _genre != null ||
                              _sort != null ||
                              _author != null) &&
                          result.hasNext)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          child: FilledButton(
                            onPressed: _loadingMore ? null : _loadMore,
                            child: Text(
                              _loadingMore
                                  ? 'Memuat halaman berikutnya…'
                                  : 'Muat hasil berikutnya '
                                      '(halaman ${_page + 1})',
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(widget.site.name, style: AppText.barTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: body,
    );
  }
}

class _NovelDetailScreen extends StatefulWidget {
  const _NovelDetailScreen({
    required this.site,
    required this.item,
    required this.client,
    this.offline,
  });

  final HutatsuNovelSite site;
  final HutatsuNovelItem item;
  final HutatsuNovelClient client;
  final NovelChapterOffline? offline;

  @override
  State<_NovelDetailScreen> createState() => _NovelDetailScreenState();
}

class _NovelDetailScreenState extends State<_NovelDetailScreen> {
  HutatsuNovelDetailResult? _result;
  bool _loading = true;
  final Set<String> _busy = <String>{};
  final TextEditingController _chapterFilter = TextEditingController();
  String _filter = '';
  bool _newestFirst = false;
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  @override
  void dispose() {
    _chapterFilter.dispose();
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

  Future<void> _toggleDownload(
    HutatsuNovelChapter chapter,
    int index,
  ) async {
    final offline = widget.offline;
    if (offline == null || _busy.contains(chapter.url.toString())) return;
    _update(() => _busy.add(chapter.url.toString()));
    String? error;
    if (offline.isDownloaded(widget.site, chapter)) {
      await offline.delete(widget.site, chapter);
    } else {
      error = await offline.download(
        client: widget.client,
        site: widget.site,
        item: widget.item,
        chapter: chapter,
        index: index,
      );
    }
    if (!mounted) return;
    _update(() => _busy.remove(chapter.url.toString()));
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Widget _downloadButton(HutatsuNovelChapter chapter, int index) {
    final offline = widget.offline;
    if (offline == null) return const Icon(Icons.chevron_right_rounded);
    final downloaded = offline.isDownloaded(widget.site, chapter);
    final busy = _busy.contains(chapter.url.toString());
    return IconButton(
      key: ValueKey('novel-dl-${chapter.url}'),
      tooltip: downloaded ? 'Hapus unduhan' : 'Unduh chapter',
      icon: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              downloaded
                  ? Icons.download_done_rounded
                  : Icons.download_outlined,
            ),
      onPressed: busy ? null : () => _toggleDownload(chapter, index),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted && !_loading) _update(() => _loading = true);
    final result = await widget.client.detail(
      widget.site,
      widget.item.detailUrl,
    );
    if (!mounted) return;
    _update(() {
      _result = result;
      _loading = false;
    });
  }

  void _openChapter(List<HutatsuNovelChapter> chapters, int index) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _NovelChapterScreen(
          site: widget.site,
          item: widget.item,
          chapters: chapters,
          index: index,
          client: widget.client,
          offline: widget.offline,
        ),
      ),
    );
  }

  /// Metadata detail dari situs (penulis/status/rating/nama
  /// lain/genre buku ini, isi ulang 12). Chip genre benar-
  /// benar menavigasi ke jelajah genre katalog — bukan chip
  /// mati. Baris yang situs kosongkan tidak ditampilkan
  /// (tidak dikarang).
  List<Widget> _detailMeta(
    BuildContext context,
    HutatsuNovelDetail detail,
  ) {
    final statusLabel = switch (detail.status?.toLowerCase()) {
      'ongoing' => 'Berlangsung',
      'completed' => 'Selesai',
      _ => detail.status,
    };
    String countLabel(int n) {
      final digits = '$n';
      final buffer = StringBuffer();
      for (var i = 0; i < digits.length; i++) {
        if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
        buffer.write(digits[i]);
      }
      return buffer.toString();
    }

    final rating = detail.rating;
    final ratingCount = detail.ratingCount;
    final lines = <String>[
      if (statusLabel != null) 'Status: $statusLabel',
      if (rating != null)
        'Rating: ${rating.toStringAsFixed(1).replaceAll('.', ',')}/10'
            '${ratingCount == null ? '' : ' dari ${countLabel(ratingCount)} penilaian'}',
      if (detail.alternativeNames != null)
        'Nama lain: ${detail.alternativeNames}',
    ];
    if (lines.isEmpty &&
        detail.genres.isEmpty &&
        detail.author == null) {
      return const [];
    }
    return [
      if (detail.author != null) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            key: const ValueKey('novel-detail-author'),
            label: Text('Penulis: ${detail.author}'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NovelCatalogScreen(
                  site: widget.site,
                  client: widget.client,
                  offline: widget.offline,
                  initialAuthor: detail.author,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
      for (final line in lines) ...[
        Text(line, style: AppText.body),
        const SizedBox(height: 4),
      ],
      if (detail.genres.isNotEmpty) ...[
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final genre in detail.genres)
              ActionChip(
                key: ValueKey('novel-detail-genre-${genre.slug}'),
                label: Text(genre.name),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => NovelCatalogScreen(
                      site: widget.site,
                      client: widget.client,
                      offline: widget.offline,
                      initialGenre: genre,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ] else
        const SizedBox(height: 8),
    ];
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: _revision,
    builder: (context, _, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final detail = _result?.detail;
    final synopsis = detail?.synopsis;
    final chapters = detail?.chapters ?? const <HutatsuNovelChapter>[];
    // Daftar chapter bisa ribuan (Shadow Slave 3.276 nyata):
    // filter nomor/judul + urutan terbaru + lompat pertama/
    // terbaru, indeks asli dipertahankan untuk reader/unduh.
    final query = _filter.trim().toLowerCase();
    var visible = <({int index, HutatsuNovelChapter chapter})>[
      for (var i = 0; i < chapters.length; i++)
        if (query.isEmpty ||
            chapters[i].title.toLowerCase().contains(query) ||
            '${i + 1}' == query)
          (index: i, chapter: chapters[i]),
    ];
    if (_newestFirst) visible = visible.reversed.toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(widget.item.title, style: AppText.barTitle),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              itemCount: visible.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  // Cover detail dari og:image halaman detail situs
                  // (probe siklus 30: div.book > img sama URL),
                  // fallback cover kartu katalog; keduanya kosong =
                  // placeholder jujur, bukan gambar karangan.
                  // Jarum siklus 32: og:image gagal dimuat tapi cover
                  // katalog beda URL = coba katalog dulu, placeholder
                  // hanya bila keduanya gagal/null. Tanpa cover sama
                  // sekali dan metadata kosong/detail error = ruang
                  // cover 96x144 tidak dirender (bukan ruang kosong).
                  final detailCoverUrl = detail?.coverUrl;
                  final catalogCoverUrl = widget.item.coverUrl;
                  final coverUrl = detailCoverUrl ?? catalogCoverUrl;
                  final hasMetadata =
                      detail != null &&
                      (detail.rating != null ||
                          detail.status != null ||
                          detail.author != null ||
                          detail.genres.isNotEmpty);
                  final showCover = coverUrl != null || hasMetadata;
                  final coverPlaceholder = ColoredBox(
                    color: AppColors.surface2,
                    child: const Icon(Icons.menu_book_outlined),
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showCover) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                key: const ValueKey('novel-detail-cover'),
                                width: 96,
                                height: 144,
                                child: coverUrl == null
                                    ? coverPlaceholder
                                    : CachedNetworkImage(
                                        imageUrl: coverUrl.toString(),
                                        cacheManager:
                                            AppImageCache.cacheManagerOrDefault,
                                        fit: BoxFit.cover,
                                        placeholder: (c, u) => ColoredBox(
                                          color: AppColors.surface2,
                                        ),
                                        errorWidget: (c, u, e) {
                                          final fallback =
                                              detailCoverUrl != null &&
                                                  catalogCoverUrl != null &&
                                                  catalogCoverUrl !=
                                                      detailCoverUrl
                                              ? catalogCoverUrl
                                              : null;
                                          if (fallback == null) {
                                            return coverPlaceholder;
                                          }
                                          return CachedNetworkImage(
                                            imageUrl: fallback.toString(),
                                            cacheManager: AppImageCache
                                                .cacheManagerOrDefault,
                                            fit: BoxFit.cover,
                                            placeholder: (c2, u2) =>
                                                ColoredBox(
                                                  color: AppColors.surface2,
                                                ),
                                            errorWidget: (c2, u2, e2) =>
                                                coverPlaceholder,
                                          );
                                        },
                                      ),
                              ),
                            ),
                            const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (detail != null)
                                  ..._detailMeta(context, detail),
                              ],
                            ),
                          ),
                        ],
                      ),
                      ],
                      const SizedBox(height: 16),
                      if (synopsis != null) ...[
                        Text(synopsis, style: AppText.body),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        'Chapter (${chapters.length})',
                        style: AppText.headline,
                      ),
                      const SizedBox(height: 8),
                      if (chapters.isEmpty) ...[
                        Text(
                          _result?.error ?? 'Chapter belum terbaca.',
                          style: AppText.caption,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Coba lagi'),
                        ),
                      ] else ...[
                        TextField(
                          key: const ValueKey('novel-chapter-filter'),
                          controller: _chapterFilter,
                          textInputAction: TextInputAction.search,
                          onChanged: (value) =>
                              _update(() => _filter = value),
                          decoration: const InputDecoration(
                            hintText: 'Cari nomor atau judul chapter…',
                            prefixIcon: Icon(Icons.search_rounded),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              key: const ValueKey('novel-chapter-first'),
                              onPressed: () => _openChapter(chapters, 0),
                              child: const Text('Chapter pertama'),
                            ),
                            OutlinedButton(
                              key: const ValueKey('novel-chapter-latest'),
                              onPressed: () => _openChapter(
                                chapters,
                                chapters.length - 1,
                              ),
                              child: const Text('Chapter terbaru'),
                            ),
                            OutlinedButton(
                              key: const ValueKey('novel-chapter-order'),
                              onPressed: () => _update(
                                () => _newestFirst = !_newestFirst,
                              ),
                              child: Text(
                                _newestFirst
                                    ? 'Urutan: Terbaru dulu'
                                    : 'Urutan: Terlama dulu',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (query.isNotEmpty || _newestFirst)
                          Text(
                            'Menampilkan ${visible.length} dari '
                            '${chapters.length} chapter',
                            style: AppText.caption,
                          ),
                        if (visible.isEmpty)
                          Text(
                            'Tidak ada chapter yang cocok dengan '
                            '"${_filter.trim()}".',
                            style: AppText.caption,
                          ),
                      ],
                    ],
                  );
                }
                final entry = visible[i - 1];
                final chapter = entry.chapter;
                if (_novelIsTv) {
                  return TvFocusable(
                    autofocus: i == 1,
                    waitForKeyUp: true,
                    variant: TvFocusVariant.row,
                    semanticLabel: chapter.title,
                    onTap: () => _openChapter(chapters, entry.index),
                    child: ListTile(
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(chapter.title, style: AppText.body),
                      trailing: _downloadButton(chapter, entry.index),
                    ),
                  );
                }
                return ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(chapter.title, style: AppText.body),
                  trailing: _downloadButton(chapter, entry.index),
                  onTap: () => _openChapter(chapters, entry.index),
                );
              },
            ),
    );
  }
}

/// Reader teks chapter novel bawaan: paragraf nyata dari situs,
/// prev/next mengikuti daftar chapter detail (bukan tebakan URL).
class _NovelChapterScreen extends StatefulWidget {
  const _NovelChapterScreen({
    required this.site,
    required this.item,
    required this.chapters,
    required this.index,
    required this.client,
    this.offline,
  });

  final HutatsuNovelSite site;
  final HutatsuNovelItem item;
  String get bookTitle => item.title;
  final List<HutatsuNovelChapter> chapters;
  final int index;
  final HutatsuNovelClient client;
  final NovelChapterOffline? offline;

  @override
  State<_NovelChapterScreen> createState() => _NovelChapterScreenState();
}

class _NovelChapterScreenState extends State<_NovelChapterScreen> {
  // Indeks awal dari widget disimpan pada akses pertama;
  // sesudah itu hanya _go yang mengubahnya.
  int? _indexCache;

  int get _index => _indexCache ??= widget.index;

  set _index(int value) => _indexCache = value;
  HutatsuNovelTextResult? _result;
  bool _loading = true;
  bool _fromOffline = false;
  bool _busy = false;
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  HutatsuNovelChapter get _chapter => widget.chapters[_index];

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
    _update(() => _loading = true);
    // Offline dulu: chapter terunduh dibaca dari disk tanpa
    // jaringan; berkas hilang jatuh ke situs seperti biasa.
    final offlineParagraphs = await widget.offline?.offlineParagraphs(
      widget.site,
      _chapter,
    );
    final result = offlineParagraphs != null
        ? HutatsuNovelTextResult(title: _chapter.title, paragraphs: offlineParagraphs, error: null)
        : await widget.client.chapterText(_chapter.url);
    if (!mounted) return;
    _update(() {
      _result = result;
      _fromOffline = offlineParagraphs != null;
      _loading = false;
    });
    if (result.paragraphs.isNotEmpty) {
      await widget.offline?.recordHistory(
        site: widget.site,
        item: widget.item,
        chapter: _chapter,
        index: _index,
      );
    }
  }

  Future<void> _toggleDownload() async {
    final offline = widget.offline;
    if (offline == null || _busy) return;
    _update(() => _busy = true);
    String? error;
    if (offline.isDownloaded(widget.site, _chapter)) {
      await offline.delete(widget.site, _chapter);
    } else {
      error = await offline.download(
        client: widget.client,
        site: widget.site,
        item: widget.item,
        chapter: _chapter,
        index: _index,
      );
    }
    if (!mounted) return;
    _update(() => _busy = false);
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  void _go(int index) {
    if (index < 0 || index >= widget.chapters.length) return;
    _update(() => _index = index);
    _load();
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
        title: Text(_chapter.title, style: AppText.barTitle),
        actions: [
          if (widget.offline case final offline?) ...[
            IconButton(
              key: const ValueKey('novel-bookmark'),
              tooltip: 'Bookmark chapter',
              icon: Icon(
                offline.isBookmarked(
                      widget.site,
                      widget.item,
                      _chapter,
                    )
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
              ),
              onPressed: () async {
                await offline.toggleBookmark(
                  widget.site,
                  widget.item,
                  _chapter,
                );
                if (mounted) _update(() {});
              },
            ),
            IconButton(
              key: const ValueKey('novel-reader-dl'),
              tooltip: offline.isDownloaded(widget.site, _chapter)
                  ? 'Hapus unduhan'
                  : 'Unduh chapter',
              icon: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      offline.isDownloaded(widget.site, _chapter)
                          ? Icons.download_done_rounded
                          : Icons.download_outlined,
                    ),
              onPressed: _busy ? null : _toggleDownload,
            ),
          ],
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : result == null || result.paragraphs.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      result?.error ?? 'Teks chapter kosong.',
                      style: AppText.body,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              children: [
                Text(
                  _fromOffline
                      ? '${widget.bookTitle} · Offline — dari unduhan'
                      : widget.bookTitle,
                  style: AppText.caption,
                ),
                const SizedBox(height: 4),
                Text(_chapter.title, style: AppText.headline),
                const SizedBox(height: 16),
                for (final paragraph in result.paragraphs) ...[
                  SelectableText(paragraph, style: AppText.body),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: _index > 0 ? () => _go(_index - 1) : null,
                      child: const Text('Sebelumnya'),
                    ),
                    FilledButton(
                      autofocus: _novelIsTv,
                      onPressed: _index < widget.chapters.length - 1
                          ? () => _go(_index + 1)
                          : null,
                      child: const Text('Berikutnya'),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
