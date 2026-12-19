import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/async/latest_only.dart';
import '../../../core/di/injector.dart';
import '../../../core/provider/provider_manager.dart';
import '../../../core/error/exceptions.dart';
import '../../../core/anilist/anilist_network_policy.dart';
import '../../../core/error/network_failure.dart';
import '../../../core/lnreader/novel_cloudflare.dart';
import '../../../core/metadata/episode_metadata_service.dart';
import '../../../core/metadata/metadata_enrichment.dart';
import '../../../core/metadata/title_badges.dart';
import '../../../core/models/episode.dart';
import '../../../core/models/episode_title.dart';
import '../../../core/models/media_detail.dart';
import '../../../core/models/media_extras.dart';
import '../../../core/models/provider_info.dart';
import '../../../core/playback/playback_prefs.dart';
import '../../../core/privacy/incognito_mode.dart';
import '../../../core/profiles/viewer_profile.dart';
import '../detail_offline_cache.dart';
import '../../../core/playback/title_prefs.dart';
import '../../../core/repository/catalogue_repository.dart';
import '../../../core/zmode/metadata_repository.dart';
import '../../../core/zmode/season_chain.dart';
import '../../../core/zmode/zmode_ids.dart';
import '../../../core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

export '../../../core/models/episode_title.dart'
    show cleanTitle, carryEpisodeDisplayMeta;
import 'package:hutatsu/core/types/id_url_types.dart';

/// Lifecycle of the detail load. Mirrors Sozo Read's `DetailStatus`
/// (we drop `initial` — the cubit starts in `loading` since `load()`
/// fires immediately on construction).
enum DetailStatus { loading, success, error }

/// Immutable view-state for the Detail screen. Owns everything that used
/// to live in `_DetailScreenState`'s setState fields: the fetched
/// [MediaDetail], the sub/dub [category], the selected season, and the
/// description-expanded flag. The scroll-driven app-bar title fade is
/// pure UI state and intentionally stays widget-level.
class DetailState extends Equatable {
  const DetailState({
    this.status = DetailStatus.loading,
    this.detail,
    this.category = 'sub',
    this.selectedSeason = 1,
    this.descExpanded = false,
    this.error,
    this.cast = const [],
    this.relations = const [],
    this.seasons = const [],
    this.cloudflareUrl,
    this.episodesLoading = false,
    this.extrasLoading = false,
    this.badges,
    this.offlineSavedAt,
    this.cachedProgress,
  });

  /// The age tag and IMDb score for the Overview's top row. Null until found,
  /// and for titles that have neither.
  final TitleBadges? badges;

  final DetailStatus status;
  final MediaDetail? detail;

  /// Cast + related titles, fetched async from a metadata API after the detail
  /// loads (AniList for anime, TMDB for movie/TV). Empty until resolved.
  final List<CastMember> cast;
  final List<MediaRelation> relations;

  /// The franchise's seasons in order, when it has more than one. Empty for
  /// the great majority of titles, which is what tells the Relations tab to
  /// draw no Seasons section at all. See [SeasonChain].
  final List<SeasonEntry> seasons;
  final bool extrasLoading;

  /// 'sub' | 'dub'. Drives the Sub/Dub toggle and the player `category`.
  final String category;
  final int selectedSeason;
  final bool descExpanded;
  final String? error;

  /// Set when the source (Mihon/Aniyomi) throws [CloudflareRequiredException],
  /// or a novel plugin's swallowed fetch failure is picked up from
  /// [NovelCloudflare]'s latch — the URL to open in the visible WebView
  /// solve. Null in every other state. Mirrors `HomeState.cloudflareUrl`.
  final CloudflareUrl? cloudflareUrl;

  /// True between the metadata landing and the episode list arriving. The
  /// screen is fully usable in that window — only the episode list is still
  /// coming — so Play/Download keep their normal look and the Episodes tab
  /// shows a skeleton instead of "no episodes".
  final bool episodesLoading;

  /// Non-null only while the page on screen is the persisted offline
  /// snapshot rather than fresh data: when that snapshot was saved. The
  /// banner labels the page stale from this stamp; fresh data clears it.
  final DateTime? offlineSavedAt;

  /// Tracker progress as last known (from the offline snapshot, then
  /// refreshed online). Seeds episode grey-out with no network.
  final int? cachedProgress;

  bool get showingOfflineCache => offlineSavedAt != null;

  DetailState copyWith({
    DetailStatus? status,
    MediaDetail? detail,
    String? category,
    int? selectedSeason,
    bool? descExpanded,
    String? error,
    List<CastMember>? cast,
    List<MediaRelation>? relations,
    List<SeasonEntry>? seasons,
    CloudflareUrl? cloudflareUrl,
    bool clearCloudflareUrl = false,
    bool? episodesLoading,
    bool? extrasLoading,
    TitleBadges? badges,
    DateTime? offlineSavedAt,
    bool clearOfflineSavedAt = false,
    int? cachedProgress,
    bool clearCachedProgress = false,
    bool clearBadges = false,
    bool clearDetail = false,
    bool clearError = false,
  }) => DetailState(
    status: status ?? this.status,
    detail: clearDetail ? null : (detail ?? this.detail),
    category: category ?? this.category,
    selectedSeason: selectedSeason ?? this.selectedSeason,
    descExpanded: descExpanded ?? this.descExpanded,
    error: clearError ? null : (error ?? this.error),
    cast: cast ?? this.cast,
    relations: relations ?? this.relations,
    seasons: seasons ?? this.seasons,
    cloudflareUrl: clearCloudflareUrl
        ? null
        : (cloudflareUrl ?? this.cloudflareUrl),
    episodesLoading: episodesLoading ?? this.episodesLoading,
    extrasLoading: extrasLoading ?? this.extrasLoading,
    badges: clearBadges ? null : (badges ?? this.badges),
    offlineSavedAt:
        clearOfflineSavedAt ? null : (offlineSavedAt ?? this.offlineSavedAt),
    cachedProgress:
        clearCachedProgress ? null : (cachedProgress ?? this.cachedProgress),
  );

  @override
  List<Object?> get props => [
    status,
    detail,
    episodesLoading,
    category,
    selectedSeason,
    descExpanded,
    error,
    cast,
    relations,
    seasons,
    cloudflareUrl,
    badges,
    offlineSavedAt,
    cachedProgress,
  ];
}

class DetailCubit extends Cubit<DetailState> {
  DetailCubit({
    required CatalogueRepository repo,
    required WebUrl url,
    SourceId? sourceId,
    TitlePrefsStore? prefs,
    MalId? seedMalId,
    ProviderType? seedType,
    this.prefer,
    DetailOfflineCache? offlineCache,
    bool seedAdult = false,
  }) : _repo = repo,
       _offline = offlineCache ?? DetailOfflineCache(),
       _seedAdult = seedAdult,
       _url = url,
       _sourceId = sourceId,
       _prefs = prefs ?? sl<TitlePrefsStore>(),
       // Seed the INITIAL category from the per-title remembered choice so the
       // Sub/Dub toggle reflects the saved value on the very first render (no
       // flash from 'sub' → remembered). Else Settings › Default audio, else
       // 'sub'. Must match openPlayer's launchCategory so Z Mode's remembered
       // cut (set on detail fetch) agrees with the player category — otherwise
       // Default audio = Dub still resolved the sub list.
       super(
         DetailState(
           category:
               (prefs ?? sl<TitlePrefsStore>()).category(SourceId(sourceId ?? ''), ShowUrl(url)) ??
               (sl.isRegistered<PlaybackPrefs>()
                   ? sl<PlaybackPrefs>().defaultCategory
                   : 'sub'),
         ),
       ) {
    // Live re-gate: a profile switch, Kids toggle or incognito flip while
    // a cached page is on screen must not leave another identity's (or an
    // adult) snapshot readable. Fresh pages keep their existing gates.
    IncognitoMode.notifier.addListener(_regateOffline);
    // The NSFW toggle is part of the adult gate too: flipping it off
    // while an adult snapshot is on screen must hide that snapshot live,
    // exactly like the profile/Kids/incognito flips above.
    PlaybackPrefs.nsfwSourcesChanges.addListener(_regateOffline);
    if (sl.isRegistered<ViewerProfileStore>()) {
      final profiles = sl<ViewerProfileStore>();
      profiles.active.addListener(_regateOffline);
      profiles.revision.addListener(_regateOffline);
      profiles.contextRevision.addListener(_regateOffline);
    }
    // Prefetch episode metadata using the MAL id we already know from the
    // tapped item, so the AniZip call overlaps the detail fetch and episodes
    // render already-enriched instead of popping in ~0.3s later. Fire-and-
    // forget; the service dedupes this against the enrichment call and never
    // throws. Id-less titles (no seed id) just enrich after load, as before.
    if (seedType == ProviderType.anime && seedMalId != null) {
      sl<EpisodeMetadataService>().animeEpisodeMeta(seedMalId);
    }
  }

  final CatalogueRepository _repo;
  final DetailOfflineCache _offline;
  final bool _seedAdult;

  /// Identity/classification of the snapshot currently on screen, for
  /// the live re-gate. Null unless [DetailState.showingOfflineCache].
  String? _cacheIdentity;
  bool _cacheAdult = false;

  /// The snapshot last shown, kept so a partial paint followed by a
  /// failed fetch can fall back to it instead of an error page. Cleared
  /// once fresh data lands in full.
  DetailOfflineSnapshot? _lastSnapshot;
  String? _lastSnapshotIdentity;

  /// When the content on screen was fetched. Persists that add no new
  /// fetch (season, progress, enrichment ids) reuse this stamp so the
  /// offline snapshot never looks fresher than its content.
  DateTime? _contentFetchedAt;

  /// Identity the current fetch started under. Persists are bound to it:
  /// a profile flip mid-fetch must not file the fetched content into the
  /// new identity's cache bucket.
  String? _contentIdentity;

  /// True while a partial paint (metadata/catalogue episodes, source
  /// match still in flight) is on screen. A partial must never persist
  /// over the complete snapshot already on disk.
  bool _partialPaint = false;

  /// Identity/classification of the partial paint on screen. A partial
  /// displaces the snapshot and clears its stale stamp, so without
  /// this the live re-gate would disarm exactly while adult metadata
  /// is painted: a Kids/incognito/identity/NSFW/adult-metadata flip
  /// must hide a painted partial just like a painted snapshot.
  String? _partialIdentity;
  bool _partialAdult = false;

  /// Whether the adult gate was open when the fetch started / the
  /// partial painted / the snapshot showed. The re-gate is about a
  /// FLIP: an adult page opened with the gate already closed (say,
  /// incognito browsing) keeps the fresh page's existing gates, but a
  /// gate that closes mid-paint hides what it had allowed.
  bool _contentAdultAllowed = false;
  bool _partialAdultAllowed = false;
  bool _cacheAdultAllowed = false;
  bool _hiddenAdultAllowed = false;

  /// True after the live re-gate hid a painted snapshot/partial while
  /// a fetch is still in flight. The landing full detail is then
  /// re-gated too: hiding the partial only for the fetch to repaint
  /// the same adult page a beat later under Kids would undo the hide.
  /// Cleared when a fetch starts, or when the landing detail passes
  /// the gate again (the flip was undone meanwhile).
  bool _gateHidden = false;

  /// Identity flip for landing/partial purposes. An empty fetch
  /// identity means the profile had not loaded yet when the fetch
  /// started — resolving to a known identity mid-fetch is not a flip
  /// to another identity. A known identity changing (or vanishing)
  /// is.
  static bool _identityFlipped(String? from, String now) =>
      from != null && from.isNotEmpty && from != now;

  @override
  Future<void> close() {
    IncognitoMode.notifier.removeListener(_regateOffline);
    PlaybackPrefs.nsfwSourcesChanges.removeListener(_regateOffline);
    if (sl.isRegistered<ViewerProfileStore>()) {
      final profiles = sl<ViewerProfileStore>();
      profiles.active.removeListener(_regateOffline);
      profiles.revision.removeListener(_regateOffline);
      profiles.contextRevision.removeListener(_regateOffline);
    }
    return super.close();
  }

  void _regateOffline() {
    if (isClosed) return;
    final gate = _offline.gate;
    if (state.showingOfflineCache) {
      if (gate.identity == _cacheIdentity &&
          gate.allows(adult: _cacheAdult)) {
        return;
      }
    } else if (_partialPaint || state.detail != null) {
      // Hide on an identity flip, or on the adult gate closing under
      // an adult partial it had allowed at paint time. A partial
      // painted with the gate already closed by incognito alone
      // keeps the fresh page's existing gates — incognito is privacy,
      // not prohibition. Kids is prohibition: a partial painted in
      // incognito hides the moment Kids turns on, even though the
      // gate was never open for it.
      // A fully landed fresh page re-gates exactly like a partial:
      // an adult page (or another identity's page, episodes and
      // progress included) must not stay readable after a flip to
      // Kids / another identity / incognito while this screen
      // lives in the stack. Classification is recomputed live from
      // the detail on screen, so enrichment cannot launder it.
      final freshAdult = !_partialPaint &&
          state.detail != null &&
          _offline.classifyAdult(
            state.detail!,
            seedAdult: _seedAdult,
            sourceId: _cacheSourceId,
          );
      final identityFlipped = _identityFlipped(
        _partialPaint ? _partialIdentity : _contentIdentity,
        gate.identity,
      );
      final adultGateClosed = (_partialPaint ? _partialAdult : freshAdult) &&
          !gate.allows(adult: true) &&
          ((_partialPaint ? _partialAdultAllowed : _contentAdultAllowed) ||
              (gate.profileLoaded && gate.isKids));
      if (!identityFlipped && !adultGateClosed) return;
    } else {
      return;
    }
    _hiddenAdultAllowed = state.showingOfflineCache
        ? _cacheAdultAllowed
        : (_partialPaint ? _partialAdultAllowed : _contentAdultAllowed);
    _cacheIdentity = null;
    _partialPaint = false;
    _partialIdentity = null;
    _gateHidden = true;
    _lastSnapshot = null;
    _lastSnapshotIdentity = null;
    emit(
      state.copyWith(
        status: DetailStatus.error,
        error: 'offline',
        clearDetail: true,
        clearOfflineSavedAt: true,
        clearCachedProgress: true,
        clearBadges: true,
        episodesLoading: false,
        extrasLoading: false,
        cast: const [],
        relations: const [],
        seasons: const [],
      ),
    );
  }

  /// Shows [snap] only if the live gate still belongs to the identity
  /// the snapshot was read under and still allows its classification.
  /// A flip between the cache read and this paint (the read, a prefs
  /// write and the fetch all await in between) must not display one
  /// identity's snapshot under another — and must not stamp the new
  /// identity as the snapshot's owner, which would disarm the live
  /// re-gate. Returns whether the snapshot is on screen.
  bool _showSnapshot(DetailOfflineSnapshot snap, {String? error}) {
    if (isClosed) return false;
    final gate = _offline.gate;
    if (gate.identity != snap.identity ||
        !gate.allows(adult: snap.adult)) {
      return false;
    }
    _cacheIdentity = snap.identity;
    _cacheAdult = snap.adult;
    _cacheAdultAllowed = gate.allows(adult: true);
    _lastSnapshot = snap;
    _lastSnapshotIdentity = snap.identity;
    _partialPaint = false;
    _partialIdentity = null;
    emit(
      state.copyWith(
        status: DetailStatus.success,
        detail: snap.detail,
        category: snap.category,
        selectedSeason: snap.selectedSeason,
        offlineSavedAt: snap.savedAt,
        cachedProgress: snap.progress,
        clearCachedProgress: snap.progress == null,
        episodesLoading: false,
        error: error,
        clearError: error == null,
        clearCloudflareUrl: true,
      ),
    );
    return true;
  }

  /// Falls back to the snapshot a partial paint displaced, when the fetch
  /// then failed. Re-gated: a flip since the snapshot was shown means it
  /// stays hidden. Returns whether the snapshot is back on screen.
  bool _restoreSnapshot(String reason) {
    final snap = _lastSnapshot;
    if (snap == null || state.showingOfflineCache) return false;
    final gate = _offline.gate;
    if (gate.identity != _lastSnapshotIdentity ||
        !gate.allows(adult: snap.adult)) {
      return false;
    }
    return _showSnapshot(snap, error: reason);
  }

  /// Paints a partial (metadata first, source match still in flight),
  /// recording its identity/classification for the live re-gate. A
  /// partial that the gate already disallows (flip between fetch start
  /// and paint) is not painted at all.
  bool _paintPartial(MediaDetail partial, {required bool episodesLoading}) {
    final gate = _offline.gate;
    final adult = _offline.classifyAdult(
      partial,
      seedAdult: _seedAdult,
      sourceId: _cacheSourceId,
    );
    if (_identityFlipped(_contentIdentity, gate.identity) ||
        (adult &&
            !gate.allows(adult: true) &&
            (_contentAdultAllowed ||
                (gate.profileLoaded && gate.isKids)))) {
      _hiddenAdultAllowed = _contentAdultAllowed;
      _gateHidden = true;
      return false;
    }
    _cacheIdentity = null;
    _partialPaint = true;
    _partialIdentity = gate.identity;
    _partialAdult = adult;
    _partialAdultAllowed = gate.allows(adult: true);
    _contentFetchedAt = _offline.clockNow();
    emit(state.copyWith(
      status: DetailStatus.success,
      detail: partial,
      episodesLoading: episodesLoading,
      clearOfflineSavedAt: true,
      clearError: true,
    ));
    return true;
  }

  /// Whether the landing full detail must stay hidden. Checked on
  /// EVERY landing, not only after the re-gate hid a painted
  /// snapshot/partial: a fetch that painted nothing (no snapshot, no
  /// partial) while the identity flipped or the adult gate closed
  /// open→closed must not repaint the adult page under the new gate
  /// just because there was nothing on screen to hide.
  ///
  /// Incognito is not Kids: a fetch started in incognito (gate closed
  /// by privacy alone) may land in incognito, but Kids is prohibition
  /// — an adult landing under a loaded Kids profile blocks whether
  /// the fetch started open, in incognito, or already under Kids.
  /// The closed placeholder gate (profile not loaded yet, isKids
  /// defaulting true) is unknown, not Kids.
  bool _landingBlocked(
    MediaDetail detail, {
    required String? fetchIdentity,
    required bool fetchAdultAllowed,
  }) {
    final gate = _offline.gate;
    final adult = _offline.classifyAdult(
      detail,
      seedAdult: _seedAdult,
      sourceId: _cacheSourceId,
    );
    final blocked =
        _identityFlipped(fetchIdentity, gate.identity) ||
        (adult &&
            !gate.allows(adult: true) &&
            (fetchAdultAllowed ||
                _hiddenAdultAllowed ||
                (gate.profileLoaded && gate.isKids)));
    if (blocked) {
      _hiddenAdultAllowed = fetchAdultAllowed || _hiddenAdultAllowed;
      _gateHidden = true;
      return true;
    }
    _gateHidden = false;
    if ((fetchIdentity == null || fetchIdentity.isEmpty) &&
        gate.identity.isNotEmpty) {
      _contentIdentity = gate.identity;
    }
    return false;
  }

  /// Emits the hidden state for a landing detail the gate still
  /// disallows (the re-gate already cleared the paint; this keeps the
  /// fetch from repainting it).
  void _emitGateHidden() {
    _partialPaint = false;
    _partialIdentity = null;
    emit(
      state.copyWith(
        status: DetailStatus.error,
        error: 'offline',
        clearDetail: true,
        clearOfflineSavedAt: true,
        clearCachedProgress: true,
        clearBadges: true,
        episodesLoading: false,
        extrasLoading: false,
        cast: const [],
        relations: const [],
        seasons: const [],
      ),
    );
  }

  /// The cache key's source component. One spelling everywhere — read,
  /// write and progress updates — or a title opened without a source id
  /// writes under the detail's source and reads under '', never hitting.
  String get _cacheSourceId => _sourceId ?? '';

  Future<void> _persist(MediaDetail detail, {int? progress}) async {
    // A partial paint is not the complete page: persisting it (via an
    // enrichment patch, a season tap or tracker progress landing early)
    // would overwrite the complete snapshot on disk with catalogue
    // episodes and a fresher stamp. The full fetch persists on landing,
    // carrying whatever season/progress state accumulated meanwhile.
    if (_partialPaint) return;
    await _offline.write(
      detail: detail,
      keySourceId: _cacheSourceId,
      keyUrl: _url,
      category: state.category,
      selectedSeason: state.selectedSeason,
      seedAdult: _seedAdult,
      progress: progress ?? state.cachedProgress,
      savedAt: _contentFetchedAt,
      expectedIdentity: _contentIdentity,
    );
  }

  /// Records tracker progress learned online so the offline snapshot
  /// greys out watched episodes/chapters with no network. On a cached
  /// page only the progress field moves — the save stamp stays honest.
  /// [progress] null means the tracker no longer has this title (entry
  /// removed / progress gone): the cached count is cleared, not left
  /// greying out episodes from a list entry that no longer exists.
  void noteProgress(int? progress) {
    if (isClosed || (progress != null && progress < 0)) return;
    if (progress != null) {
      progress = clampDetailOfflineProgress(progress);
    }
    // A decrease is data too: a tracker reset / rewatch / removal must
    // replace the cached count, not leave the old high-water mark
    // greying out episodes forever.
    if (progress == state.cachedProgress) return;
    emit(
      state.copyWith(
        cachedProgress: progress,
        clearCachedProgress: progress == null,
      ),
    );
    final detail = state.detail;
    if (detail == null) return;
    if (state.showingOfflineCache) {
      _offline.updateProgress(
        sourceId: _cacheSourceId,
        url: _url,
        category: state.category,
        progress: progress,
        clearProgress: progress == null,
      );
    } else if (progress == null) {
      // _persist's null progress falls back to state, which was just
      // cleared — so the disk snapshot loses the count too.
      _persist(detail);
    } else {
      _persist(detail, progress: progress);
    }
  }

  /// Read this title from a specific metadata catalogue — set when it was
  /// opened from a tracker that has one, so an AniList library entry opens
  /// AniList's page even if MyAnimeList is the app-wide pick.
  final PreferredProvider? prefer;

  /// The metadata fetch, honouring [prefer] when there is one. The router has
  /// no opinion about providers, so a preference goes straight to the
  /// repository that does.
  Future<MediaDetail> _fetchDetail({
    required String category,
    void Function(MediaDetail partial)? onPartial,
  }) {
    // Backing out before this lands means the answer is no longer wanted.
    // Provider calls run one at a time, so a fetch left running holds up the
    // NEXT title you open — which is how three titles opened five seconds
    // apart took 12s, 24s and 27s in a shared report. Closed is the whole
    // test: this cubit is created per detail screen and closed with it.
    bool gone() => isClosed;
    final p = prefer;
    if (p != null && sl.isRegistered<MetadataRepository>()) {
      return sl<MetadataRepository>().detail(
        _url,
        category: category,
        sourceId: _sourceId,
        onPartial: onPartial,
        prefer: p,
        abandoned: gone,
      );
    }
    return _repo.detail(
      _url,
      category: category,
      sourceId: _sourceId,
      onPartial: onPartial,
      abandoned: gone,
    );
  }
  final WebUrl _url;
  final TitlePrefsStore _prefs;

  /// The in-flight (or completed) movie→anime MAL-id resolution for this title,
  /// if it's a movie-typed candidate. The player launch awaits this so a fast
  /// Play still scrobbles to AniList/MAL instead of losing the race. Null when
  /// the title isn't a movie-typed promotion candidate.
  Future<int?>? _animePromotion;
  Future<int?>? get animePromotion => _animePromotion;

  /// The owning item's source. When null, repo calls fall back to the
  /// active source. Set from `DetailScreen(item:).sourceId` so a title
  /// opened from My List / cross-source rows queries its OWN provider.
  final SourceId? _sourceId;

  /// Stable key component for per-title prefs. Falls back to '' when the
  /// owning source is unknown (active-source title) — robust, never throws.
  SourceId get _prefsSourceId => SourceId(_sourceId ?? '');

  /// True for zm:// anime/movie/tv — catalogue episodes land in one shot.
  bool get _zmVideoDetail {
    final c = ZmodeIds.parseShow(_url);
    if (c == null) return false;
    return c.kind != ZKind.manga && c.kind != ZKind.novel;
  }

  void _log(String msg, {String level = 'I'}) =>
      ErrorReporting.log('[detail] $msg', level: level);

  /// Initial fetch. Emits loading then success/error for the current
  /// [DetailState.category] (the per-title remembered choice, else 'sub').
  Future<void> load() async {
    final fetchIdentity = _offline.gate.identity;
    final fetchAdultAllowed = _offline.gate.allows(adult: true);
    _contentIdentity = fetchIdentity;
    _contentAdultAllowed = fetchAdultAllowed;
    _hiddenAdultAllowed = false;
    _gateHidden = false;
    final sw = Stopwatch()..start();
    _log(
      'load start url=$_url sourceId=${_sourceId ?? "active"} '
      'cat=${state.category} zmVideo=$_zmVideoDetail',
    );
    // Offline-first paint: the persisted snapshot (gate-checked inside
    // the cache) shows immediately and stays if the fetch then fails;
    // fresh data replaces it and clears the stale stamp.
    final snapshot = await _offline.read(
      sourceId: _cacheSourceId,
      url: _url,
      category: state.category,
    );
    if (isClosed) return;
    if (snapshot != null && _showSnapshot(snapshot)) {
      _log('load offline snapshot savedAt=${snapshot.savedAt}');
    } else {
      emit(
        state.copyWith(status: DetailStatus.loading, clearCloudflareUrl: true),
      );
    }
    try {
      final detail = await _fetchDetail(
        category: state.category,
        // Metadata titles paint catalogue episodes immediately; source matching
        // is deferred to Play / download / the source row on the Detail screen.
        onPartial: (partial) {
          if (isClosed ||
              (state.status != DetailStatus.loading &&
                  !state.showingOfflineCache)) {
            return;
          }
          _log(
            'load partial title="${partial.title}" eps=${partial.episodes.length} '
            '${sw.elapsedMilliseconds}ms',
          );
          if (!_paintPartial(partial, episodesLoading: !_zmVideoDetail)) {
            return;
          }
          // Cast and Relations run off malId/tmdbId/title, all of which are
          // here already — they were waiting on the source match and episode
          // fetch below, which they never use, so they landed a beat after the
          // episodes. Started here they resolve alongside it instead.
          //
          // The call after the await stays: it joins this one when it is still
          // running, and covers the paths that never emit a partial at all.
          _enrich(partial);
        },
      );
      // Backing out while this was in flight closes the cubit, and every emit
      // below then throws "Cannot emit new states after calling close" — 41 of
      // them across the shared reports. The work is finished either way; there
      // is just no longer a screen to tell.
      if (isClosed) return;
      // A novel (LNReader) plugin swallows its own fetch failure and returns
      // an empty detail rather than throwing (LnReaderProvider.getDetail's
      // fallback), so a Cloudflare challenge never reaches the catch below.
      // Pick the URL up from the same latch Home reads — only when nothing
      // useful actually came back, so a genuinely empty (if odd) title never
      // gets mistaken for a block.
      final latched = detail.title.isEmpty ? NovelCloudflare.pendingUrl : null;
      if (latched != null) {
        _log('load cloudflare latched ${sw.elapsedMilliseconds}ms', level: 'W');
        if (state.showingOfflineCache) {
          emit(state.copyWith(error: 'load_failed', episodesLoading: false));
          return;
        }
        if (_restoreSnapshot('load_failed')) return;
        emit(state.copyWith(
          status: DetailStatus.error,
          cloudflareUrl: CloudflareUrl(latched),
          episodesLoading: false,
        ));
        return;
      }
      NovelCloudflare.clear();
      if (_landingBlocked(
        detail,
        fetchIdentity: fetchIdentity,
        fetchAdultAllowed: fetchAdultAllowed,
      )) {
        _emitGateHidden();
        return;
      }
      _log(
        'load success title="${detail.title}" eps=${detail.episodes.length} '
        '${sw.elapsedMilliseconds}ms',
      );
      // Keep AniZip/TMDB episode names that already painted on the catalogue
      // partial — the matched source's "Episode N" list must not wipe them.
      final carried = detail.copyWith(
        episodes: carryEpisodeDisplayMeta(
          state.detail?.episodes,
          detail.episodes,
        ),
      );
      _cacheIdentity = null;
      _lastSnapshot = null;
      _lastSnapshotIdentity = null;
      _partialPaint = false;
      _partialIdentity = null;
      _contentFetchedAt = _offline.clockNow();
      emit(state.copyWith(
        status: DetailStatus.success,
        detail: carried,
        episodesLoading: false,
        clearOfflineSavedAt: true,
        clearError: true,
      ));
      _persist(carried);
      _enrich(carried);
    } on CloudflareRequiredException catch (e) {
      // The last emit in here without one: a catch is not covered by the
      // isClosed check in the try body, and the fetch that threw is exactly
      // the slow kind somebody backs out of.
      if (isClosed) return;
      _log('load cloudflare required ${e.url} ${sw.elapsedMilliseconds}ms', level: 'W');
      if (state.showingOfflineCache) {
        emit(state.copyWith(error: 'load_failed', episodesLoading: false));
        return;
      }
      if (_restoreSnapshot('load_failed')) return;
      emit(state.copyWith(
        status: DetailStatus.error,
        cloudflareUrl: CloudflareUrl(e.url),
        episodesLoading: false,
      ));
    } on ProviderCallAbandoned {
      // We asked for this: the screen closed while the call sat in the queue.
      // Returning here keeps it out of the log and skips the offline probe
      // below, which would be a network round trip for an answer nobody wants.
      return;
    } catch (e, st) {
      // Same distinction Home makes: a request that never left the device is
      // not the title failing to load. A rate limit is a third thing again —
      // it passes on its own, and saying how long is the whole difference
      // between waiting and hunting a fault.
      final limited = aniListRateLimitOf(e);
      final offline = limited == null && await isOfflineErrorConfirmed(e);
      if (isClosed) return; // that await can outlive the screen too
      _log(
        'load failed offline=$offline limited=${limited?.seconds} '
        '${sw.elapsedMilliseconds}ms: $e',
        level: 'E',
      );
      ErrorReporting.logError(e, st);
      final reason = limited != null
          ? 'rate_limited:${limited.seconds}'
          : (offline ? 'offline' : 'load_failed');
      if (state.showingOfflineCache) {
        // The snapshot stays readable; the banner + reason say it is stale.
        emit(state.copyWith(error: reason, episodesLoading: false));
        return;
      }
      // A partial paint displaced the snapshot, then the fetch failed:
      // the snapshot is still the best page we have — put it back.
      if (_restoreSnapshot(reason)) return;
      emit(state.copyWith(
        status: DetailStatus.error,
        error: reason,
        episodesLoading: false,
      ));
    }
  }

  /// Re-fetch. Drops the source's HTTP cache first so the re-fetch is genuinely
  /// fresh (new chapters show now instead of after the 10-min cache expires),
  /// then reloads detail+chapters for the current category. Keeps the current
  /// content on screen while refreshing — no skeleton flash — and a failed
  /// refresh leaves the page as-is rather than wiping it.
  ///
  /// Everything [_enrich] produced lives only on the in-memory detail, so a
  /// bare re-emit throws it away: the ids it resolved and the per-episode
  /// metadata. Ids are carried across; enrichment is re-run with `force`
  /// because its usual guard (Cast/Relations already present) would otherwise
  /// skip it. A match change makes that mandatory — the episode list is new,
  /// so its per-episode metadata has to be fetched again.
  Future<void> refresh({bool dropCache = true}) async {
    if (isClosed) return;
    final fetchIdentity = _offline.gate.identity;
    final fetchAdultAllowed = _offline.gate.allows(adult: true);
    _contentIdentity = fetchIdentity;
    _contentAdultAllowed = fetchAdultAllowed;
    _hiddenAdultAllowed = false;
    _gateHidden = false;
    final revision = _latestCategory.next();
    bool stale() => isClosed || !_latestCategory.isCurrent(revision);
    final sw = Stopwatch()..start();
    _log('refresh start dropCache=$dropCache url=$_url');
    // Pull-to-refresh wants genuinely fresh data, so it drops the cache. A
    // SOURCE CHANGE does not: the source being switched to was never in that
    // cache, and clearing it throws away every other source's responses too,
    // making the switch (and everything after it) slower for no gain.
    if (dropCache) await _repo.clearHttpCache();
    if (stale()) return;
    final previous = state.detail;
    try {
      final fresh = await _fetchDetail(
        category: state.category,
        // Same early paint load() gets. It matters more here: without it the
        // PREVIOUS source's episodes sit on screen, looking like this
        // source's, until the new list lands.
        onPartial: (partial) {
          if (stale() || state.status != DetailStatus.success) return;
          _log(
            'refresh partial title="${partial.title}" eps=${partial.episodes.length} '
            '${sw.elapsedMilliseconds}ms',
          );
          _paintPartial(
            partial.copyWith(
              malId: partial.malId ?? previous?.malId,
              tmdbId: partial.tmdbId ?? previous?.tmdbId,
            ),
            episodesLoading: !_zmVideoDetail,
          );
        },
      );
      if (stale()) return;
      // Same novel-latch fallback as load() — a swallowed fetch failure
      // surfaces as an empty detail, not an exception.
      final latched = fresh.title.isEmpty ? NovelCloudflare.pendingUrl : null;
      if (latched != null) {
        _log('refresh cloudflare latched ${sw.elapsedMilliseconds}ms', level: 'W');
        if (_restoreSnapshot('load_failed')) return;
        emit(state.copyWith(cloudflareUrl: CloudflareUrl(latched), episodesLoading: false));
        return;
      }
      NovelCloudflare.clear();
      if (_landingBlocked(
        fresh,
        fetchIdentity: fetchIdentity,
        fetchAdultAllowed: fetchAdultAllowed,
      )) {
        _emitGateHidden();
        return;
      }
      final merged = fresh.copyWith(
        malId: fresh.malId ?? previous?.malId,
        tmdbId: fresh.tmdbId ?? previous?.tmdbId,
        episodes: carryEpisodeDisplayMeta(
          previous?.episodes,
          fresh.episodes,
        ),
      );
      _log(
        'refresh success title="${merged.title}" eps=${merged.episodes.length} '
        '${sw.elapsedMilliseconds}ms',
      );
      _cacheIdentity = null;
      _lastSnapshot = null;
      _lastSnapshotIdentity = null;
      _partialPaint = false;
      _partialIdentity = null;
      _contentFetchedAt = _offline.clockNow();
      emit(
        state.copyWith(
          status: DetailStatus.success,
          detail: merged,
          clearCloudflareUrl: true,
          episodesLoading: false,
          clearOfflineSavedAt: true,
          clearError: true,
        ),
      );
      _persist(merged);
      _enrich(merged, force: true);
    } on CloudflareRequiredException catch (e) {
      if (stale()) return;
      _log('refresh cloudflare required ${e.url} ${sw.elapsedMilliseconds}ms', level: 'W');
      if (_restoreSnapshot('load_failed')) return;
      emit(state.copyWith(cloudflareUrl: CloudflareUrl(e.url), episodesLoading: false));
    } catch (e, st) {
      _log('refresh failed ${sw.elapsedMilliseconds}ms: $e', level: 'E');
      ErrorReporting.logError(e, st);
      // Keep what's on screen — a failed pull shouldn't blank the page. The
      // skeleton must still come down though: onPartial may have armed it,
      // and nothing else would ever turn it off.
      if (stale()) return;
      if (state.status != DetailStatus.error) {
        // Partial paint displaced the snapshot, then the refresh failed:
        // restore the snapshot rather than leaving partial data labelled
        // fresh. A refresh from a fresh page has no snapshot to restore
        // and keeps what's on screen, as before.
        if (_restoreSnapshot('load_failed')) return;
        emit(state.copyWith(episodesLoading: false));
        return;
      }
      // Retrying from the failure banner: re-derive why it failed, or the
      // banner keeps a countdown that expired minutes ago and a reason that
      // may no longer be the reason.
      final limited = aniListRateLimitOf(e);
      final offline = limited == null && await isOfflineErrorConfirmed(e);
      if (stale()) return;
      final reason = limited != null
          ? 'rate_limited:${limited.seconds}'
          : (offline ? 'offline' : 'load_failed');
      final snapshot = await _offline.read(
        sourceId: _cacheSourceId,
        url: _url,
        category: state.category,
      );
      if (stale()) return;
      if (snapshot != null && _showSnapshot(snapshot, error: reason)) {
        return;
      }
      emit(state.copyWith(error: reason, episodesLoading: false));
    }
  }

  /// Fetch Cast + Relations in the background (AniList for anime, TMDB for
  /// movie/TV) and merge into state. Best-effort — failures leave the tabs in
  /// their empty state. Runs once per title; Sub/Dub switches keep the result.
  /// [force] re-runs enrichment for a detail that has already been enriched
  /// once. Only [refresh] sets it, after a match change swaps the episode list
  /// out from under the metadata fetched for the previous one.
  /// In flight, so the post-fetch call joins the early one instead of starting
  /// a second. Without it both would run: the guard below only sees a FINISHED
  /// enrichment, and the early one is usually still going when the source
  /// match lands.
  Future<void>? _enriching;

  /// Episode list identity the in-flight [_enriching] started against. When
  /// the source list replaces the catalogue partial under that run, joining
  /// alone would drop AniZip titles (apply checks list identity). After the
  /// join we re-enrich whatever is on screen if it is a different list.
  List<Episode>? _enrichingForEpisodes;

  Future<void> _enrich(MediaDetail detail, {bool force = false}) async {
    if (!force && (state.cast.isNotEmpty || state.relations.isNotEmpty)) {
      await _enrichEpisodesOnly(detail);
      return;
    }
    if (!force && _enriching != null) {
      await _enriching;
      final current = state.detail;
      if (current != null &&
          !identical(current.episodes, _enrichingForEpisodes)) {
        await _enrichEpisodesOnly(current);
      }
      return;
    }
    _enrichingForEpisodes = detail.episodes;
    final run = _enrichOnce(detail, force: force);
    _enriching = run;
    try {
      await run;
    } finally {
      if (identical(_enriching, run)) _enriching = null;
    }
  }

  /// AniZip / TMDB season names for the episode list currently on screen.
  Future<void> _enrichEpisodesOnly(MediaDetail detail) async {
    if (detail.episodes.isEmpty) return;
    try {
      final enriched = await sl<EpisodeMetadataService>().enrich(
        episodes: detail.episodes,
        type: detail.type,
        malId: detail.malId,
        tmdbId: detail.tmdbId,
        tmdbIsTv: detail.tmdbIsTv,
      );
      if (isClosed) return;
      final onScreen = state.detail?.episodes;
      if (!identical(enriched, detail.episodes) &&
          onScreen != null &&
          identical(onScreen, detail.episodes)) {
        _patchDetail((cur) => cur.copyWith(episodes: enriched));
      }
    } catch (_) {/* keep episodes as-is */}
  }

  Future<void> _enrichOnce(MediaDetail detail, {required bool force}) async {
    emit(state.copyWith(extrasLoading: true));
    try {
      await _enrichInner(detail, force: force);
    } finally {
      if (!isClosed) emit(state.copyWith(extrasLoading: false));
    }
  }

  /// Applies one enrichment result to whatever detail is on screen RIGHT NOW.
  ///
  /// Enrichment holds its own copy of the detail it started from, and that
  /// copy goes stale: it runs alongside the source match, which replaces the
  /// catalogue's episode list with the source's. Emitting the captured copy
  /// would put the catalogue's episodes back — the list would fill in and then
  /// visibly revert. So each result is applied to `state.detail` instead.
  void _patchDetail(MediaDetail Function(MediaDetail) apply) {
    if (_gateHidden) return;
    final current = state.detail;
    if (current == null) return;
    final patched = apply(current);
    emit(state.copyWith(detail: patched));
    // Enrichment-resolved ids belong in the offline snapshot too, so a
    // later offline open keeps tracker identity. Never over a cached
    // page: that would freshen its stamp with stale content.
    if (!state.showingOfflineCache) _persist(patched);
  }

  Future<void> _enrichInner(MediaDetail detail, {bool force = false}) async {
    final sw = Stopwatch()..start();
    _log(
      'enrich start title="${detail.title}" type=${detail.type} '
      'malId=${detail.malId} tmdbId=${detail.tmdbId} eps=${detail.episodes.length}',
    );
    var d = detail;

    // TMDB fallback: an id-less movie/series (e.g. some CloudStream sources)
    // can't track on Simkl and can't be id-enriched. Resolve a TMDB id from
    // title (+ year) so it gains BOTH — then re-emit the detail so the player
    // scrobbles by the resolved id.
    //
    // Gated to `== movie` explicitly, NOT `!= anime` — this is a TMDB (video
    // metadata) lookup, and `!= anime` silently let manga/novel through once
    // Task 1 added those to ProviderType. Manga often shares its anime
    // adaptation's title, so that resolved a real TMDB id and displayed the
    // ANIME's Cast/Relations on the manga's own detail page.
    if (d.malId == null &&
        d.tmdbId == null &&
        (d.imdbId == null || d.imdbId!.isEmpty) &&
        d.type == ProviderType.movie) {
      try {
        final id = await sl<MetadataEnrichment>().resolveTmdbId(
          d.title,
          d.year,
          d.tmdbIsTv,
        );
        if (isClosed) return;
        if (id != null) {
          d = d.copyWith(tmdbId: TmdbId(id));
          _patchDetail((cur) => cur.copyWith(tmdbId: TmdbId(id)));
        }
      } catch (_) {/* keep going with what we have */}
    }

    // Id-less anime (Aniyomi, most CloudStream): resolve the MAL id from title
    // via AniList and store it, so the player, scrobbler AND the filler-episode
    // lookup all key off a real id instead of nothing.
    if (d.malId == null && d.type == ProviderType.anime) {
      try {
        final resolved = await sl<MetadataEnrichment>().resolveMalId(d);
        if (isClosed) return;
        if (resolved != null) {
          d = d.copyWith(malId: MalId(resolved));
          _patchDetail((cur) => cur.copyWith(malId: MalId(resolved)));
        }
      } catch (_) {/* keep going without it */}
    }

    // A movie-typed title from an anime-capable (mixed) source might actually be
    // anime the plugin tagged as TvSeries/Movie. Promote it — and route it to
    // the anime trackers — ONLY on a strict AniList match (exact title + year).
    // Gated to anime-capable sources so real movie catalogs never hit AniList.
    if (d.malId == null && d.type == ProviderType.movie) {
      final promotion = sl<MetadataEnrichment>().promoteMovieToAnimeMalId(d);
      _animePromotion = promotion; // Play awaits this same future
      try {
        final mal = await promotion;
        if (isClosed) return;
        if (mal != null) {
          d = d.copyWith(malId: MalId(mal), type: ProviderType.anime);
          _patchDetail(
            (cur) => cur.copyWith(malId: MalId(mal), type: ProviderType.anime),
          );
        }
      } catch (_) {/* stays a movie */}
    }

    // Cast and Relations need none of the episode data below, so they start
    // NOW and run beside it instead of waiting for it. Each result is shown
    // the moment it lands (see _fetchExtras).
    //
    // Cast the source already carries (CloudStream actors/recommendations)
    // is painted straight away; the richer AniList/TMDB answer replaces it
    // when it arrives.
    if (!force &&
        !_gateHidden &&
        state.cast.isEmpty &&
        state.relations.isEmpty &&
        (detail.castMembers.isNotEmpty || detail.relations.isNotEmpty)) {
      emit(
        state.copyWith(cast: detail.castMembers, relations: detail.relations),
      );
    }
    final wantsExtras = d.malId != null ||
        d.tmdbId != null ||
        d.type == ProviderType.anime ||
        d.type == ProviderType.manga ||
        d.type == ProviderType.novel;
    final Future<bool>? extrasRun = wantsExtras ? _fetchExtras(d) : null;
    // The age tag and IMDb score: ids only, no episode data, so they start now
    // too. Movies and series only; reading titles have neither.
    if (_wantsBadges(d)) {
      unawaited(_fetchBadges(d));
    }

    // Fill in per-episode descriptions (AniZip for anime, TMDB season for a
    // movie-source TV series). Best-effort — a miss leaves the row on its date.
    if (d.episodes.isNotEmpty) {
      try {
        final enriched = await sl<EpisodeMetadataService>().enrich(
          episodes: d.episodes,
          type: d.type,
          malId: d.malId,
          tmdbId: d.tmdbId,
          tmdbIsTv: d.tmdbIsTv,
        );
        if (isClosed) return;
        // Episode descriptions are the one result tied to a SPECIFIC list.
        // If the source has since replaced it, these belong to the old one —
        // drop them rather than reinstating the list they came from.
        final onScreen = state.detail?.episodes;
        if (!identical(enriched, d.episodes) &&
            onScreen != null &&
            identical(onScreen, d.episodes)) {
          d = d.copyWith(episodes: enriched);
          _patchDetail((cur) => cur.copyWith(episodes: enriched));
        }
      } catch (_) {/* keep episodes as-is */}
    }

    // Prefer id-based enrichment (AniList/TMDB) — it's richer: actor photos,
    // more entries, properly-linked relations. Id-less anime (Aniyomi, most
    // CloudStream) also go through fetch(), which resolves extras by title.
    // Manga/novel join the id-less title-search path. They resolve no id at
    // all above (the TMDB step is movie-only, the MAL step anime-only), so
    // without them named here the gate was false three ways and Cast/Relations
    // never loaded for a reading title.
    //
    // Started earlier (extrasRun), so this only has to wait for what is left.
    if (extrasRun != null && await extrasRun) return;
    // Fall back to Cast/Relations the source supplied directly (e.g.
    // CloudStream's actors/recommendations) — so the tabs fill even without ids.
    if (isClosed || _gateHidden) return;
    if (detail.castMembers.isNotEmpty || detail.relations.isNotEmpty) {
      emit(
        state.copyWith(cast: detail.castMembers, relations: detail.relations),
      );
    }
    _log('enrich done ${sw.elapsedMilliseconds}ms');
  }

  /// Fetches Cast + Relations and shows them as soon as they arrive.
  ///
  /// Returns true when it had something to show, so the caller knows not to
  /// fall back to source-supplied extras. Never throws.
  Future<bool> _fetchExtras(MediaDetail d) async {
    try {
      final extras = await sl<MetadataEnrichment>().fetch(d);
      if (isClosed || _gateHidden) return false;
      if (extras.cast.isEmpty && extras.relations.isEmpty) return false;
      emit(state.copyWith(cast: extras.cast, relations: extras.relations));
      // After the tab has something to show, not before: the walk costs a
      // request per hop and nobody is waiting on it.
      unawaited(_loadSeasons(d));
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _extrasRetried = false;

  /// One more try at the cast and relations, for when the first one came back
  /// empty (the services refuse or time out now and then). Asked for by the
  /// Overview once it has finished loading with nothing to show; does nothing
  /// if it has already tried again, or there is now something on screen.
  Future<void> retryExtras() async {
    final d = state.detail;
    if (_extrasRetried ||
        isClosed ||
        d == null ||
        state.cast.isNotEmpty ||
        state.relations.isNotEmpty) {
      return;
    }
    final wantsExtras =
        d.malId != null ||
        d.tmdbId != null ||
        d.type == ProviderType.anime ||
        d.type == ProviderType.manga ||
        d.type == ProviderType.novel;
    if (!wantsExtras) return;
    _extrasRetried = true;
    emit(state.copyWith(extrasLoading: true));
    try {
      await _fetchExtras(d);
    } finally {
      if (!isClosed) emit(state.copyWith(extrasLoading: false));
    }
  }

  /// Whether there is anything to look up for the year/tag/credits row: movies,
  /// series and anime with an id to ask by. Reading titles have none of it.
  bool _wantsBadges(MediaDetail d) =>
      d.type != ProviderType.manga &&
      d.type != ProviderType.novel &&
      (d.tmdbId != null ||
          d.imdbId != null ||
          (d.type == ProviderType.anime && d.malId != null));

  /// Looks up the age tag, IMDb score and credits and shows them when they
  /// arrive. Capped at a few seconds so a slow service never holds the page.
  Future<void> _fetchBadges(MediaDetail d) async {
    TitleBadges? found;
    try {
      found = await sl<MetadataEnrichment>().badges(d).timeout(
        const Duration(seconds: 3),
      );
    } catch (_) {
      // Nothing to show is fine.
    }
    if (isClosed || _gateHidden) return;
    if (found == null || found.isEmpty) return;
    emit(state.copyWith(badges: found));
  }

  /// Walks the franchise so the Relations tab can show its seasons in order.
  ///
  /// Deliberately after Cast/Relations have already painted: each hop is a
  /// request, and nothing on screen is waiting for the answer. A miss is an
  /// empty list, which simply means no Seasons section.
  Future<void> _loadSeasons(MediaDetail d) async {
    try {
      final seasons = await sl<MetadataEnrichment>().seasons(d);
      if (isClosed || seasons.isEmpty) return;
      // The detail may have moved on while the walk was in flight.
      if (state.detail?.url != d.url) return;
      emit(state.copyWith(seasons: seasons));
    } catch (e) {
      _log('seasons failed: $e', level: 'W');
    }
  }

  bool _switchingCategory = false;
  final _latestCategory = LatestOnly();

  /// Keep the current list usable until the other version is ready.
  Future<bool> setCategory(String cat) async {
    if (isClosed ||
        _switchingCategory ||
        state.status != DetailStatus.success ||
        state.episodesLoading ||
        cat == state.category) {
      return true;
    }
    _switchingCategory = true;
    final fetchIdentity = _offline.gate.identity;
    final fetchAdultAllowed = _offline.gate.allows(adult: true);
    _contentAdultAllowed = fetchAdultAllowed;
    _hiddenAdultAllowed = false;
    _gateHidden = false;
    final revision = _latestCategory.next();
    bool stale() => isClosed || !_latestCategory.isCurrent(revision);
    try {
      final detail = await _fetchDetail(category: cat);
      if (stale()) return true;
      // Landing re-gate, same as load(): identity flip or adult gate
      // closing mid-fetch blocks even when nothing was painted/hidden.
      _contentIdentity = fetchIdentity;
      if (_landingBlocked(
        detail,
        fetchIdentity: fetchIdentity,
        fetchAdultAllowed: fetchAdultAllowed,
      )) {
        _emitGateHidden();
        return true;
      }
      await _prefs.setCategory(_prefsSourceId, ShowUrl(_url), cat);
      if (stale()) return true;
      // The prefs write awaited too: a gate flip inside that window
      // (identity, Kids, NSFW, incognito) must not let the emit below
      // paint the landing detail under the new gate. Re-check the
      // landing wall immediately before emitting, exactly as after
      // the fetch.
      if (_landingBlocked(
        detail,
        fetchIdentity: fetchIdentity,
        fetchAdultAllowed: fetchAdultAllowed,
      )) {
        _emitGateHidden();
        return true;
      }
      _cacheIdentity = null;
      _lastSnapshot = null;
      _lastSnapshotIdentity = null;
      _partialPaint = false;
      _partialIdentity = null;
      // Landing may have adopted a resolved identity (fetch started
      // before the profile loaded); keep it for the persist below.
      final effectiveIdentity = _contentIdentity ?? fetchIdentity;
      _contentFetchedAt = _offline.clockNow();
      emit(state.copyWith(
        category: cat,
        detail: detail,
        selectedSeason: 1,
        clearOfflineSavedAt: true,
        clearError: true,
      ));
      await _offline.write(
        detail: detail,
        keySourceId: _cacheSourceId,
        keyUrl: _url,
        category: cat,
        selectedSeason: 1,
        seedAdult: _seedAdult,
        progress: state.cachedProgress,
        savedAt: _contentFetchedAt,
        expectedIdentity: effectiveIdentity,
      );
      return true;
    } catch (e, st) {
      if (stale()) return true;
      _log('episode version switch failed: $e', level: 'W');
      ErrorReporting.logError(e, st);
      // The other version may already be on disk from an earlier visit:
      // switching sub/dub offline shows that snapshot instead of failing.
      final snapshot = await _offline.read(
        sourceId: _cacheSourceId,
        url: _url,
        category: cat,
      );
      if (stale()) return true;
      if (snapshot != null && _showSnapshot(snapshot, error: 'offline')) {
        await _prefs.setCategory(_prefsSourceId, ShowUrl(_url), cat);
        // Same window on the snapshot path: if the gate flipped
        // during the prefs write, the live re-gate hides the snapshot
        // instead of leaving it painted under the new identity/gate.
        if (!stale()) _regateOffline();
        return true;
      }
      return false;
    } finally {
      _switchingCategory = false;
    }
  }

  void selectSeason(int s) {
    s = clampDetailOfflineSeason(s);
    if (s == state.selectedSeason) return;
    emit(state.copyWith(selectedSeason: s));
    final detail = state.detail;
    if (detail == null) return;
    if (state.showingOfflineCache) {
      _offline.updateProgress(
        sourceId: _cacheSourceId,
        url: _url,
        category: state.category,
        selectedSeason: s,
      );
    } else {
      _persist(detail);
    }
  }

  void toggleDesc() => emit(state.copyWith(descExpanded: !state.descExpanded));
}

// ─────────────────────────────────────────────────────────────────────────────
// Pure helpers — moved off the screen state. Stateless, so they live as
// top-level functions for both the cubit and the view to share.
// ─────────────────────────────────────────────────────────────────────────────

String statusLabel(MediaStatus status) {
  switch (status) {
    case MediaStatus.ongoing:
      return 'Ongoing';
    case MediaStatus.completed:
      return 'Completed';
    case MediaStatus.hiatus:
      return 'Hiatus';
    case MediaStatus.cancelled:
      return 'Cancelled';
    case MediaStatus.unknown:
      return '';
  }
}

/// Parse the season number from the start of an episode title.
/// Returns null if no such prefix exists.
/// E.g. "S1 E3 - Attack" gives 1; "Episode 5" gives null.
int? parseSeason(String title) {
  final m = RegExp(r'^S(\d+)').firstMatch(title.trim());
  if (m == null) return null;
  return int.tryParse(m.group(1)!);
}

/// The season an episode belongs to: the source-reported field when present
/// (CloudStream sets it per episode), else parsed from the title's `S<n>`
/// prefix. Sources that report neither are treated as single-season.
int? seasonOf(Episode ep) => ep.season ?? parseSeason(ep.title);

/// Derive the set of seasons present in the episode list.
///
/// An episode that reports no season counts as season 1 — the same `?? 1` the
/// download sheet and the player's episode panel already apply. Skipping it
/// was fine while a list was all-or-nothing, and wrong once the two got mixed:
/// a TMDB series merges the source's rows (only CloudStream reports a season)
/// with the catalogue's tail rows (always seasoned), so the set came back
/// {2, 3} and season 1 — every episode that could actually be played — wasn't
/// in the picker at all.
///
/// A list where nothing reports a season now gives {1} rather than {}. Every
/// caller reads it the same way: they all ask whether there is MORE than one.
Set<int> seasonsOf(List<Episode> eps) {
  final result = <int>{};
  for (final ep in eps) {
    result.add(seasonOf(ep) ?? 1);
  }
  return result;
}

/// The episodes in [season], counting a missing season as 1 — see [seasonsOf].
///
/// Shared by the phone and TV episode lists. They each had their own copy of
/// this line and both were missing the `?? 1`, which is how a season-less
/// episode ended up in no season at all instead of the first one.
List<Episode> episodesInSeason(List<Episode> eps, int season) => [
  for (final e in eps)
    if ((seasonOf(e) ?? 1) == season) e,
];

/// Whether this anime offers both episode versions.
bool showSubDubFor(MediaDetail detail) =>
    detail.type == ProviderType.anime &&
    (detail.subCount ?? 0) > 0 &&
    (detail.dubCount ?? 0) > 0;
