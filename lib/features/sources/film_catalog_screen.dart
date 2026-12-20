import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/cache/app_image_cache.dart';
import '../../core/di/injector.dart';
import '../../core/hutatsu_ext/hutatsu_ext.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/types/id_url_types.dart';
import '../player/player_screen.dart';
import 'film_embed_player_screen.dart';

/// Pembuka satu server film terpilih. Produksi: embed ke
/// [FilmEmbedPlayerScreen], stream langsung ke player internal.
/// Seam ini hanya untuk test wiring ketukan server.
typedef FilmSourceOpener =
    void Function(
      BuildContext context,
      HutatsuExtSource source,
      List<HutatsuExtSource> allSources,
    );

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
  late final HutatsuExtClient _client =
      widget.client ?? HutatsuExtClient(fetch: hutatsuExtDioFetch);
  HutatsuExtCatalogResult? _result;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final result = await _client.catalog(widget.entry);
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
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
  Widget build(BuildContext context) {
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
      body: _loading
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
                return InkWell(
                  onTap: () => _open(item),
                  child: Column(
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
                  ),
                );
              },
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await widget.client.watch(
      widget.entry,
      widget.item.detailUrl,
    );
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
    });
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
  Widget build(BuildContext context) {
    final result = _result;
    final detail = result?.detail;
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
                if (detail?.synopsis != null) ...[
                  Text(detail!.synopsis!, style: AppText.body),
                  const SizedBox(height: 16),
                ],
                Text('Server putar', style: AppText.headline),
                const SizedBox(height: 8),
                if (result == null || result.sources.isEmpty)
                  Text(
                    result?.error ?? 'Server belum terbaca.',
                    style: AppText.caption,
                  ),
                for (final source in result?.sources ?? const [])
                  ListTile(
                    leading: const Icon(Icons.play_circle_outline),
                    title: Text(source.label, style: AppText.body),
                    subtitle: Text(
                      '${source.url.host} · '
                      '${source.kind == HutatsuExtSourceKind.embed ? 'embed' : 'stream langsung'}',
                      style: AppText.caption,
                    ),
                    trailing: const Icon(Icons.play_arrow_rounded),
                    onTap: () => _openSource(source, result!.sources),
                  ),
              ],
            ),
    );
  }
}
