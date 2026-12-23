
import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../playback/source_health_store.dart';
import '../models/video_source.dart';
import '../identity/zmode_ids.dart';
import 'catalogue_repository.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Sits in front of both catalogues and forwards each call:
///
/// * Browsing (`home`, `search`, `loadedSources`, …) follows the **toggle** —
///   that is the whole point of Hutatsu Mode.
/// * Anything that names a title (`detail`, `episodes`, `sources`, …) follows
///   the **url**: a `zm://` url is metadata, everything else is a source. A
///   title opened from a metadata row must keep resolving through metadata
///   even if the toggle flips underneath it, and a source url can never be
///   answered by AniList.
///
/// One instance lives in the injector; toggling never re-registers anything.
class CatalogueRouter implements CatalogueRepository {
  CatalogueRouter({
    required CatalogueRepository source,
    required CatalogueRepository metadata,
    required bool Function() enabled,
  }) : _source = source,
       _meta = metadata,
       _enabled = enabled;

  final CatalogueRepository _source;
  final CatalogueRepository _meta;
  final bool Function() _enabled;

  CatalogueRepository get _browse => _enabled() ? _meta : _source;
  CatalogueRepository _forUrl(WebUrl url) =>
      ZmodeIds.isZ(url) ? _meta : _source;

  @override
  SourceId get sourceId => _browse.sourceId;
  @override
  List<({EntityId id, String name})> get loadedSources => _browse.loadedSources;
  @override
  bool hasSource(SourceId sourceId) =>
      sourceId == ZmodeIds.sourceId ? _enabled() : _source.hasSource(sourceId);
  @override
  String displayName(SourceId sourceId) => sourceId == ZmodeIds.sourceId
      ? _meta.displayName(sourceId)
      : _source.displayName(sourceId);
  @override
  void syncSearchCache() => _source.syncSearchCache();

  @override
  Future<List<HomeSection>> home({String category = 'sub', SourceId? sourceId}) =>
      _browse.home(category: category, sourceId: sourceId);

  @override
  Future<List<MediaItem>> search(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
  }) => _browse.search(query, category: category, sourceId: sourceId);

  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) => _browse.searchStatus(
    query,
    category: category,
    sourceId: sourceId,
    filtersJson: filtersJson,
    cache: cache,
    page: page,
  );

  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) {
    final via = ZmodeIds.isZ(url) ? 'metadata' : 'source';
    ErrorReporting.info('route $via url=$url sourceId=$sourceId', context: 'detail');
    return _forUrl(url).detail(
      url,
      category: category,
      sourceId: sourceId,
      onPartial: onPartial,
      abandoned: abandoned,
    );
  }

  @override
  Future<void> clearHttpCache() => _source.clearHttpCache();

  @override
  Future<List<Episode>> episodes(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
  }) => _forUrl(url).episodes(url, category: category, sourceId: sourceId);

  @override
  Future<List<VideoSource>> sources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
    bool fast = false,
  }) {
    final via = ZmodeIds.isZ(WebUrl(episodeUrl)) ? 'metadata' : 'source';
    ErrorReporting.debug(
      '[catalogue-router] sources · via=$via url=$episodeUrl '
      'sourceId=$sourceId fast=$fast',
    );
    return _forUrl(WebUrl(episodeUrl)).sources(
      episodeUrl,
      sourceId: sourceId,
      fast: fast,
    );
  }

  @override
  Future<({List<VideoSource> sources, bool done})> polledSources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
  }) => _forUrl(WebUrl(episodeUrl)).polledSources(episodeUrl, sourceId: sourceId);
}
