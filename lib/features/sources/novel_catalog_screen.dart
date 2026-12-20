import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/di/injector.dart';
import '../../core/hutatsu_ext/hutatsu_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import 'film_catalog_screen.dart';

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
  });

  final HutatsuNovelSite site;

  /// Ditanam di Home mode Novel (fresh install nol input): tanpa
  /// Scaffold/AppBar sendiri, katalog langsung jadi isi Home.
  final bool embedded;

  /// Injeksi test; bawaan Dio produksi (fetcher film bawaan).
  final HutatsuNovelClient? client;

  @override
  State<NovelCatalogScreen> createState() => _NovelCatalogScreenState();
}

class _NovelCatalogScreenState extends State<NovelCatalogScreen> {
  late final HutatsuNovelClient _client =
      widget.client ?? HutatsuNovelClient(fetch: hutatsuExtDioFetch);
  final TextEditingController _search = TextEditingController();
  HutatsuNovelCatalogResult? _result;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final result = await _client.catalog(widget.site);
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  Future<void> _runSearch() async {
    final query = _search.text.trim();
    if (query.isEmpty) {
      await _load();
      return;
    }
    setState(() => _loading = true);
    final result = await _client.search(widget.site, query);
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  Future<void> _open(HutatsuNovelItem item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _NovelDetailScreen(
          site: widget.site,
          item: item,
          client: _client,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final body = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _search,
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
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _load,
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
  });

  final HutatsuNovelSite site;
  final HutatsuNovelItem item;
  final HutatsuNovelClient client;

  @override
  State<_NovelDetailScreen> createState() => _NovelDetailScreenState();
}

class _NovelDetailScreenState extends State<_NovelDetailScreen> {
  HutatsuNovelDetailResult? _result;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await widget.client.detail(
      widget.site,
      widget.item.detailUrl,
    );
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  void _openChapter(List<HutatsuNovelChapter> chapters, int index) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _NovelChapterScreen(
          bookTitle: widget.item.title,
          chapters: chapters,
          index: index,
          client: widget.client,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = _result?.detail;
    final chapters = detail?.chapters ?? const <HutatsuNovelChapter>[];
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(widget.item.title, style: AppText.barTitle),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              itemCount: chapters.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (detail?.synopsis != null) ...[
                        Text(detail!.synopsis!, style: AppText.body),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        'Chapter (${chapters.length})',
                        style: AppText.headline,
                      ),
                      const SizedBox(height: 8),
                      if (chapters.isEmpty)
                        Text(
                          _result?.error ?? 'Chapter belum terbaca.',
                          style: AppText.caption,
                        ),
                    ],
                  );
                }
                final chapter = chapters[i - 1];
                if (_novelIsTv) {
                  return TvFocusable(
                    autofocus: i == 1,
                    waitForKeyUp: true,
                    variant: TvFocusVariant.row,
                    semanticLabel: chapter.title,
                    onTap: () => _openChapter(chapters, i - 1),
                    child: ListTile(
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(chapter.title, style: AppText.body),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  );
                }
                return ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(chapter.title, style: AppText.body),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openChapter(chapters, i - 1),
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
    required this.bookTitle,
    required this.chapters,
    required this.index,
    required this.client,
  });

  final String bookTitle;
  final List<HutatsuNovelChapter> chapters;
  final int index;
  final HutatsuNovelClient client;

  @override
  State<_NovelChapterScreen> createState() => _NovelChapterScreenState();
}

class _NovelChapterScreenState extends State<_NovelChapterScreen> {
  late int _index = widget.index;
  HutatsuNovelTextResult? _result;
  bool _loading = true;

  HutatsuNovelChapter get _chapter => widget.chapters[_index];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final result = await widget.client.chapterText(_chapter.url);
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  void _go(int index) {
    if (index < 0 || index >= widget.chapters.length) return;
    setState(() => _index = index);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(_chapter.title, style: AppText.barTitle),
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
                Text(widget.bookTitle, style: AppText.caption),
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
