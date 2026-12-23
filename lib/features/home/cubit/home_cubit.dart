import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_mode.dart';
import '../../../core/cache/profile_cache_purge.dart';
import '../../../core/async/latest_only.dart';
import '../../../core/di/injector.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../../../core/error/network_failure.dart';
import '../../../core/lnreader/novel_cloudflare.dart';
import '../../../core/models/home_row.dart';
import '../../../core/models/home_section.dart';
import '../../../core/models/media_item.dart';
import '../../../core/mode/content_mode.dart';
import '../../../core/mode/content_mode_cubit.dart';
import '../../../core/network/connectivity_gate.dart';
import '../../../core/personal/personal_setup.dart';
import '../../../core/platform/apple_tv.dart';
import '../../../core/privacy/incognito_mode.dart';
import '../../../core/profiles/viewer_profile.dart';
import '../../../core/repository/catalogue_repository.dart';
import '../../../core/tracker/tracker.dart';
import '../../../core/tracker/tracker_hub.dart';
import '../../../core/ui/home_rows_prefs.dart';
import '../../../core/zmode/home_layouts.dart';
import '../../../core/zmode/metadata_provider_prefs.dart';
import '../../../core/zmode/metadata_repository.dart';
import '../../../core/zmode/zmode_ids.dart';
import '../../../core/zmode/zmode_module.dart' show browseKindFor;
import '../../../core/zmode/zmode_prefs.dart';
import 'because_you_inputs.dart';
import 'home_cache.dart';
import 'home_rows_composer.dart';
import 'tracker_home_rows.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

final _sl = sl;

/// Immutable view-state for the Home screen, as a sealed phase hierarchy
/// (ronde 23): the old single class let `sections == null` mean "not yet
/// loaded OR failed" and combined `loading` with stale failure flags, so
/// impossible combinations were representable. Now each phase carries only
/// its own data and every reader switches exhaustively.
///
/// The rows are CloudStream-style: the active provider decides what
/// sections exist (and what they're named), so the cubit just holds
/// whatever [SourceRepository.home] returns. The first section also feeds
/// the hero carousel via [heroItems]; the screen renders the remaining
/// sections as browse rows.
sealed class HomeState extends Equatable {
  const HomeState();

  /// Items that drive the hero carousel. Prefers the Trending section — the
  /// banner is a trending spotlight, same as every catalogue names one
  /// (Simkl prefixes its titles, hence the startsWith) — so the opening row
  /// can be something else (recently released) without changing what the
  /// banner shows. Falls back to the first section for sources with no
  /// Trending row (CloudStream feeds, Aniyomi/Mihon Popular), which is
  /// every non-Z source. Empty until something loads; a refresh keeps
  /// showing the previous load's hero.
  List<MediaItem> get heroItems => switch (this) {
    HomeInitial() => const [],
    HomeLoading(previous: final previous?) => previous.heroItems,
    HomeLoading() => const [],
    HomeLoaded(:final sections) => _heroItemsOf(sections),
  };

  /// True while a load is owed or in flight. [HomeInitial] counts:
  /// nothing has been fetched yet, so the screens owe the user a
  /// loading surface, not a blank pane with neither skeleton nor
  /// empty view (the empty view is only honest once a load has
  /// finished empty).
  bool get isLoading => this is HomeInitial || this is HomeLoading;

  /// True when the screens should paint row skeletons: a load is
  /// owed/running and there are no sections to keep on screen. A
  /// refresh over a previous load keeps its rows instead; a
  /// finished load (even empty) never shows skeletons.
  bool get showsSkeleton => switch (this) {
    HomeInitial() || HomeLoading(previous: null) => true,
    HomeLoading(previous: final previous?) => previous.sections.isEmpty,
    HomeLoaded() => false,
  };

  static List<MediaItem> _heroItemsOf(List<HomeSection> sections) {
    if (sections.isEmpty) return const [];
    if (sections.first.more?.sourceId == 'stremio') {
      return stremioHeroItems(sections);
    }
    for (final section in sections) {
      if (section.title.startsWith('Trending')) return section.items;
    }
    return sections.first.items;
  }
}

/// Nothing has been fetched yet. Distinct from a load that finished empty
/// ([HomeLoaded] with no sections) — the old null `sections` conflated
/// "not yet loaded" with "failed".
final class HomeInitial extends HomeState {
  const HomeInitial();

  @override
  List<Object?> get props => const [];
}

/// A load is in flight. [previous] is the last completed load, kept on
/// screen so a refresh never flashes the rows away; null on a cold start
/// or a reset (source switch), where skeletons show instead. The previous
/// load's failure flags ride inside it, exactly as the old `copyWith`
/// retained them across a non-reset reload.
final class HomeLoading extends HomeState {
  const HomeLoading({this.previous});

  final HomeLoaded? previous;

  @override
  List<Object?> get props => [previous];
}

/// A load finished — with rows, or empty (a dead/blocked source, or a
/// search-only one). The failure flags below describe THIS load; they are
/// only meaningful when [sections] is empty, except that swapping cached
/// sections in over a failed load retains them (see
/// [HomeCubit.applyMetadataCacheIfEmpty]), as the old `copyWith` did.
final class HomeLoaded extends HomeState {
  const HomeLoaded({
    required this.sections,
    this.rows,
    this.cloudflareUrl,
    this.offline = false,
    this.rateLimitedSeconds,
  });

  /// The provider's named home rows, in order. Empty when the load came
  /// back with nothing.
  final List<HomeSection> sections;

  /// The merged arrangement the screens render: local continue row,
  /// tracker rows (when enabled in Settings → Interface → Appearance →
  /// Home rows) and the provider sections, in the saved order. Additive on
  /// top of [sections], which stays the raw fetch so the
  /// empty/offline/hero logic is unchanged. Null only in the instant
  /// between cached sections being swapped in and the re-merge landing.
  final List<HomeRow>? rows;

  /// Set when the active (Mihon) source is blocked by a Cloudflare
  /// challenge the headless solver couldn't pass — the URL to open in the
  /// visible WebView solve. Null in every other state. Drives the "Solve
  /// Cloudflare" empty view.
  final CloudflareUrl? cloudflareUrl;

  /// The last load failed because the request never left the device — no
  /// route, DNS down, captive portal. Distinct from a source that answered
  /// with nothing: both used to render as "this source returned nothing",
  /// which sent people to reinstall extensions over a dropped connection.
  final bool offline;

  /// Seconds until the metadata provider will answer again, when the load
  /// failed because we are rate-limited. Null in every other case — a
  /// limit passes on its own, and saying how long is the difference
  /// between waiting and hunting a fault that isn't there.
  final int? rateLimitedSeconds;

  HomeLoaded copyWith({List<HomeRow>? rows}) => HomeLoaded(
    sections: sections,
    rows: rows ?? this.rows,
    cloudflareUrl: cloudflareUrl,
    offline: offline,
    rateLimitedSeconds: rateLimitedSeconds,
  );

  @override
  List<Object?> get props => [
    sections,
    rows,
    cloudflareUrl,
    offline,
    rateLimitedSeconds,
  ];
}

/// Owns the Home rows. Delegates entirely to [SourceRepository.home], which
/// returns the active provider's own sections (or a default set for providers
/// without `getHome`). No `sourceId` is passed — `home` uses the active source
/// by design, so a source switch simply re-runs [load].
///
/// The tracker library for the tracker-driven rows is read through
/// [TrackerHub] (optional so existing tests and DI setups keep working) and
/// cached for the session; connecting or disconnecting a tracker invalidates
/// the cache and re-merges.
class HomeCubit extends Cubit<HomeState> {
  HomeCubit(
    this._repo, {
    TrackerHub? trackerHub,
    ConnectivityGate? connectivityGate,
    HomeRowsIdentity Function()? homeRowsIdentity,
    Duration? homeTimeout,
  }) : _hub = trackerHub,
       _connectivityGate = connectivityGate,
       _homeRowsIdentity = homeRowsIdentity,
       _homeTimeout = homeTimeout,
       super(const HomeInitial());

  /// Deadline for one Home fetch. Null means the platform default:
  /// 20s on Apple TV, 30s everywhere else. Before P0 the phone had
  /// NO deadline, so a hung source left the loading skeletons up
  /// forever on a fresh install with no way out but killing the app.
  final Duration? _homeTimeout;

  Duration get _effectiveHomeTimeout =>
      _homeTimeout ??
      (isAppleTv ? const Duration(seconds: 20) : const Duration(seconds: 30));

  /// Sections that can actually paint: a shelf with no items is not a
  /// shelf. Most providers already drop empty rows, but Home is the
  /// chokepoint every seeded/built-in source (manga, anime, film, echo
  /// catalogues) flows through, and a provider whose per-shelf query
  /// fails can hand back named-but-empty sections. Without this, a
  /// fresh install renders empty shelf headers, the hero reads the
  /// empty first section, and — worst — `sections.isEmpty` stays false
  /// so the honest empty view with Retry never shows. Normalizing here
  /// makes all-empty land on that empty view and mixed loads show only
  /// real shelves, whoever produced them.
  static List<HomeSection> _paintable(List<HomeSection> sections) =>
      sections.where((s) => s.items.isNotEmpty).toList();

  final CatalogueRepository _repo;
  final TrackerHub? _hub;
  final HomeRowsIdentity Function()? _homeRowsIdentity;

  HomeRowsIdentity get _rowsIdentity {
    final injected = _homeRowsIdentity;
    if (injected != null) return injected();
    if (!_sl.isRegistered<ViewerProfileStore>()) {
      return const HomeRowsIdentity.blocked();
    }
    final profiles = _sl<ViewerProfileStore>();
    return HomeRowsIdentity(
      profileId: profiles.dataProfileId,
      identityLoaded: profiles.isLoadedForCurrentUser,
      incognito: IncognitoMode.on,
    );
  }

  /// Optional fail-safe gate (audit-skills B2): when the platform
  /// positively reports no network transport, [load] keeps the held /
  /// remembered rows (or the existing offline home) instead of
  /// starting a provider + tracker fetch that can only time out.
  /// Null in tests and legacy DI: fetch exactly as before. A probe
  /// error or timeout fails open inside the gate itself.
  final ConnectivityGate? _connectivityGate;

  TrackerHub? get _hubOrNull =>
      _hub ?? (_sl.isRegistered<TrackerHub>() ? _sl<TrackerHub>() : null);

  /// Monotonic load id. Each [load] bumps it; a fetch only emits its result if
  /// it's still the latest. This makes source switches "latest wins" — a slow
  /// previous-source fetch can't land after a newer switch and clobber the UI.
  final _latestLoad = LatestOnly();

  /// Session cache of the tracker library, scoped to tracker AND
  /// account (display name + viewer name), so revisiting Home (or
  /// re-merging after an arrangement change) doesn't re-read the
  /// whole list, and one account's library is never served to
  /// another account signed into the same tracker. Cleared when a
  /// tracker connects/disconnects or the account underneath it
  /// changes. (Which PROFILE may seed from it is gated separately,
  /// fail-closed, in because_you_inputs: default non-Kids only.
  /// Every read of the cache goes through [_cachedLibraryFor] —
  /// no raw fallback may quote one account/tracker to another.)
  (String, String?, List<TrackerListItem>)? _trackerCache;

  /// Last-seen (connected, viewer) per tracker, so a tracker's
  /// ChangeNotifier only counts when connectivity flipped or the
  /// account changed (it also fires for avatar/name refreshes,
  /// which must not reload Home). A viewer name merely becoming
  /// known, null -> name, is not by itself an account change —
  /// UNLESS a library was already cached under the unknown viewer:
  /// that cache may belong to the previous account, so it is
  /// dropped and re-read under the name that just resolved.
  final _trackerConnected = <String, (bool, String?)>{};

  bool _watchingTrackers = false;
  void _watchTrackersOnce(TrackerHub hub) {
    if (_watchingTrackers) return;
    _watchingTrackers = true;
    for (final t in hub.trackers) {
      _trackerConnected[t.displayName] = (t.isConnected, t.viewerName);
      t.addListener(() {
        final now = (t.isConnected, t.viewerName);
        final before = _trackerConnected[t.displayName];
        _trackerConnected[t.displayName] = now;
        final viewerChanged = before != null && before.$2 != now.$2;
        final cached = _trackerCache;
        final cacheStale =
            cached != null &&
            cached.$1 == t.displayName &&
            cached.$2 != now.$2;
        final accountChanged =
            viewerChanged &&
            ((before.$2 != null && now.$2 != null) || cacheStale);
        if (before?.$1 == now.$1 && !accountChanged) return;
        _trackerCache = null;
        load(reset: false);
      });
    }
  }

  /// The cached library for [tracker], only when it was fetched for
  /// this tracker under this account.
  List<TrackerListItem>? _cachedLibraryFor(Tracker tracker) {
    final cached = _trackerCache;
    if (cached == null) return null;
    if (cached.$1 != tracker.displayName) return null;
    if (cached.$2 != tracker.viewerName) return null;
    return cached.$3;
  }

  /// The tracker answering [kind] right now, or null. The layout's
  /// preferred tracker only binds its own browse kind; another
  /// pane (TV) picks by hub order for its kind. Watching starts
  /// here so an account change under a remembered-home paint or a
  /// TV pane still clears the cache.
  Tracker? _trackerForKind(ZKind kind) {
    final hub = _hubOrNull;
    if (hub == null) return null;
    _watchTrackersOnce(hub);
    return pickHomeTracker(
      hub,
      kind,
      preferred: _browseKind == kind ? layoutTrackerName(_layoutKey) : null,
    );
  }

  /// The Z Mode browse kind for this load, or null when the home is
  /// source-backed. Read per load (not cached) because mode and stream kind
  /// change under the cubit without a new registration.
  ZKind? get _browseKind {
    if (!ZModePrefs.enabled) return null;
    final mode = _sl.isRegistered<ContentModeCubit>()
        ? _sl<ContentModeCubit>().state
        : ContentMode.anime;
    return browseKindFor(mode, ZModePrefs.streamKind);
  }

  /// The storage key of the arrangement this cubit is composing, from the
  /// same inputs [_mergedRows] uses. Read per call, like [_browseKind]: mode
  /// and provider prefs both change under the cubit.
  String get _layoutKey {
    final kind = _browseKind;
    final providerPrefs = _sl.isRegistered<MetadataProviderPrefs>()
        ? _sl<MetadataProviderPrefs>()
        : null;
    return layoutKeyFor(
      sourceId: _repo.sourceId,
      zModeOn: kind != null,
      browseKind: kind,
      malPreferred: providerPrefs?.anime == AnimeProvider.mal,
      simklPreferred: providerPrefs?.video == VideoProvider.simkl,
    );
  }

  /// True when a profile-cache purge began after [generation] was
  /// captured: this load fetched (or held) rows under the previous
  /// profile, so its result may neither paint nor be remembered.
  bool _purgeMoved(int generation) =>
      generation != ProfileCachePurge.shared.gate.generation;

  /// A purge landing mid-load used to discard the result and
  /// return, leaving [HomeLoading] with no previous rows on
  /// screen — skeletons forever, because nothing else owed Home a
  /// reload. Discard the stale result AND start the load the new
  /// profile is owed: reset, so the tracker cache and held rows
  /// from the previous profile cannot seed it, and remembered
  /// rows stay behind the purge gate until it lands clean. Each
  /// restart captures the new generation, so only a further purge
  /// can restart it again.
  void _restartAfterPurge() {
    if (isClosed) return;
    unawaited(load(reset: true));
  }

  /// (Re)load the rows. Emits `loading: true` (keeping any existing sections so
  /// rows don't flash empty), fetches the provider's home, and emits the fresh
  /// result. A total failure yields an empty section list rather than throwing.
  /// [reset] clears the current rows first (used on a source switch) so the UI
  /// shows loading skeletons for the NEW source instead of lingering on the old
  /// source's content while the (possibly slow) fetch runs.
  Future<void> load({bool reset = false}) async {
    final gen = _latestLoad.next();
    // A profile transition during this load must discard its
    // result: sections fetched under the previous profile may
    // neither paint nor be remembered under the new scope.
    final purgeGeneration = ProfileCachePurge.shared.gate.generation;
    // A reset means the whole composition changed — source, provider, or the
    // title language. The cached library holds PARSED items, titles included,
    // so keeping it would show the old spelling until something else happened
    // to invalidate it.
    if (reset) _trackerCache = null;
    final sourceId = _repo.sourceId;
    final kind = _browseKind;
    final cacheKey = kind?.name ?? 'all';
    // Cold start with a remembered home: paint it on the first frame and
    // refresh silently underneath. Same rows, same order — only the wait is
    // gone. A miss simply keeps the normal loading state.
    // A remembered home only paints over a state with no sections yet
    // (initial, or a reset load still in flight) — the old null check.
    final remembered = switch (state) {
      HomeInitial() || HomeLoading(previous: null) =>
        HomeCache.read(sourceId, cacheKey),
      HomeLoading() || HomeLoaded() => null,
    };
    // Rows already on screen (or just remembered) survive a gated
    // offline load; a reset belongs to the new source, so it holds
    // nothing. Captured before the loading emit replaces the state.
    final heldSections = reset
        ? const <HomeSection>[]
        : remembered ??
              switch (state) {
                HomeInitial() => const <HomeSection>[],
                HomeLoading(:final previous) =>
                  previous?.sections ?? const <HomeSection>[],
                HomeLoaded(:final sections) => sections,
              };
    emit(
      reset
          ? const HomeLoading()
          : HomeLoading(
              previous: remembered != null
                  ? HomeLoaded(
                      sections: remembered,
                      rows: _mergedRows(remembered, kind, null, null),
                    )
                  : switch (state) {
                      HomeInitial() => null,
                      HomeLoading(:final previous) => previous,
                      HomeLoaded() => state as HomeLoaded,
                    },
            ),
    );

    // Connectivity gate (B2): no transport at all means neither the
    // provider fetch nor the tracker read can leave the device, so
    // don't start either — keep held rows, or land on the existing
    // offline home when there is nothing to keep. Transport present
    // or unknown (probe error/timeout) fetches as before; the gate
    // never claims real internet and never retries on its own, so a
    // returning connection is picked up by the next manual/scheduled
    // load with no retry storm.
    final gate = _connectivityGate;
    if (gate != null && !await gate.shouldStartNetworkFetch()) {
      if (isClosed || !_latestLoad.isCurrent(gen)) return;
      // A purge during the gate probe makes the held rows the
      // previous profile's: they must not paint, and the new
      // profile is still owed a load (which re-checks the gate).
      if (_purgeMoved(purgeGeneration)) {
        _restartAfterPurge();
        return;
      }
      emit(
        HomeLoaded(
          sections: heldSections,
          offline: heldSections.isEmpty,
          rows: _mergedRows(heldSections, kind, null, null),
        ),
      );
      return;
    }

    // Tracker pick + fetch start alongside the provider fetch, so the two
    // never serialize. Best-effort throughout: no tracker, no rows.
    final hub = kind != null ? _hubOrNull : null;
    Tracker? tracker;
    String? fetchViewer;
    Future<List<TrackerListItem>>? libraryFuture;
    if (hub != null && kind != null) {
      _watchTrackersOnce(hub);
      tracker = pickHomeTracker(
        hub,
        kind,
        preferred: layoutTrackerName(_layoutKey),
      );
      if (tracker != null) {
        fetchViewer = tracker.viewerName;
        final cached = _cachedLibraryFor(tracker);
        libraryFuture = cached != null
            ? Future.value(cached)
            : tracker
                  .fetchList()
                  .timeout(
                    const Duration(seconds: 12),
                    onTimeout: () => const [],
                  )
                  .catchError((_) => const <TrackerListItem>[]);
      }
    }

    if (isAppleTv && !_repo.hasSource(sourceId)) {
      if (isClosed || !_latestLoad.isCurrent(gen)) return;
      emit(const HomeLoaded(sections: [], rows: []));
      return;
    }

    List<HomeSection> sections = const <HomeSection>[];
    CloudflareUrl? cloudflareUrl;
    var offline = false;
    int? limitedSeconds;
    // Ronde 22: the repository boundary returns a typed Result instead of
    // throwing, and this switch is exhaustive over the Failure taxonomy.
    // Every branch is the old catch branch verbatim — same log line through
    // ErrorReporting, same state fields — only the representation changed.
    final result = await _repo.homeResult(timeout: _effectiveHomeTimeout);
    // The old generic catch logged once for every failure that was not a
    // timeout or Cloudflare; the typed branches below share that one log
    // line (and its one ErrorReporting site) through this helper.
    void logFailed(Failure failure) => ErrorReporting.debug(
      '[home] load failed · source=$sourceId · '
      '${failure.cause}\n${failure.stackTrace}',
    );
    switch (result) {
      case Ok(:final value):
        sections = _paintable(value);
      case Err(failure: TimeoutFailure()):
        ErrorReporting.debug('load timed out · source=$sourceId', context: 'home');
        offline = true; // nothing came back at all — same story as no route
      case Err(failure: CloudflareFailure(:final url)):
        ErrorReporting.debug(
          'load needs Cloudflare · source=$sourceId', context: 'home',
        );
        cloudflareUrl = CloudflareUrl(url);
      case Err(failure: RateLimitedFailure(:final seconds) && final failure):
        logFailed(failure);
        limitedSeconds = seconds;
      case Err(
        failure:
            (OfflineFailure() || UnknownFailure()) && final failure,
      ):
        logFailed(failure);
        offline = await isOfflineErrorConfirmed(failure.cause);
    }

    // The tracker read finishes on its own; a miss just means no tracker rows
    // this load (the provider rows are independent of it).
    List<TrackerListItem>? library;
    if (libraryFuture != null) {
      library = await libraryFuture;
      if (tracker != null && tracker.viewerName != fetchViewer) {
        // The account moved while the read was in flight (including
        // null -> a name): this library may be the previous
        // account's, so it neither caches under the new name nor
        // merges into this load. The listener reload re-reads it.
        library = null;
      } else if (tracker != null) {
        _trackerCache = (tracker.displayName, fetchViewer, library);
      }
    }

    // A novel plugin catches its own fetch errors and returns nothing, so a
    // Cloudflare challenge arrives as an empty list rather than an exception.
    // Pick it up from the latch so the solve prompt still appears. Only when
    // there is genuinely nothing to show, so a source that partly worked is
    // never interrupted.
    if (cloudflareUrl == null && sections.isEmpty) {
      cloudflareUrl = CloudflareUrl.fromNullable(NovelCloudflare.pendingUrl);
    }
    if (sections.isNotEmpty) NovelCloudflare.clear();

    // A newer load started while we were fetching — discard this stale result.
    if (isClosed || !_latestLoad.isCurrent(gen)) return;
    // A purge landed mid-fetch: discard this profile-stale result
    // and load again for the new profile instead of leaving the
    // loading skeletons up with nothing owed behind them.
    if (_purgeMoved(purgeGeneration)) {
      _restartAfterPurge();
      return;
    }
    // Remember the good load so the next cold start paints instantly.
    if (sections.isNotEmpty) {
      unawaited(HomeCache.write(sourceId, cacheKey, sections));
    }
    emit(
      HomeLoaded(
        sections: sections,
        cloudflareUrl: cloudflareUrl,
        // Only meaningful when nothing came back: a partial load that hit one
        // bad row is not an offline screen.
        offline: offline && sections.isEmpty,
        rateLimitedSeconds: limitedSeconds,
        rows: _mergedRows(sections, kind, library, tracker),
      ),
    );
  }

  /// Re-merge the rows over the sections already held, without refetching.
  ///
  /// This is the whole answer to an arrangement change: the provider data is
  /// unchanged, only its order and visibility moved. Going through [load]
  /// instead would put a provider round trip behind every switch flip and
  /// every drag in the editor.
  void relayout() {
    // Nothing fetched yet — the first load merges the new arrangement itself.
    final loaded = switch (state) {
      HomeInitial() || HomeLoading(previous: null) => null,
      HomeLoading(previous: final previous?) => previous,
      HomeLoaded() => state as HomeLoaded,
    };
    if (loaded == null) return;
    final sections = loaded.sections;
    final kind = _browseKind;
    Tracker? tracker;
    List<TrackerListItem>? library;
    if (kind != null) {
      final hub = _hubOrNull;
      if (hub != null) {
        tracker = pickHomeTracker(
          hub,
          kind,
          preferred: layoutTrackerName(_layoutKey),
        );
        // Only the cached library, never a fetch. A miss means the tracker
        // rows sit this one out, the same as a load whose read timed out.
        if (tracker != null) {
          library = _cachedLibraryFor(tracker);
        }
      }
    }
    final rows = _mergedRows(sections, kind, library, tracker);
    emit(
      switch (state) {
        // A refresh in flight keeps its phase; only the arrangement moves.
        HomeLoading() => HomeLoading(previous: loaded.copyWith(rows: rows)),
        HomeInitial() || HomeLoaded() => loaded.copyWith(rows: rows),
      },
    );
  }

  /// The sanitized, merged arrangement of one load. Pure given its inputs;
  /// kept here (not in the composer) because the layout key and platform
  /// come from app state.
  List<HomeRow> _mergedRows(
    List<HomeSection> sections,
    ZKind? kind,
    List<TrackerListItem>? library,
    Tracker? tracker,
  ) {
    final isTv = _sl.isRegistered<AppMode>() ? _sl<AppMode>().isTv : false;
    final rowSections = providerRowSections(sections, isTv: isTv);
    final withTrackerRows = kind != null;
    final layoutKey = _layoutKey;
    final withRail = streamingRailForLayout(layoutKey);
    final personalGenres = PersonalSetupStore(
      productionPersonalContext(
        profiles: _sl.isRegistered<ViewerProfileStore>()
            ? _sl<ViewerProfileStore>()
            : null,
      ),
    ).genres;
    final personalItems = personalRailItems(rowSections, personalGenres);
    final personalRow = personalItems.isEmpty
        ? null
        : PersonalGenreHomeRow(genres: personalGenres, items: personalItems);
    final available = availableRowIds(
      rowSections,
      withTrackerRows: withTrackerRows,
      kind: kind,
      withStreamingRail: withRail,
      // Taste picks need a metadata catalogue pool; a source-backed
      // home does not offer the row at all.
      withBecauseYou: kind != null,
      withPersonalRail: personalRow != null,
    );
    // The arrangement is this profile's own: another profile's
    // drag/hide choices must not rearrange this Home. No store
    // registered (tests, early boot) reads the default profile's
    // legacy bucket, the same fallback the editor uses.
    final saved = HomeRowsPrefs.savedFor(layoutKey, identity: _rowsIdentity);
    final layout = sanitizeLayout(
      saved ??
          defaultLayout(
            [for (final s in rowSections) SectionId('section:${s.title}')],
            withTrackerRows: withTrackerRows,
            kind: kind,
            withStreamingRail: withRail,
            withBecauseYou: kind != null,
            withPersonalRail: personalRow != null,
          ),
      available,
    );
    // Ranked from the sections already in hand plus the active
    // profile's local library/ledger/history — no fetch, and empty
    // (row absent) whenever cold, incognito, or opted out. On the
    // remembered-home paint the cached tracker library stands in
    // so exclusions hold from the first frame — but only through
    // the account+tracker-scoped cache read, never the raw cache:
    // a library fetched for another account or another tracker
    // must not seed or shape this row.
    final effectiveTracker =
        tracker ?? (kind == null ? null : _trackerForKind(kind));
    final effectiveLibrary =
        library ??
        (effectiveTracker == null
            ? null
            : _cachedLibraryFor(effectiveTracker));
    final picks = kind == null
        ? const <BecauseYouPick>[]
        : becauseYouPicks(
            sections: sections,
            kind: kind,
            trackerLibrary: effectiveLibrary,
          );
    return mergeHomeRows(
      layout: layout,
      rowSections: rowSections,
      becauseYouRow: picks.isEmpty ? null : BecauseYouHomeRow(picks),
      personalRow: personalRow,
      trackerRows: library != null && tracker != null
          ? buildTrackerHomeRows(
              trackerName: tracker.displayName,
              library: library,
              kind: kind!,
            )
          : const [],
    );
  }

  // ── Anime ↔ Movie/TV without a refetch ─────────────────────────────────
  //
  // From Nathen Brewer's TV work. The rail toggle rebuilt Home from scratch,
  // so flipping kind meant waiting on AniList/TMDB again; TV mounts the
  // inactive catalogue offstage and swaps, which needs the rows for the kind
  // you are NOT looking at to already be in hand.
  //
  // Added to main's cubit rather than taking his wholesale: his version had
  // dropped `rows`, `rateLimitedSeconds`, `relayout` and `trackerHub`, which
  // are the home-row arrangement and rate-limit features the phone reads.
  final Map<StreamKind, List<HomeSection>> _streamKindCache = {};

  /// Bumped whenever the cache gains rows, so TV can mount the inactive
  /// catalogue offstage before the user toggles.
  final ValueNotifier<int> streamCatalogRevision = ValueNotifier(0);

  /// Drop cached rows when the metadata provider changes — the rows differ
  /// between AniList and MAL.
  void clearStreamKindCache() {
    _streamKindCache.clear();
    if (sl.isRegistered<MetadataRepository>()) {
      sl<MetadataRepository>().clearHomeCache();
    }
  }

  /// Refreshes metadata Home after its adult-visibility policy changes.
  /// Keeps the already-fetched tracker library, but removes rows from the
  /// screen and disk before fetching under the new policy. If Z Mode is off,
  /// invalidate its caches without reloading the active source-backed Home.
  Future<void> reloadAfterAdultMetadataChange() async {
    final zModeEnabled = ZModePrefs.enabled;
    if (zModeEnabled) {
      _latestLoad.invalidate(); // Ignore any older Home request that could still contain adult rows.
      emit(const HomeLoading());
    }
    clearStreamKindCache();
    await HomeCache.clearSource(ZmodeIds.sourceId);
    if (zModeEnabled) await load();
  }

  /// A profile switch changes which local history and saved-list rows Home
  /// composes. Drop catalogue snapshots too: Kids mode can have a different
  /// adult-title policy from the profile that filled them.
  Future<void> reloadAfterProfileChange() async {
    // Synchronously drop the previous profile's rows before
    // any await: they must not stay on screen while caches
    // clear, and an in-flight load must not land after.
    _latestLoad.invalidate();
    _trackerCache = null;
    emit(const HomeLoading());
    clearStreamKindCache();
    await HomeCache.clearSource(ZmodeIds.sourceId);
    await load();
  }

  /// Copies prefetched metadata rows into the per-kind cache.
  void rememberStreamKindRows(StreamKind kind, List<HomeSection> sections) {
    final paintable = _paintable(sections);
    if (paintable.isEmpty) return;
    _streamKindCache[kind] = paintable;
    streamCatalogRevision.value++;
    applyMetadataCacheIfEmpty();
  }

  /// Pull any rows [MetadataRepository] already cached (prefetch / warm).
  void primeStreamKindCacheFromMetadata() {
    if (!sl.isRegistered<MetadataRepository>()) return;
    final meta = sl<MetadataRepository>();
    var changed = false;
    for (final kind in StreamKind.values) {
      final rows = meta.peekHomeCache(browseKindFor(ContentMode.anime, kind));
      final paintable = rows == null ? null : _paintable(rows);
      if (paintable != null && paintable.isNotEmpty) {
        _streamKindCache[kind] = paintable;
        changed = true;
      }
    }
    if (changed) {
      streamCatalogRevision.value++;
      applyMetadataCacheIfEmpty();
    }
  }

  /// When metadata home prefetch succeeds after an empty/failed first fetch,
  /// paint the cached rows so Home doesn't stay on "Couldn't load AniList".
  void applyMetadataCacheIfEmpty() {
    if (!ZModePrefs.enabled || isClosed) return;
    final current = switch (state) {
      HomeLoading() => null,
      HomeInitial() => const HomeLoaded(sections: []),
      HomeLoaded() => state as HomeLoaded,
    };
    if (current == null || current.sections.isNotEmpty) return;
    if (!sl.isRegistered<ContentModeCubit>() ||
        sl<ContentModeCubit>().state != ContentMode.anime) {
      return;
    }
    final rows = _cachedRowsForStreamKind(ZModePrefs.streamKind);
    if (rows == null || rows.isEmpty) return;
    // Carry the old rows and failure flags over the swap, exactly as the
    // old copyWith did: listing only the sections would drop them.
    emit(
      HomeLoaded(
        sections: rows,
        rows: current.rows,
        cloudflareUrl: current.cloudflareUrl,
        offline: current.offline,
        rateLimitedSeconds: current.rateLimitedSeconds,
      ),
    );
    // …and re-merge the ARRANGEMENT over the sections we just swapped in.
    // Without this, `sections` changed while `state.rows` kept pointing at the
    // old set — so Home fell back to raw sections and the arrangement's own
    // rows (Continue on AniList, new episodes) simply stopped appearing.
    relayout();
  }

  /// True when the cubit has no paintable rows — including the metadata
  /// stream cache, which can fill while [HomeState.sections] is still empty.
  bool get showsEmptyHome {
    final loaded = switch (state) {
      HomeLoading() || HomeInitial() => null,
      HomeLoaded() => state as HomeLoaded,
    };
    if (loaded == null || loaded.sections.isNotEmpty) return false;
    if (ZModePrefs.enabled &&
        sl.isRegistered<ContentModeCubit>() &&
        sl<ContentModeCubit>().state == ContentMode.anime) {
      final cached = sectionsFor(ZModePrefs.streamKind);
      if (cached != null && cached.isNotEmpty) return false;
    }
    return loaded.sections.isEmpty;
  }

  /// Anime ↔ Movie/TV flip. Shows cached rows immediately when revisiting a
  /// kind, and only falls back to a real load when there is nothing cached.
  ///
  /// Adapted from his version to main's cubit: his called a private
  /// `_fetchHome` this one doesn't have, so the miss path goes through
  /// [load] — the same fetch, just the entry point this class actually has.
  Future<void> loadForStreamKindChange() async {
    if (!sl.isRegistered<ContentModeCubit>() ||
        sl<ContentModeCubit>().state != ContentMode.anime) {
      return load(reset: true);
    }
    final kind = ZModePrefs.streamKind;
    final cached = _cachedRowsForStreamKind(kind);
    if (cached != null) {
      // Phone Home reads state.sections. TV keeps both catalogues mounted and
      // swaps on ZModePrefs.revision — emitting there would rebuild the
      // 10-foot hero and every poster, and freeze for seconds.
      final tv = sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
      if (!tv) {
        // Same carry-over as applyMetadataCacheIfEmpty: the old copyWith
        // kept rows and failure flags (and cleared loading) over the swap.
        final current = switch (state) {
          HomeInitial() => const HomeLoaded(sections: []),
          HomeLoading(previous: final previous?) => previous,
          HomeLoading() => const HomeLoaded(sections: []),
          HomeLoaded() => state as HomeLoaded,
        };
        emit(
          HomeLoaded(
            sections: cached,
            rows: current.rows,
            cloudflareUrl: current.cloudflareUrl,
            offline: current.offline,
            rateLimitedSeconds: current.rateLimitedSeconds,
          ),
        );
        // Same reason as applyMetadataCacheIfEmpty: swapping sections without
        // re-merging leaves state.rows describing the previous set, and the
        // arrangement's own rows vanish.
        relayout();
      }
      return;
    }
    return load(reset: true);
  }

  /// Taste picks for one TV catalogue pane, from that pane's
  /// already-loaded [sections]. TV does not read the phone row
  /// arrangement; it injects these as a synthetic rail, so the
  /// per-profile opt-out and incognito still apply here, while the
  /// editor's per-layout hide stays a phone arrangement choice.
  /// The tracker library only joins through the account+tracker
  /// scoped cache read for this pane's own tracker — a cache
  /// fetched for another account or tracker never seeds a pane;
  /// that pane then seeds from the own list and ledger, which are
  /// kind-filtered inside.
  List<BecauseYouPick> becauseYouPicksForTv(
    List<HomeSection> sections,
    StreamKind streamKind,
  ) {
    final kind = streamKind == StreamKind.movie
        ? ZKind.movie
        : ZKind.anime;
    final tracker = _trackerForKind(kind);
    return becauseYouPicks(
      sections: sections,
      kind: kind,
      trackerLibrary: tracker == null ? null : _cachedLibraryFor(tracker),
    );
  }

  /// Cached rows for [kind], if a previous load/prefetch already has them.
  List<HomeSection>? sectionsFor(StreamKind kind) =>
      _cachedRowsForStreamKind(kind);

  List<HomeSection>? _cachedRowsForStreamKind(StreamKind kind) {
    final hit = _streamKindCache[kind];
    if (hit != null) return hit;
    if (!sl.isRegistered<MetadataRepository>()) return null;
    final rows = sl<MetadataRepository>().peekHomeCache(
      browseKindFor(ContentMode.anime, kind),
    );
    if (rows == null) return null;
    final paintable = _paintable(rows);
    if (paintable.isEmpty) return null;
    _streamKindCache[kind] = paintable;
    return paintable;
  }
}
