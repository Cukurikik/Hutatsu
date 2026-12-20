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
import '../../../core/metadata/detail_metadata_merge.dart';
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
import '../detail_media_gallery.dart';

enum DetailStatus { loading, success, error }

/// Why a detail load failed, as a sealed reason: a load either failed with
/// a code the screen localises (`offline`, `rate_limited:<s>`,
/// `load_failed`) or it is blocked by a Cloudflare challenge that needs the
/// visible WebView solve — never both, and never neither. The old flat
/// state carried `error` and `cloudflareUrl` side by side, so "failed with
/// no reason" and "both reasons at once" were representable and every
/// reader had to know which field won.
sealed class DetailFailureReason extends Equatable {
  const DetailFailureReason();
}

/// The fetch failed; [code] is the localisation key the screen maps to a
/// message, exactly as the old `DetailState.error` string was.
final class DetailLoadFailure extends DetailFailureReason {
  const DetailLoadFailure(this.code);

  final String code;

  @override
  List<Object?> get props => [code];
}

/// The source (Mihon/Aniyomi) threw [CloudflareRequiredException], or a
/// novel plugin's swallowed fetch failure was picked up from
/// [NovelCloudflare]'s latch — [url] is the page to open in the visible
/// WebView solve. Mirrors the old `DetailState.cloudflareUrl`.
final class DetailCloudflareFailure extends DetailFailureReason {
  const DetailCloudflareFailure(this.url);

  final CloudflareUrl url;

  @override
  List<Object?> get props => [url];
}

/// Everything a landed detail brings with it: the detail itself plus the
/// enrichment that arrives around it. Kept as one snapshot so a phase that
/// retains the last good content (a reload, a failed refresh) retains all
/// of it or none of it — the old flat state could hold cast for a detail
/// that was no longer there, or badges with no detail at all.
final class DetailContentData extends Equatable {
  const DetailContentData({
    required this.detail,
    this.cast = const [],
    this.relations = const [],
    this.seasons = const [],
    this.badges,
    this.episodesLoading = false,
    this.extrasLoading = false,
    this.offlineSavedAt,
    this.cachedProgress,
    this.loadError,
  });

  final MediaDetail detail;

  /// Cast + related titles, fetched async from a metadata API after the
  /// detail loads (AniList for anime, TMDB for movie/TV). Empty until
  /// resolved.
  final List<CastMember> cast;
  final List<MediaRelation> relations;

  /// The franchise's seasons in order, when it has more than one. Empty for
  /// the great majority of titles, which is what tells the Relations tab to
  /// draw no Seasons section at all. See [SeasonChain].
  final List<SeasonEntry> seasons;

  /// The age tag and IMDb score for the Overview's top row. Null until
  /// found, and for titles that have neither.
  final TitleBadges? badges;

  /// True between the metadata landing and the episode list arriving. The
  /// screen is fully usable in that window — only the episode list is still
  /// coming — so Play/Download keep their normal look and the Episodes tab
  /// shows a skeleton instead of "no episodes".
  final bool episodesLoading;

  /// True while Cast/Relations enrichment is in flight.
  final bool extrasLoading;

  /// Non-null only while this is the persisted offline snapshot.
  final DateTime? offlineSavedAt;

  /// Tracker progress as last known (offline snapshot, then online).
  final int? cachedProgress;

  /// Failure code when fresh load failed over a shown snapshot.
  final String? loadError;

  DetailContentData copyWith({
    MediaDetail? detail,
    List<CastMember>? cast,
    List<MediaRelation>? relations,
    List<SeasonEntry>? seasons,
    TitleBadges? badges,
    bool? episodesLoading,
    bool? extrasLoading,
    DateTime? offlineSavedAt,
    bool clearOfflineSavedAt = false,
    int? cachedProgress,
    bool clearCachedProgress = false,
    String? loadError,
    bool clearLoadError = false,
    bool clearBadges = false,
  }) => DetailContentData(
    detail: detail ?? this.detail,
    cast: cast ?? this.cast,
    relations: relations ?? this.relations,
    seasons: seasons ?? this.seasons,
    badges: clearBadges ? null : (badges ?? this.badges),
    episodesLoading: episodesLoading ?? this.episodesLoading,
    extrasLoading: extrasLoading ?? this.extrasLoading,
    offlineSavedAt:
        clearOfflineSavedAt ? null : (offlineSavedAt ?? this.offlineSavedAt),
    cachedProgress:
        clearCachedProgress ? null : (cachedProgress ?? this.cachedProgress),
    loadError: clearLoadError ? null : (loadError ?? this.loadError),
  );

  @override
  List<Object?> get props => [
    detail,
    cast,
    relations,
    seasons,
    badges,
    episodesLoading,
    // The old flat state's props omitted this, so an extrasLoading-only
    // emit compared equal and was dropped — the Overview's loading row
    // could never turn on by itself. It is part of the value now.
    extrasLoading,
    offlineSavedAt,
    cachedProgress,
    loadError,
  ];
}

/// Immutable view-state for the Detail screen, as a sealed phase hierarchy:
/// the old single class combined a `status` enum with a nullable detail, a
/// nullable error and a nullable Cloudflare URL, so "success with no
/// detail", "error with content and no reason" and "loading with an error"
/// were all representable and every reader re-derived the phase from field
/// combinations. Now the phase is the type, each phase carries only its
/// own data, and readers switch exhaustively.
///
/// The fields on the base are the ones that genuinely span phases: the
/// sub/dub [category] a (re)load must fetch, and the season/description
/// choices the fallback body of a failed load still lets the user change.
/// The scroll-driven app-bar title fade is pure UI state and stays
/// widget-level, as before.
sealed class DetailState extends Equatable {
  const DetailState({
    required this.category,
    required this.selectedSeason,
    required this.descExpanded,
  });

  /// 'sub' | 'dub'. Drives the Sub/Dub toggle and the player `category`.
  final String category;
  final int selectedSeason;
  final bool descExpanded;

  /// The content snapshot this phase holds: the live content in
  /// [DetailContentState], the retained last-good content in
  /// [DetailLoadingState] / [DetailFailureState] (null when nothing has
  /// landed yet).
  DetailContentData? get snapshot;

  /// The detail on screen or retained from the last good load. Readers that
  /// must classify the title in every phase (Kids gate, download actions)
  /// use this; phase-specific readers switch on the type instead.
  MediaDetail? get detail => snapshot?.detail;
  List<CastMember> get cast => snapshot?.cast ?? const [];
  List<MediaRelation> get relations => snapshot?.relations ?? const [];
  List<SeasonEntry> get seasons => snapshot?.seasons ?? const [];
  TitleBadges? get badges => snapshot?.badges;
  bool get episodesLoading => snapshot?.episodesLoading ?? false;
  DateTime? get offlineSavedAt => snapshot?.offlineSavedAt;
  int? get cachedProgress => snapshot?.cachedProgress;
  bool get showingOfflineCache => offlineSavedAt != null;
  DetailStatus get status => switch (this) {
    DetailLoadingState() => DetailStatus.loading,
    DetailContentState() => DetailStatus.success,
    DetailFailureState() => DetailStatus.error,
  };
  bool get extrasLoading => snapshot?.extrasLoading ?? false;

  /// The Cloudflare solve URL when this phase is blocked by a challenge:
  /// a failed load, or content whose refresh hit the challenge (the phone
  /// shows the solve view over the retained page; TV keeps the page).
  CloudflareUrl? get cloudflareUrl => switch (this) {
    DetailContentState(:final cloudflareUrl) => cloudflareUrl,
    DetailFailureState(reason: DetailCloudflareFailure(:final url)) => url,
    _ => null,
  };

  /// The failure code to localise, when this phase is a coded failure.
  String? get error => switch (this) {
    DetailFailureState(reason: DetailLoadFailure(:final code)) => code,
    _ => snapshot?.loadError,
  };

  /// The same phase, holding [snapshot] instead. Enrichment lands in
  /// whatever phase the screen has moved to meanwhile; it must never
  /// resurrect a phase the user already left.
  DetailState withSnapshot(DetailContentData snapshot) => switch (this) {
    DetailLoadingState() => DetailLoadingState(
      category: category,
      selectedSeason: selectedSeason,
      descExpanded: descExpanded,
      retained: snapshot,
    ),
    DetailFailureState(:final reason) => DetailFailureState(
      category: category,
      selectedSeason: selectedSeason,
      descExpanded: descExpanded,
      reason: reason,
      retained: snapshot,
    ),
    DetailContentState(:final cloudflareUrl) => DetailContentState(
      category: category,
      selectedSeason: selectedSeason,
      descExpanded: descExpanded,
      data: snapshot,
      cloudflareUrl: cloudflareUrl,
    ),
  };

  /// The same phase with the cross-phase choices updated.
  DetailState withCommon({
    String? category,
    int? selectedSeason,
    bool? descExpanded,
  }) {
    final cat = category ?? this.category;
    final season = selectedSeason ?? this.selectedSeason;
    final desc = descExpanded ?? this.descExpanded;
    return switch (this) {
      DetailLoadingState(:final retained) => DetailLoadingState(
        category: cat,
        selectedSeason: season,
        descExpanded: desc,
        retained: retained,
      ),
      DetailFailureState(:final reason, :final retained) => DetailFailureState(
        category: cat,
        selectedSeason: season,
        descExpanded: desc,
        reason: reason,
        retained: retained,
      ),
      DetailContentState(:final data, :final cloudflareUrl) =>
        DetailContentState(
          category: cat,
          selectedSeason: season,
          descExpanded: desc,
          data: data,
          cloudflareUrl: cloudflareUrl,
        ),
    };
  }
}

/// A load is in flight and nothing new has landed. [retained] is the last
/// good content when this is a reload (retry after a failure, a re-open):
/// the screens show the loader, but the Kids gate still classifies from
/// the retained detail and a partial keeps its enrichment.
final class DetailLoadingState extends DetailState {
  const DetailLoadingState({
    super.category = 'sub',
    super.selectedSeason = 1,
    super.descExpanded = false,
    this.retained,
  });

  final DetailContentData? retained;

  @override
  DetailContentData? get snapshot => retained;

  @override
  List<Object?> get props => [category, selectedSeason, descExpanded, retained];
}

/// The load failed. [reason] says why — exactly one reason, by type.
/// [retained] keeps the last good content when a partial had already
/// landed, so the fallback body and Kids gate keep working from it.
final class DetailFailureState extends DetailState {
  const DetailFailureState({
    super.category = 'sub',
    super.selectedSeason = 1,
    super.descExpanded = false,
    required this.reason,
    this.retained,
  });

  final DetailFailureReason reason;
  final DetailContentData? retained;

  @override
  DetailContentData? get snapshot => retained;

  @override
  List<Object?> get props => [
    category,
    selectedSeason,
    descExpanded,
    reason,
    retained,
  ];
}

/// Content is on screen. [data.detail] is non-null by construction — the
/// old "success but detail == null" combination cannot be built.
/// [cloudflareUrl] is set only when a refresh of this content hit a
/// Cloudflare challenge: the content stays, the phone overlays the solve
/// view, and a successful refresh clears it.
final class DetailContentState extends DetailState {
  const DetailContentState({
    super.category = 'sub',
    super.selectedSeason = 1,
    super.descExpanded = false,
    required this.data,
    this.cloudflareUrl,
  });

  final DetailContentData data;

  @override
  final CloudflareUrl? cloudflareUrl;

  @override
  DetailContentData get snapshot => data;

  @override
  MediaDetail get detail => data.detail;

  @override
  List<Object?> get props => [
    category,
    selectedSeason,
    descExpanded,
    data,
    cloudflareUrl,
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
    bool seedIsAdult = false,
    bool? seedAdult,
    DetailOfflineCache? offlineCache,
    this.prefer,
    int initialSeason = 1,
    String? initialCategory,
  }) : _repo = repo,
       _offline = offlineCache ?? DetailOfflineCache(),
       _seedAdult = seedAdult ?? seedIsAdult,
       _seedIsAdult = seedAdult ?? seedIsAdult,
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
        DetailLoadingState(
          // A cross-device handoff restore wins over the
          // remembered per-title choice: the viewer explicitly
          // accepted continuing exactly where the other device
          // left off.
           category:
               initialCategory ??
               (prefs ?? sl<TitlePrefsStore>()).category(SourceId(sourceId ?? ''), ShowUrl(url)) ??
               (sl.isRegistered<PlaybackPrefs>()
                   ? sl<PlaybackPrefs>().defaultCategory
                   : 'sub'),
           selectedSeason: initialSeason < 1 ? 1 : initialSeason,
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
      DetailFailureState(
        category: state.category,
        selectedSeason: state.selectedSeason,
        descExpanded: state.descExpanded,
        reason: const DetailLoadFailure('offline'),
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
      DetailContentState(
        category: snap.category,
        selectedSeason: snap.selectedSeason,
        descExpanded: state.descExpanded,
        data: DetailContentData(
          detail: snap.detail,
          cast: state.cast,
          relations: state.relations,
          seasons: state.seasons,
          badges: state.badges,
          offlineSavedAt: snap.savedAt,
          cachedProgress: snap.progress,
          loadError: error,
        ),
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

  /// Fresh load failed: keep/restore the offline snapshot with the
  /// failure code attached. True when a snapshot is on screen.
  bool _snapshotFallback(String reason) {
    if (state.showingOfflineCache) {
      final snapData = state.snapshot!;
      emit(state.withSnapshot(
        snapData.copyWith(loadError: reason, episodesLoading: false),
      ));
      return true;
    }
    return _restoreSnapshot(reason);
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
    emit(
      DetailContentState(
        category: state.category,
        selectedSeason: state.selectedSeason,
        descExpanded: state.descExpanded,
        data: (state.snapshot ?? DetailContentData(detail: partial)).copyWith(
          detail: partial,
          episodesLoading: episodesLoading,
          clearOfflineSavedAt: true,
          clearLoadError: true,
        ),
      ),
    );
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
      DetailFailureState(
        category: state.category,
        selectedSeason: state.selectedSeason,
        descExpanded: state.descExpanded,
        reason: const DetailLoadFailure('offline'),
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
    final snapData = state.snapshot;
    if (snapData != null) {
      emit(
        state.withSnapshot(
          snapData.copyWith(
            cachedProgress: progress,
            clearCachedProgress: progress == null,
          ),
        ),
      );
    }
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

  /// The tapped item's adult flag. A source detail may not carry isAdult
  /// (CloudStream never sets it) while the item that opened the page —
  /// My List, a tracker row — knows the title is adult; the extras gate
  /// must key on the same OR the UI uses, or it would query metadata the
  /// UI then hides.
  final bool _seedIsAdult;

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

  /// The loading phase for a (re)load: cross-phase choices and the last
  /// good snapshot ride along; any failure reason / Cloudflare overlay is
  /// dropped by construction.
  DetailLoadingState _loading() => DetailLoadingState(
    category: state.category,
    selectedSeason: state.selectedSeason,
    descExpanded: state.descExpanded,
    retained: state.snapshot,
  );

  /// Content data for [detail], keeping the enrichment already gathered
  /// for this title (cast/relations/seasons/badges survive a partial, a
  /// refresh and a category switch, as the old copyWith retained them).
  DetailContentData _data(MediaDetail detail, {bool? episodesLoading}) =>
      (state.snapshot ?? DetailContentData(detail: detail)).copyWith(
        detail: detail,
        episodesLoading: episodesLoading,
        clearOfflineSavedAt: true,
        clearLoadError: true,
      );

  /// The content phase holding [data]. A Cloudflare overlay on the current
  /// content survives unless [clearCloudflare] — a partial landing during
  /// a refresh must not dismiss the solve view; the refresh succeeding
  /// does.
  DetailContentState _content(
    DetailContentData data, {
    String? category,
    int? selectedSeason,
    CloudflareUrl? cloudflareUrl,
    bool clearCloudflare = false,
  }) => DetailContentState(
    category: category ?? state.category,
    selectedSeason: selectedSeason ?? state.selectedSeason,
    descExpanded: state.descExpanded,
    data: data,
    cloudflareUrl: clearCloudflare
        ? null
        : cloudflareUrl ??
              (state is DetailContentState
                  ? (state as DetailContentState).cloudflareUrl
                  : null),
  );

  /// The failure phase for [reason], retaining the last good snapshot with
  /// its episode skeleton down — a failed load must not leave it spinning.
  DetailFailureState _failure(DetailFailureReason reason) => DetailFailureState(
    category: state.category,
    selectedSeason: state.selectedSeason,
    descExpanded: state.descExpanded,
    reason: reason,
    retained: state.snapshot?.copyWith(episodesLoading: false),
  );

  /// A Cloudflare challenge landed. Content on screen stays content (with
  /// the solve overlay); anything else becomes the failure phase. This is
  /// the one place the old flat state could strand a challenge on a
  /// loading phase no screen ever showed — now it surfaces.
  DetailState _cloudflareBlocked(CloudflareUrl url) {
    final s = state;
    if (s is DetailContentState) {
      return _content(
        s.data.copyWith(episodesLoading: false),
        cloudflareUrl: url,
      );
    }
    return _failure(DetailCloudflareFailure(url));
  }

  /// Applies an enrichment update to the snapshot of whatever phase is
  /// current. No snapshot, no emit: enrichment for a title that never
  /// landed has nothing to attach to.
  void _patchSnapshot(
    DetailContentData Function(DetailContentData) update,
  ) {
    final snapshot = state.snapshot;
    if (snapshot == null || isClosed) return;
    emit(state.withSnapshot(update(snapshot)));
  }

  /// Brings the episode skeleton down without touching the phase — a
  /// failed refresh keeps the page (or the failure) exactly as it was.
  void _episodesSettled() =>
      _patchSnapshot((s) => s.copyWith(episodesLoading: false));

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
    final snapshot = await _offline.read(
      sourceId: _cacheSourceId,
      url: _url,
      category: state.category,
    );
    if (isClosed) return;
    if (snapshot != null && _showSnapshot(snapshot)) {
      _log('load offline snapshot savedAt=${snapshot.savedAt}');
    } else {
      emit(_loading());
    }
    try {
      final detail = await _fetchDetail(
        category: state.category,
        // Metadata titles paint catalogue episodes immediately; source matching
        // is deferred to Play / download / the source row on the Detail screen.
        onPartial: (partial) {
          if (isClosed ||
              (state is! DetailLoadingState && !state.showingOfflineCache)) {
            return;
          }
          _log(
            'load partial title="${partial.title}" eps=${partial.episodes.length} '
            '${sw.elapsedMilliseconds}ms',
          );
          if (!_paintPartial(_withMerge(partial),
              episodesLoading: !_zmVideoDetail)) {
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
        if (_snapshotFallback('load_failed')) return;
        emit(_failure(DetailCloudflareFailure(CloudflareUrl(latched))));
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
      emit(_content(_data(_withMerge(carried), episodesLoading: false)));
      _persist(carried);
      _enrich(carried);
    } on CloudflareRequiredException catch (e) {
      // The last emit in here without one: a catch is not covered by the
      // isClosed check in the try body, and the fetch that threw is exactly
      // the slow kind somebody backs out of.
      if (isClosed) return;
      _log('load cloudflare required ${e.url} ${sw.elapsedMilliseconds}ms', level: 'W');
      if (_snapshotFallback('load_failed')) return;
      emit(_failure(DetailCloudflareFailure(CloudflareUrl(e.url))));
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
      if (_snapshotFallback(reason)) return;
      emit(_failure(DetailLoadFailure(reason)));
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
          if (stale() || state is! DetailContentState) return;
          _log(
            'refresh partial title="${partial.title}" eps=${partial.episodes.length} '
            '${sw.elapsedMilliseconds}ms',
          );
          emit(
            _content(
              _data(
                _withMerge(partial.copyWith(
                  malId: partial.malId ?? previous?.malId,
                  tmdbId: partial.tmdbId ?? previous?.tmdbId,
                )),
                episodesLoading: !_zmVideoDetail,
              ),
            ),
          );
        },
      );
      if (stale()) return;
      // Same novel-latch fallback as load() — a swallowed fetch failure
      // surfaces as an empty detail, not an exception.
      final latched = fresh.title.isEmpty ? NovelCloudflare.pendingUrl : null;
      if (latched != null) {
        _log('refresh cloudflare latched ${sw.elapsedMilliseconds}ms', level: 'W');
        emit(_cloudflareBlocked(CloudflareUrl(latched)));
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
        _content(_data(_withMerge(merged), episodesLoading: false), clearCloudflare: true),
      );
      _persist(merged);
      _enrich(merged, force: true);
    } on CloudflareRequiredException catch (e) {
      if (stale()) return;
      _log('refresh cloudflare required ${e.url} ${sw.elapsedMilliseconds}ms', level: 'W');
      emit(_cloudflareBlocked(CloudflareUrl(e.url)));
    } catch (e, st) {
      _log('refresh failed ${sw.elapsedMilliseconds}ms: $e', level: 'E');
      ErrorReporting.logError(e, st);
      // Keep what's on screen — a failed pull shouldn't blank the page. The
      // skeleton must still come down though: onPartial may have armed it,
      // and nothing else would ever turn it off.
      if (stale()) return;
      final current = state;
      if (current is! DetailFailureState ||
          current.reason is DetailCloudflareFailure) {
        // Content (or a Cloudflare block, which the solve view already
        // explains) stays exactly as it is; only the skeleton comes down.
        _episodesSettled();
        return;
      }
      // Retrying from the failure banner: re-derive why it failed, or the
      // banner keeps a countdown that expired minutes ago and a reason that
      // may no longer be the reason.
      final limited = aniListRateLimitOf(e);
      final offline = limited == null && await isOfflineErrorConfirmed(e);
      if (stale()) return;
      emit(
        _failure(
          DetailLoadFailure(
            limited != null
                ? 'rate_limited:${limited.seconds}'
                : (offline ? 'offline' : 'load_failed'),
          ),
        ),
      );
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
    _patchSnapshot((s) => s.copyWith(extrasLoading: true));
    try {
      await _enrichInner(detail, force: force);
    } finally {
      if (!isClosed) _patchSnapshot((s) => s.copyWith(extrasLoading: false));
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
    _patchSnapshot((s) => s.copyWith(detail: apply(s.detail)));
  }

  /// [detail] with its multi-source metadata merge attached. The
  /// metadata repository attaches catalogue+extension merges itself;
  /// a source-only detail gets a single weak (extension) contribution
  /// here, credited by its sanitized source id (a raw id that does
  /// not sanitize reads as the generic "Source", never verbatim).
  /// Badges already on screen join as the lowest-priority
  /// contribution, so a refresh keeps IMDb provenance/conflicts.
  MediaDetail _withMerge(MediaDetail detail) {
    // A zm:// detail that arrives without a merge (a repository
    // path that predates it) is still catalogue data, not a weak
    // extension claim — crediting it as an extension would gate
    // its synopsis away from restricted viewers for no reason.
    final isCatalogue =
        detail.sourceId == ZmodeIds.sourceId || ZmodeIds.isZ(_url);
    var merge = detail.metadataMerge ??
        DetailMetadataMerge.merge([
          DetailMetaContribution.fromDetail(
            detail,
            label: isCatalogue
                ? switch (prefer) {
                    PreferredProvider.anilist => 'AniList',
                    PreferredProvider.mal => 'MyAnimeList',
                    PreferredProvider.tmdb => 'TMDB',
                    PreferredProvider.simkl => 'Simkl',
                    null => 'Catalogue',
                  }
                : detail.sourceId,
            kind: isCatalogue
                ? DetailMetaSourceKind.catalogue
                : DetailMetaSourceKind.extension,
          ),
        ]);
    final badges = state.badges;
    if (badges != null &&
        !merge.contributions
            .any((c) => c.kind == DetailMetaSourceKind.badges)) {
      merge = merge.withContribution(
        DetailMetaContribution.fromBadges(
          ageRating: badges.ageRating,
          imdbRating: badges.imdbRating,
        ),
      );
    }
    return identical(merge, detail.metadataMerge)
        ? detail
        : detail.copyWith(metadataMerge: merge);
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
        _extrasAllowed(detail) &&
        state.cast.isEmpty &&
        state.relations.isEmpty &&
        (detail.castMembers.isNotEmpty || detail.relations.isNotEmpty)) {
      _patchSnapshot(
        (s) => s.copyWith(
          cast: detail.castMembers,
          relations: detail.relations,
        ),
      );
    }
    // Adult cast/relations are sensitive metadata: a closed gate means
    // the metadata APIs are not even asked (same rule as the trailer).
    // Opening the gate later re-asks via the Overview/TV retry-once.
    final wantsExtras =
        _extrasAllowed(d) &&
        (d.malId != null ||
            d.tmdbId != null ||
            d.type == ProviderType.anime ||
            d.type == ProviderType.manga ||
            d.type == ProviderType.novel);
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
    if (isClosed) return;
    if (_extrasAllowed(detail) &&
        (detail.castMembers.isNotEmpty || detail.relations.isNotEmpty)) {
      _patchSnapshot(
        (s) => s.copyWith(
          cast: detail.castMembers,
          relations: detail.relations,
        ),
      );
    }
    _log('enrich done ${sw.elapsedMilliseconds}ms');
  }

  bool _extrasAllowed(MediaDetail detail) => detailSensitiveMediaAllowedNow(
    isAdult: detail.isAdult || _seedIsAdult,
  );

  /// Fetches Cast + Relations and shows them as soon as they arrive.
  ///
  /// Returns true when it had something to show, so the caller knows not to
  /// fall back to source-supplied extras. Never throws.
  Future<bool> _fetchExtras(MediaDetail d) async {
    try {
      final extras = await sl<MetadataEnrichment>().fetch(d);
      if (isClosed || _gateHidden) return false;
      if (extras.cast.isEmpty && extras.relations.isEmpty) return false;
      _patchSnapshot(
        (s) => s.copyWith(cast: extras.cast, relations: extras.relations),
      );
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
    if (!_extrasAllowed(d)) return;
    _extrasRetried = true;
    final wantsExtras =
        d.malId != null ||
        d.tmdbId != null ||
        d.type == ProviderType.anime ||
        d.type == ProviderType.manga ||
        d.type == ProviderType.novel;
    _patchSnapshot((s) => s.copyWith(extrasLoading: true));
    try {
      // The gate may have been closed at load and opened since (toggle,
      // profile load landing): badges/credits were gated then too.
      if (_wantsBadges(d) && state.badges == null) {
        unawaited(_fetchBadges(d));
      }
      final fetched = wantsExtras && await _fetchExtras(d);
      // Source-supplied cast/relations were suppressed while the gate was
      // closed; if metadata gave nothing (or there is nothing to ask),
      // they are still on the detail — show them now the gate is open.
      if (!fetched &&
          !isClosed &&
          (d.castMembers.isNotEmpty || d.relations.isNotEmpty)) {
        _patchSnapshot(
          (s) => s.copyWith(cast: d.castMembers, relations: d.relations),
        );
      }
    } finally {
      if (!isClosed) _patchSnapshot((s) => s.copyWith(extrasLoading: false));
    }
  }

  /// Whether there is anything to look up for the year/tag/credits row: movies,
  /// series and anime with an id to ask by. Reading titles have none of it.
  bool _wantsBadges(MediaDetail d) =>
      // Badges carry director/writer/creator credits — the same sensitive
      // metadata class as cast on an adult title, same gate.
      _extrasAllowed(d) &&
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
    final foundBadges = found;
    _patchSnapshot((s) {
      final merged = _withMerge(s.detail);
      return s.copyWith(
        badges: foundBadges,
        detail: merged.copyWith(
          metadataMerge: merged.metadataMerge!.withContribution(
            DetailMetaContribution.fromBadges(
              ageRating: foundBadges.ageRating,
              imdbRating: foundBadges.imdbRating,
            ),
          ),
        ),
      );
    });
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
      _patchSnapshot((s) => s.copyWith(seasons: seasons));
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
        state is! DetailContentState ||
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
      _contentFetchedAt = _offline.clockNow();
      emit(_content(_data(_withMerge(detail)), category: cat, selectedSeason: 1));
      _persist(detail);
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
    emit(state.withCommon(selectedSeason: s));
    final detail = state.detail;
    if (detail != null && !state.showingOfflineCache) _persist(detail);
  }

  void toggleDesc() =>
      emit(state.withCommon(descExpanded: !state.descExpanded));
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
