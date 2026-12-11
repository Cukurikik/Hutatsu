import '../error/failure.dart';
import '../error/result.dart';
import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../playback/source_health_store.dart';
import '../models/video_source.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// What the catalogue screens (Home, Detail, Search) need from whatever is
/// feeding them. `SourceRepository` already satisfies this; `MetadataRepository`
/// is the other implementation. Screens hold this type and never learn which
/// one they have.
abstract interface class CatalogueRepository {
  SourceId get sourceId;
  List<({EntityId id, String name})> get loadedSources;
  bool hasSource(SourceId sourceId);
  String displayName(SourceId sourceId);
  void syncSearchCache();

  Future<List<HomeSection>> home({String category = 'sub', SourceId? sourceId});

  Future<List<MediaItem>> search(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
  });

  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  });

  /// [onPartial], when supplied, may be called ONCE with a usable but
  /// incomplete detail before the returned future completes: the metadata is
  /// in, the episode list is not. Only [MetadataRepository] uses it — pairing
  /// a metadata title with a source means searching each installed source in
  /// turn, which is what makes that call slow, and none of the title, art or
  /// synopsis has to wait for it. A source repository already holds
  /// everything and never calls it, so a caller that just wants the finished
  /// detail simply omits it.
  /// [abandoned] lets a caller say the answer is no longer wanted — the
  /// screen was closed before the fetch came back.
  ///
  /// Provider work runs strictly one call at a time (see `_serialized` in
  /// provider_manager.dart), and a fetch nobody is waiting for still holds
  /// that queue. Opening three titles five seconds apart made them take 12s,
  /// 24s and 27s in a shared report — each waiting out the ones already backed
  /// out of. Asked when a queued call is about to start, so leaving stops the
  /// pile-up; a call already running cannot be recalled.
  ///
  /// Optional and null by default: every existing caller keeps exactly the
  /// behaviour it has, and only a screen that knows when it is gone opts in.
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  });

  Future<void> clearHttpCache();

  Future<List<Episode>> episodes(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
  });

  Future<List<VideoSource>> sources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
    bool fast = false,
  });

  Future<({List<VideoSource> sources, bool done})> polledSources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
  });
}

/// The [Result]-returning form of the catalogue reads (ronde 22).
///
/// The interface above still throws, and its three implementations
/// (source, metadata, router) are untouched: this extension is the
/// boundary where a throw becomes a typed [Err], so the cubits that
/// consume home/search branch on a value instead of catching. It lives
/// in an extension rather than as concrete interface methods because
/// every test fake `implements CatalogueRepository` — a concrete method
/// would have to be re-implemented by all of them, while an extension
/// applies to the real repositories and the fakes alike. A later ronde
/// can fold these into the interface once the remaining callers migrate.
///
/// [timeout], when given, is applied to the underlying future exactly
/// where callers used to apply `.timeout(...)` themselves, so a deadline
/// still surfaces as a [TimeoutFailure] and not as a thrown
/// `TimeoutException` escaping the boundary.
extension CatalogueRepositoryResult on CatalogueRepository {
  Future<Result<List<HomeSection>>> homeResult({
    String category = 'sub',
    SourceId? sourceId,
    Duration? timeout,
  }) => Result.guard(() {
    final future = home(category: category, sourceId: sourceId);
    return timeout == null ? future : future.timeout(timeout);
  });

  Future<Result<List<MediaItem>>> searchResult(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    Duration? timeout,
  }) => Result.guard(() {
    final future = search(query, category: category, sourceId: sourceId);
    return timeout == null ? future : future.timeout(timeout);
  });

  Future<Result<({List<MediaItem> items, SourceOutcome outcome})>>
  searchStatusResult(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
    Duration? timeout,
  }) => Result.guard(() {
    final future = searchStatus(
      query,
      category: category,
      sourceId: sourceId,
      filtersJson: filtersJson,
      cache: cache,
      page: page,
    );
    return timeout == null ? future : future.timeout(timeout);
  });
}
