import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../aniyomi/aniyomi_filters.dart';
import '../async/single_flight.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import '../cache/memory_cache.dart';
import '../aniyomi/aniyomi_provider.dart';
import '../lnreader/lnreader_manager.dart';
import '../mangayomi/mangayomi_manager.dart';
import '../mangayomi/mangayomi_provider.dart';
import '../di/injector.dart';
import '../download/chapter_download.dart';
import '../download/chapter_download_store.dart';
import '../mihon/mihon_filters.dart';
import '../mihon/mihon_manager.dart';
import '../mihon/mihon_provider.dart';
import '../tsundoku/tsundoku_manager.dart';
import '../tsundoku/tsundoku_provider.dart';
import '../ireader/ireader_manager.dart';
import '../ireader/ireader_provider.dart';
import '../kotatsu/kotatsu_manager.dart';
import '../kotatsu/kotatsu_provider.dart';
import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../models/page_content.dart';
import '../models/video_source.dart';
import '../playback/playback_prefs.dart';
import '../privacy/incognito_mode.dart';
import '../playback/source_selection.dart' show awaitOrEmpty;
import '../playback/source_health_store.dart';
import '../provider/adapter_contract.dart';
import '../provider/base_provider.dart';
import '../i18n/source_languages.dart';
import '../prefs/source_lang_prefs.dart';
import '../provider/cf_solve_needed.dart';
import '../provider/cloudstream_provider.dart';
import '../provider/provider_manager.dart';
import '../provider/provider_registry.dart';
import '../provider/reading_provider.dart';
import '../state/active_source_cubit.dart';
import '../nuvio/nuvio_manager.dart';
import '../nuvio/nuvio_ref.dart';
import '../seanime/seanime_manager.dart';
import '../seanime/seanime_ref.dart';
import '../shosetsu/shosetsu_manager.dart';
import '../shosetsu/shosetsu_repo_url.dart';
import '../hayase/hayase_manager.dart';
import '../hayase/hayase_ref.dart';
import '../stremio/stremio_manager.dart';
import '../stremio/stremio_provider.dart';
import '../stremio/stremio_ref.dart';
import '../time/clock.dart';
import 'catalogue_repository.dart';
import 'source_domain_overrides.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/null_if_empty.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Facade over the active provider runtime for the UI layer.
/// The active source is driven by [activeSource] so callers can switch at
/// runtime without recreating the repository.
class SourceRepository implements CatalogueRepository {
  SourceRepository({
    required ProviderManager manager,
    required CloudStreamManager csManager,
    required AniyomiManager aniManager,
    required ActiveSourceCubit activeSource,
    required PlaybackPrefs prefs,
    MihonManager? mihonManager,
    TsundokuManager? tsundokuManager,
    IReaderManager? ireaderManager,
    KotatsuManager? kotatsuManager,
    LnReaderManager? lnrManager,
    MangayomiManager? mangayomiManager,
    // Optional so existing tests construct this unchanged; null simply means
    // "no language filtering", which is also the behaviour for a user who has
    // never picked a language set.
    MangaLangPrefs? mangaLangs,
    AnimeLangPrefs? animeLangs,
    Clock? clock,
  }) : _clock = clock ?? const SystemClock(),
       _mangaLangs = mangaLangs,
       _animeLangs = animeLangs,
       _manager = manager,
       _csManager = csManager,
       _aniManager = aniManager,
       _active = activeSource,
       _prefs = prefs,
       // Optional (not `required`) purely so adding manga wiring changes no
       // existing call site — omitting it yields an EMPTY registry, which is
       // exactly the right behaviour anywhere Mihon isn't wired (tests,
       // non-Android): `mihon:` ids simply never resolve, same as any other
       // unknown id. The injector always passes the real one.
       _mihonManager = mihonManager ?? MihonManager(),
       _tsundokuManager = tsundokuManager ?? TsundokuManager(),
       _ireaderManager = ireaderManager ?? IReaderManager(),
       _kotatsuManager = kotatsuManager ?? KotatsuManager(),
       // Novel twin of the above, kept nullable rather than defaulted:
       // LnReaderManager has no cheap no-arg default the way MihonManager
       // does (it's a thin read-through over a Hive box that [init] must
       // open first), so every `_lnrManager` use below is `?.`-guarded
       // instead. Omitting it yields the same "EMPTY registry" behaviour —
       // `lnr:` ids simply never resolve. The injector always passes the
       // real one.
       _lnrManager = lnrManager,
       _mangayomiManager = mangayomiManager;

  final ProviderManager _manager;
  final CloudStreamManager _csManager;
  final AniyomiManager _aniManager;
  final MihonManager _mihonManager;
  final TsundokuManager _tsundokuManager;
  final IReaderManager _ireaderManager;
  final KotatsuManager _kotatsuManager;
  final LnReaderManager? _lnrManager;
  final MangayomiManager? _mangayomiManager;
  final ActiveSourceCubit _active;
  final PlaybackPrefs _prefs;

  /// Prefetch cache: `sourceId|episodeUrl` → an in-flight/complete fast
  /// resolution started on the detail screen, so "tap Play" reuses work already
  /// done. Consumed once per key by the next fast [sources] call; never used by
  /// downloads (fast=false).
  late final _prefetch = MemoryCache<String, Future<List<VideoSource>>>(
    ttl: _prefetchTtl,
    clock: _clock,
  );
  static const Duration _prefetchTtl = Duration(minutes: 2);

  /// Resolved-source cache: `sourceId|episodeUrl` → the fast-resolved sources +
  /// when they were resolved. Unlike [_prefetch] (consumed once), this PERSISTS,
  /// so re-opening a recently-played episode (Continue Watching, back-out then
  /// resume, a quality switch) replays instantly instead of re-scraping. Short
  /// TTL because stream URLs are signed/expiring — this mirrors CloudStream's
  /// 20-minute link cache. ONLY the fast (playback) path uses it; downloads
  /// (fast=false) always resolve fresh. Cleared by [invalidateSources] when
  /// every mirror stalls (the cached links are likely dead).
  late final _resolved = MemoryCache<String, List<VideoSource>>(
    ttl: _resolvedTtl,
    clock: _clock,
  );
  static const Duration _resolvedTtl = Duration(minutes: 20);

  /// Fast lookups running right now, so a second caller for the same episode
  /// waits for the first instead of starting a duplicate (a Next tap landing
  /// while the early look-up near the end of an episode is still searching).
  final Map<String, Future<List<VideoSource>>> _fastLookups = {};

  /// Provenance for speculative (Detail prefetch) stream entries, keyed
  /// like [_resolved]. A cancel may only drop entries a guess created:
  /// an explicit Play resolve for the same episode is the viewer's own
  /// cache and survives. Explicit consumption promotes an entry out of
  /// this set; a speculative in-flight lookup is tombstoned by cancel
  /// so its late result never refills the cache, and revived (not
  /// duplicated) if the same guess is scheduled again before it lands.
  final Set<String> _speculativeResolved = {};
  final Set<Future<List<VideoSource>>> _speculativeLookups = {};

  /// Speculative fast resolves registered SYNCHRONOUSLY, before their
  /// first await (provider-ready, a prefetch entry, the resolve
  /// itself). A cancel landing in that window tombstones the state,
  /// so the late result never refills [_resolved]; re-scheduling the
  /// same guess revives and joins this future instead of duplicating
  /// the resolve. Removed when the future settles, so the map only
  /// ever holds work still in the air — no per-episode residue.
  final Map<String, _SpeculativeFastState> _speculativeFast = {};

  /// Prefetch futures a cancel removed while still in flight, kept only
  /// until they land so re-entering the same guess joins the running
  /// resolve instead of starting a duplicate. Cleared on completion:
  /// a cancelled guess retains no stream URLs once it has landed.
  final Map<String, Future<List<VideoSource>>> _cancelledPrefetch = {};

  /// How long a caller waits on someone else's lookup before doing its own.
  /// Bounds the cost when that lookup is slow or never answers; without
  /// sharing, the two would simply have run side by side.
  @visibleForTesting
  Duration fastJoinWait = const Duration(seconds: 6);

  /// Bumped by every [invalidateSources], so a caller that was already waiting
  /// on a lookup when a reload happened knows its answer is from before it.
  int _reloads = 0;

  /// Search result cache (opt-in via [searchStatus]'s `cache` flag) + in-flight
  /// dedup, so a repeat search or a scope/filter toggle doesn't re-hit every
  /// source. Keyed PER SOURCE (id + query + category + filters), so a newly
  /// added source is never in the cache — it's always searched live. A short TTL
  /// bounds staleness for an updated same-id source, and [syncSearchCache] wipes
  /// the whole cache the moment the loaded-source set changes (add/remove/
  /// enable/disable). Only successful outcomes (ok/empty) are cached — a
  /// transient error/timeout is never remembered, so a failed source retries.
  late final _searchCache =
      MemoryCache<
        String,
        ({List<MediaItem> items, SourceOutcome outcome})
      >(ttl: _searchTtl, clock: _clock);
  final _searchInflight = SingleFlight<
    String,
    ({List<MediaItem> items, SourceOutcome outcome})
  >();
  static const Duration _searchTtl = Duration(minutes: 3);
  String _searchSourcesSig = '';

  String _prefetchKey(WebUrl url, SourceId? sourceId) =>
      '${sourceId ?? _active.state}|$url';

  String _searchKey(
    SourceId sourceId,
    String query,
    String category,
    String? filtersJson,
    int page,
  ) =>
      '$sourceId|${query.trim().toLowerCase()}|$category|'
      '${filtersJson ?? ''}|$page';

  /// Drop the search cache when the set of loaded sources changed since the last
  /// call (a source was added, removed, or enabled/disabled) — so cached results
  /// never outlive a source-list change. Cheap; call once before a search batch.
  @override
  void syncSearchCache() {
    final sig = loadedSources.map((s) => s.id).join(',');
    if (sig != _searchSourcesSig) {
      _searchCache.clear();
      _searchInflight.clear();
      _searchSourcesSig = sig;
    }
  }

  /// True for CloudStream source ids (`cs:<name>`), which route to the native
  /// plugin host instead of the JS runtime.
  static bool _isCloudStream(EntityId id) => id.startsWith('cs:');

  /// True for Aniyomi source ids (`ani:<sourceId>`).
  static bool _isAniyomi(EntityId id) => id.startsWith('ani:');

  /// True for Mihon manga source ids (`mihon:<sourceId>`). A separate prefix
  /// from `ani:` on purpose (spec Decision 1) — `sourceTypeOf` hardcodes
  /// `ani:` to anime, so reusing it would type every manga source as anime.
  static bool _isMihon(EntityId id) => id.startsWith('mihon:');

  /// True for LNReader novel source ids (`lnr:<pluginId>`). Novel twin of
  /// [_isMihon] — its own prefix so `sourceTypeOf` can type it novel without
  /// disturbing the `mihon:`/`ani:` lines.
  static bool _isLnReader(EntityId id) => id.startsWith('lnr:');

  /// True for Tsundoku novel DEX source ids (`tsun:<sourceId>`, ronde 53).
  static bool _isTsundoku(EntityId id) => id.startsWith('tsun:');

  /// True for IReader novel DEX source ids (`iread:<sourceId>`, ronde 54).
  static bool _isIReader(EntityId id) => id.startsWith('iread:');

  /// True for Kotatsu plugin manga source ids (`kota:<tag>/<key>`, ronde 57).
  static bool _isKotatsu(EntityId id) => id.startsWith('kota:');

  /// True for installed Mangayomi bridge sources (`mg:<stable-key>`).
  static bool _isMangayomi(EntityId id) => id.startsWith('mg:');

  /// The one aggregator provider that owns every enabled Stremio addon.
  static bool _isStremio(EntityId id) => id == EntityId(stremioSourceId);

  /// True for Nuvio scraper ids (`nuvio:<repoTag>/<scraperId>`), one
  /// source per enabled scraper. Resolved through the locator like
  /// Stremio, so tests that never register the manager are unchanged.
  static bool _isNuvio(EntityId id) => id.startsWith(nuvioSourcePrefix);

  NuvioManager? get _nuvio =>
      sl.isRegistered<NuvioManager>() ? sl<NuvioManager>() : null;

  /// True for Seanime extension ids (`seanime:<repoTag>/<id>`),
  /// one source per enabled extension, resolved through the
  /// locator like Nuvio.
  static bool _isSeanime(EntityId id) => id.startsWith(seanimeSourcePrefix);

  SeanimeManager? get _seanime =>
      sl.isRegistered<SeanimeManager>() ? sl<SeanimeManager>() : null;

  /// True for Shosetsu extension ids (`shos:<repoTag>/<id>`),
  /// one source per enabled extension, resolved through the
  /// locator like Seanime (ronde 56).
  static bool _isShosetsu(EntityId id) => id.startsWith(shosetsuSourcePrefix);

  ShosetsuManager? get _shosetsu =>
      sl.isRegistered<ShosetsuManager>() ? sl<ShosetsuManager>() : null;

  /// True for Hayase extension ids (`hayase:<repoTag>/<id>`),
  /// one source per enabled extension (ronde 58). The manager
  /// keeps them out of the installed list on non-Android
  /// platforms, where there is no torrent engine.
  static bool _isHayase(EntityId id) => id.startsWith(hayaseSourcePrefix);

  HayaseManager? get _hayase =>
      sl.isRegistered<HayaseManager>() ? sl<HayaseManager>() : null;

  /// The currently-active source identifier.
  @override
  SourceId get sourceId => SourceId(_active.state);

  /// All currently-loaded sources (id + display name), for cross-source search
  /// and source labelling. JS providers first (registry order), then any
  /// installed CloudStream sources, then Aniyomi sources.
  ///
  /// NSFW Aniyomi sources are excluded when
  /// [PlaybackPrefs.showNsfwAniyomi] is false; other NSFW extensions use
  /// [PlaybackPrefs.nsfwSources]. Toggling either preference is reflected here.
  /// Installed sources as `{id, name}`, with same-named entries disambiguated
  /// by language.
  ///
  /// Multi-language extensions install one source PER language, each carrying
  /// the same `info.name` — so MangaDex alone showed up as a dozen identical
  /// "MangaDex" chips, an unreadable picker, and a stack of identical result
  /// sections. Only names that actually collide get the suffix, so a
  /// single-language source reads exactly as before.
  /// Every installed, enabled, non-hidden source — including ones the language
  /// preference narrows out of [loadedSources]. For explicit per-title source
  /// pickers only; browse and search must keep using [loadedSources].
  ///
  /// On TV, the QuickJS runtime may be empty (loadAll is skipped to avoid
  /// freezing the boot), so we also pull enabled entries from the
  /// [ProviderRegistry] and merge them in. The registry is the source of
  /// truth for what's installed+enabled; the runtime is just a cache of
  /// what's currently loaded.
  /// Cached answer for [pickableSources], and the fingerprint it was built
  /// from. See the getter.
  List<({EntityId id, String name})>? _pickableCache;
  int? _pickableKey;

  /// Everything [pickableSources] reads, in a form that is cheap to compute.
  ///
  /// Hashes the source IDS of each ecosystem, not their counts. Counts look
  /// tempting — they are already in memory — but disabling one CloudStream
  /// source and enabling another leaves the count identical while the list
  /// changes, and the cache would then hide a source until restart. Hashing
  /// ids walks the same lists without building records, running [_named] over
  /// 200+ entries, or touching the registry box.
  ///
  /// The registry is the exception: reading it means a Hive read plus a JSON
  /// parse per entry, which is the single most expensive part of the getter.
  /// It contributes its write revision instead — which catches enable/disable
  /// as well, since that is a write like any other.
  int get _pickableFingerprint => Object.hashAll([
    Object.hashAll(_manager.all.map((p) => p.sourceId)),
    Object.hashAll(_csManager.enabled.map((p) => p.sourceId)),
    Object.hashAll(_aniManager.all.map((p) => p.sourceId)),
    Object.hashAll(_mihonManager.all.map((p) => p.sourceId)),
    Object.hashAll(_tsundokuManager.all.map((p) => p.sourceId)),
    Object.hashAll(_ireaderManager.all.map((p) => p.sourceId)),
    Object.hashAll(_kotatsuManager.all.map((p) => p.sourceId)),
    Object.hashAll(_lnrManager?.installedSources.map((s) => s.id) ?? const []),
    _mangayomiManager?.revision ?? 0,
    sl.isRegistered<StremioManager>() ? sl<StremioManager>().revision : 0,
    _nuvio?.revision ?? 0,
    _seanime?.revision ?? 0,
    _shosetsu?.revision ?? 0,
    _hayase?.revision ?? 0,
    // Both NSFW prefs filter the list, so a toggle has to invalidate it.
    _prefs.showNsfwAniyomi,
    _prefs.nsfwSources,
    sl.isRegistered<ProviderRegistry>() ? sl<ProviderRegistry>().revision : 0,
  ]);

  List<({EntityId id, String name})> get pickableSources {
    // Memoised because this is on the source matcher's hot path: it is called
    // once per candidate lookup, and a home reload (what the Cloudflare
    // "solve" button triggers) ran it TWELVE times inside one 30ms frame with
    // 214 sources installed — enumerating five ecosystems and re-reading the
    // registry box each time, all on the UI thread. That is the freeze.
    final key = _pickableFingerprint;
    final hit = _pickableCache;
    if (hit != null && key == _pickableKey) return hit;

    final raw = _rawSources(narrowByLang: false);

    // ── Registry supplement (TV: loadAll skipped, runtime empty) ──
    // One slot per sourceId in the JS runtime — two repos can both install
    // `hianime`, but only one can be live. Without dedupe the priority
    // screen (and anything else keyed on id) crashes on duplicate keys.
    final registryCandidates = <({EntityId id, String name, String? lang})>[
      if (sl.isRegistered<ProviderRegistry>())
        for (final entry in sl<ProviderRegistry>().getAll())
          if (entry.enabled)
            (
              id: EntityId(entry.name),
              name: (entry.displayName.isNotEmpty
                  ? entry.displayName
                  : entry.name),
              lang: null,
            ),
    ];
    // Raw wins over registry; raw's own duplicates are _named's job.
    final registryOnly = appendDeduped(raw, registryCandidates, (s) => s.id);
    final merged = [...raw, ...registryOnly];
    final named = _named(merged);
    ErrorReporting.debug(
      '[source-repo] pickableSources · '
      'js=${_manager.all.length} cs=${_csManager.enabled.length} '
      'ani=${_aniManager.all.length} mihon=${_mihonManager.all.length} '
      'lnr=${_lnrManager?.installedSources.length ?? 0} '
      'registrySupplement=${registryOnly.length} '
      '→ ${named.length} pickable (rebuilt)',
    );
    _pickableKey = key;
    return _pickableCache = named;
  }

  @override
  List<({EntityId id, String name})> get loadedSources =>
      _named(_rawLoadedSources);

  /// Disambiguates same-named sources by appending their language code.
  ///
  /// Also collapses duplicate ids (first wins). Multi-language Mihon/Aniyomi
  /// extensions use distinct ids per language, so those still all appear —
  /// this only drops true same-id collisions (two registry installs of one
  /// JS sourceId, etc.).
  List<({EntityId id, String name})> _named(
    List<({EntityId id, String name, String? lang})> raw,
  ) {
    final counts = <String, int>{};
    for (final s in raw) {
      counts[s.name] = (counts[s.name] ?? 0) + 1;
    }
    // Counts above deliberately include duplicates (they decide the
    // language suffix); only the collapse itself is the primitive.
    return [
      for (final s in dedupeBy(raw, (s) => s.id))
        (
          id: s.id,
          name: (counts[s.name]! > 1 && (s.lang ?? '').isNotEmpty)
              ? '${s.name} (${s.lang!.toUpperCase()})'
              : s.name,
        ),
    ];
  }

  /// The user's enabled language codes for [T], or null when they've never
  /// configured them (or in tests where the prefs aren't registered). Null
  /// means "don't filter" — a language set is only ever applied because the
  /// user picked one, so an untouched install keeps every source it had.
  final MangaLangPrefs? _mangaLangs;
  final AnimeLangPrefs? _animeLangs;

  /// Source of time for this class's TTL caches (round 36 seam; the
  /// production default reads the wall clock exactly as before).
  final Clock _clock;

  /// The language set to filter by, mirroring what the sources screens do
  /// (`mihon_repo_tab.dart`): an unset preference falls back to the DEFAULTS,
  /// not to "no filtering". Getting this wrong is why choosing English on the
  /// sources screen still returned Telugu and Hebrew in search — that screen
  /// was showing the default set while the repo filtered by nothing.
  ///
  /// Null only when the prefs object itself is absent (tests), which keeps
  /// every existing test's source list untouched.
  Set<String>? _langsFor(LangPrefs? prefs) {
    if (prefs == null) return null;
    final set = prefs.enabled;
    if (set != null) return set;
    try {
      return defaultSourceLangs();
    } catch (_) {
      // defaultSourceLangs reads the platform locale, which needs a binding.
      return const {'en'};
    }
  }

  /// True when a source declaring [lang] should be used at all, given [enabled].
  /// `sourceLangVisible` already lets blank/`all`/unknown codes through, so a
  /// source can never be hidden with no way to bring it back.
  bool _langOk(String? lang, Set<String>? enabled) =>
      enabled == null || sourceLangVisible(lang ?? '', enabled);

  List<({EntityId id, String name, String? lang})> get _rawLoadedSources =>
      _rawSources(narrowByLang: true);

  /// [narrowByLang] false keeps sources the LANGUAGE preference would drop.
  /// Browse and search narrow by language so a multi-language extension does
  /// not fan a query across a dozen copies of itself. A per-title picker is
  /// the opposite situation: the user is choosing one source by hand, and an
  /// installed source missing from that list just reads as broken.
  List<({EntityId id, String name, String? lang})> _rawSources({
    required bool narrowByLang,
  }) => [
    if (sl.isRegistered<StremioManager>() &&
        sl<StremioManager>().enabled.isNotEmpty)
      (id: EntityId(stremioSourceId), name: 'Stremio', lang: null),
    ..._manager.all.map(
      (p) => (id: EntityId(p.sourceId), name: p.displayName, lang: null),
    ),
    // Only ENABLED CloudStream sources — a disabled source shouldn't be
    // searched (and skipping them trims the search fan-out).
    ..._csManager.enabled.map(
      (p) => (id: EntityId(p.sourceId), name: p.displayName, lang: null),
    ),
    // Aniyomi sources — NSFW entries filtered when the pref is off.
    ..._aniManager.all
        .where(
          (p) => aniyomiNsfwVisible(p, showNsfwAniyomi: _prefs.showNsfwAniyomi),
        )
        .map(
          (p) => (
            id: EntityId(p.sourceId),
            name: p.displayName,
            lang: p is AniyomiProvider ? p.info.lang : null,
          ),
        )
        .where((s) => !narrowByLang || _langOk(s.lang, _langsFor(_animeLangs))),
    // Mihon manga sources. There is no Mihon-specific NSFW pref, so these
    // reuse the general "show NSFW sources" toggle rather than inventing a
    // third one — same default (off), so an 18+ manga source stays hidden
    // until the user opts in, exactly like every other NSFW source.
    ..._mihonManager.all
        .where((p) => !p.info.nsfw || _prefs.nsfwSources)
        .map((p) => (id: EntityId(p.sourceId), name: p.displayName, lang: p.info.lang))
        // A multi-language extension installs one source PER language, so
        // installing MangaDex registered a dozen of them and search queried
        // every one — Hebrew results for a user who'd chosen English. The
        // sources screen already filtered its list this way; the source list
        // that actually gets searched never did.
        .where((s) => !narrowByLang || _langOk(s.lang, _langsFor(_mangaLangs))),
    // Tsundoku novel DEX sources: same general 18+ toggle as Mihon,
    // default off, including in search (this list feeds search).
    ..._tsundokuManager.all
        .where((p) => !p.info.nsfw || _prefs.nsfwSources)
        .map((p) => (id: EntityId(p.sourceId), name: p.displayName, lang: p.info.lang))
        .where((s) => !narrowByLang || _langOk(s.lang, _langsFor(_mangaLangs))),
    // IReader novel DEX sources: same 18+ toggle, default off,
    // including in search (this list feeds search), ronde 54.
    ..._ireaderManager.all
        .where((p) => !p.info.nsfw || _prefs.nsfwSources)
        .map((p) => (id: EntityId(p.sourceId), name: p.displayName, lang: p.info.lang))
        .where((s) => !narrowByLang || _langOk(s.lang, _langsFor(_mangaLangs))),
    // Kotatsu plugin manga sources (ronde 57): enabled per
    // source in the manager, same 18+ toggle default off,
    // including in search (this list feeds search).
    ..._kotatsuManager.all
        .where((p) => !p.info.nsfw || _prefs.nsfwSources)
        .map((p) => (id: EntityId(p.sourceId), name: p.displayName, lang: p.info.lang))
        .where((s) => !narrowByLang || _langOk(s.lang, _langsFor(_mangaLangs))),
    // LNReader novel sources — already `{id, name}` shaped, straight from
    // stored plugin meta (no NSFW concept for these yet).
    if (_lnrManager != null)
      ..._lnrManager.installedSources.map(
        (s) => (id: s.id, name: s.name, lang: null),
      ),
    if (_mangayomiManager != null)
      ..._mangayomiManager.all
          .where((p) => !p.source.isNsfw || _prefs.nsfwSources)
          .map(
            (p) =>
                (id: EntityId(p.sourceId), name: p.displayName, lang: p.source.language),
          ),
    // Nuvio scrapers the user switched on. Manifests carry no NSFW
    // flag, so no toggle filters these (the tile says 18+ is
    // unmarked); only the user's own per-scraper switch and the
    // master switch gate them, both inside the manager.
    if (_nuvio != null)
      ..._nuvio!.installedSources.map(
        (s) => (id: s.id, name: s.name, lang: null),
      ),
    // Seanime extensions the user switched on. Adult-flagged
    // ones are gated inside the manager by the same 18+ toggle
    // (it reads the pref through its injected callback).
    if (_seanime != null)
      ..._seanime!.installedSources.map(
        (s) => (id: s.id, name: s.name, lang: null),
      ),
    // Shosetsu extensions the user switched on. The index has
    // no 18+ flag; adult-signalled names are gated inside the
    // manager by the same 18+ toggle (ronde 56).
    if (_shosetsu != null)
      ..._shosetsu!.installedSources.map(
        (s) => (id: s.id, name: s.name, lang: null),
      ),
    // Hayase torrent extensions the user switched on.
    // Adult-flagged ones are gated inside the manager by the
    // same 18+ toggle; non-Android installs list none.
    if (_hayase != null)
      ..._hayase!.installedSources.map(
        (s) => (id: s.id, name: s.name, lang: null),
      ),
  ];

  /// Base site URL for a source. For Mihon/Aniyomi/LNReader this turns a
  /// RELATIVE item URL into an absolute web link. CloudStream/JS items are
  /// already absolute, so this is never prepended to one of THOSE — it only
  /// exists there so the Cloudflare-solve / open-in-browser actions (which
  /// need a URL, not an item) have one to work with. Both gate on
  /// `.isNotEmpty`, so a source with no known site simply hides the actions
  /// rather than offering a control that can't work.
  String baseUrlFor(SourceId sourceId) {
    // A domain the user set by hand outranks whatever the extension reports —
    // that's the whole point of setting one (see [SourceDomainOverrides]).
    final override = _domainOverride(sourceId);
    if (override != null) return override;
    // Mihon stores `SManga.url` as a path for the same reason Aniyomi does
    // (the native side requests `baseUrl + manga.url`), so a manga item needs
    // the same relative→absolute treatment before it can be shared/opened.
    final m = _mihonManager.get(sourceId);
    if (m != null) return m.info.baseUrl;
    final ts = _tsundokuManager.get(sourceId);
    if (ts != null) return ts.info.baseUrl;
    final ir = _ireaderManager.get(sourceId);
    if (ir != null) return ir.info.baseUrl;
    final ko = _kotatsuManager.get(sourceId);
    if (ko != null) return ko.info.baseUrl;
    // LNReader chapter urls are paths too (resolved against the plugin's
    // `site`), same rationale as Mihon above.
    final l = _lnrManager?.get(sourceId);
    if (l != null) return l.site;
    // Shosetsu: the extension's declared baseURL, once its
    // metadata is cached; empty before first load (ronde 56).
    final sh = _shosetsu?.get(sourceId);
    if (sh != null) {
      return _shosetsu?.metadataFor(sh.repo.key, sh.script.id)?['baseURL']
              ?.toString() ??
          '';
    }
    final mg = _mangayomiManager?.get(sourceId);
    if (mg != null) return mg.source.baseUrl.toString();
    final a = _aniManager.get(sourceId);
    if (a is AniyomiProvider) return a.info.baseUrl;
    // CloudStream plugins declare their own site as `MainAPI.mainUrl`. Their
    // item urls are already absolute (unlike the three above), so this value
    // is used only for the Cloudflare/browser actions, never for turning an
    // item url into an absolute one.
    final c = _csManager.get(sourceId);
    return c is CloudStreamProvider ? c.mainUrl : '';
  }

  /// The url to actually TARGET when the user asks to solve Cloudflare for
  /// [sourceId] — [baseUrlFor] stays the synchronous, cached value the
  /// picker shield's sync visibility check and "open in browser" already
  /// depend on; this is the one callers should await right before opening
  /// the solve WebView.
  ///
  /// Order of preference:
  ///  1. A host [CfSolveNeeded] actually saw hit a challenge for this source
  ///     — the freshest signal there is.
  ///  2. For CloudStream, the plugin's CURRENT `MainAPI.mainUrl`, read fresh
  ///     off the loaded native provider (see [csPluginLiveMainUrl]). A
  ///     plugin rewrites `mainUrl` in place once it resolves its live domain
  ///     (e.g. by fetching a redirect list at runtime), so the snapshot a
  ///     [CloudStreamProvider] carries — captured once when the source was
  ///     listed — can point at a domain the plugin has already moved off.
  ///  3. [baseUrlFor]'s cached listing value — stale is still better than
  ///     nothing when the plugin isn't loaded right now.
  ///
  /// Null when none of those is usable — callers must hide the solve action
  /// rather than open a url that can't be solved.
  Future<String?> cfSolveTargetFor(SourceId sourceId) async {
    // Ahead of every derived value: the user set this precisely because the
    // derived ones were wrong.
    final override = _domainOverride(sourceId);
    if (override != null) return override;
    final flagged = CfSolveNeeded.urlFor(sourceId);
    if (flagged != null && flagged.isNotEmpty) return flagged;
    final c = _csManager.get(sourceId);
    if (c is CloudStreamProvider) {
      final live = await csPluginLiveMainUrl(c.hostKey);
      if (live != null && live.isNotEmpty) return live;
    }
    final cached = baseUrlFor(sourceId);
    return cached.nullIfEmpty;
  }

  /// The user's own domain for [sourceId], or null. Read through the locator
  /// rather than the constructor so the many `implements SourceRepository`
  /// fakes don't all have to grow a parameter; guarded on registration so a
  /// test that never registers the store behaves exactly as before.
  String? _domainOverride(SourceId sourceId) =>
      sl.isRegistered<SourceDomainOverrides>()
      ? sl<SourceDomainOverrides>().get(sourceId)
      : null;

  /// Best-effort language code for a source (e.g. "en"), or null when the
  /// ecosystem doesn't report one. Only Aniyomi and Mihon carry a declared
  /// language today (mirrors [_rawSources] above, which does the same lang:
  /// null for CloudStream/JS/LNReader) — used for display only (the browse
  /// screen's identity tags), never for the language-filtering this class
  /// already does elsewhere.
  String? languageFor(SourceId sourceId) {
    final a = _aniManager.get(sourceId);
    if (a is AniyomiProvider) return a.info.lang.nullIfEmpty;
    final m = _mihonManager.get(sourceId);
    if (m != null) return m.info.lang.nullIfEmpty;
    final ts = _tsundokuManager.get(sourceId);
    if (ts != null) return ts.info.lang.nullIfEmpty;
    final ir = _ireaderManager.get(sourceId);
    if (ir != null) return ir.info.lang.nullIfEmpty;
    final ko = _kotatsuManager.get(sourceId);
    if (ko != null) return ko.info.lang.nullIfEmpty;
    final mg = _mangayomiManager?.get(sourceId);
    if (mg != null) {
      return mg.source.language.nullIfEmpty;
    }
    final sh = _shosetsu?.get(sourceId);
    if (sh != null) return sh.script.lang.nullIfEmpty;
    return null;
  }

  /// The ecosystem a source id belongs to, in the same words the picker uses.
  /// Null for the app's own JS providers — they are the unmarked default.
  static String? ecosystemTag(EntityId id) {
    if (_isCloudStream(id)) return 'CS';
    if (_isAniyomi(id)) return 'Ani';
    if (_isMihon(id)) return 'Mihon';
    if (_isTsundoku(id)) return 'Tsundoku';
    if (_isIReader(id)) return 'IReader';
    if (_isKotatsu(id)) return 'Kotatsu';
    if (_isLnReader(id)) return 'LNReader';
    if (_isMangayomi(id)) return 'Mangayomi';
    if (_isNuvio(id)) return 'Nuvio';
    if (_isSeanime(id)) return 'Seanime';
    if (_isShosetsu(id)) return 'Shosetsu';
    if (_isHayase(id)) return 'Hayase';
    return null;
  }

  /// Human-friendly name for a source id (falls back to the id itself).
  @override
  String displayName(SourceId sourceId) {
    if (_isCloudStream(EntityId(sourceId))) {
      return _csManager.get(sourceId)?.displayName ?? sourceId;
    }
    if (_isAniyomi(EntityId(sourceId))) {
      return _aniManager.get(sourceId)?.displayName ?? sourceId;
    }
    if (_isMihon(EntityId(sourceId))) {
      return _mihonManager.get(sourceId)?.displayName ?? sourceId;
    }
    if (_isTsundoku(EntityId(sourceId))) {
      return _tsundokuManager.get(sourceId)?.displayName ?? sourceId;
    }
    if (_isIReader(EntityId(sourceId))) {
      return _ireaderManager.get(sourceId)?.displayName ?? sourceId;
    }
    if (_isKotatsu(EntityId(sourceId))) {
      return _kotatsuManager.get(sourceId)?.displayName ?? sourceId;
    }
    if (_isLnReader(EntityId(sourceId))) {
      return _lnrManager?.get(sourceId)?.displayName ?? sourceId;
    }
    if (_isMangayomi(EntityId(sourceId))) {
      return _mangayomiManager?.get(sourceId)?.displayName ?? sourceId;
    }
    if (_isStremio(EntityId(sourceId))) return 'Stremio';
    if (_isNuvio(EntityId(sourceId))) {
      return _nuvio?.displayNameFor(sourceId) ?? sourceId;
    }
    if (_isSeanime(EntityId(sourceId))) {
      return _seanime?.displayNameFor(sourceId) ?? sourceId;
    }
    if (_isShosetsu(EntityId(sourceId))) {
      return _shosetsu?.displayNameFor(sourceId) ?? sourceId;
    }
    if (_isHayase(EntityId(sourceId))) {
      return _hayase?.displayNameFor(sourceId) ?? sourceId;
    }
    return _manager.get(EntityId(sourceId))?.displayName ?? sourceId;
  }

  /// Returns true when [sourceId] resolves to an installed/enabled provider on
  /// this device. Read-only — does not affect resolution or health.
  /// CS ids use identity-compatible lookup ([resolveCompatible]); Aniyomi and JS
  /// ids use their respective manager registries.
  @override
  /// True when [sourceId] is installed and available for playback.
  ///
  /// On TV the QuickJS runtime may be empty (loadAll is skipped), so for JS
  /// providers we also check the [ProviderRegistry] — the registry is the
  /// source of truth for what's installed+enabled; the runtime is just a cache
  /// of what's currently loaded.
  bool hasSource(SourceId sourceId) {
    if (_isCloudStream(EntityId(sourceId))) {
      return _csManager.resolveCompatible(sourceId) != null;
    }
    if (_isAniyomi(EntityId(sourceId))) {
      return _aniManager.get(sourceId) != null;
    }
    if (_isMihon(EntityId(sourceId))) {
      return _mihonManager.get(sourceId) != null;
    }
    if (_isTsundoku(EntityId(sourceId))) {
      return _tsundokuManager.get(sourceId) != null;
    }
    if (_isIReader(EntityId(sourceId))) {
      return _ireaderManager.get(sourceId) != null;
    }
    if (_isKotatsu(EntityId(sourceId))) {
      return _kotatsuManager.get(sourceId) != null;
    }
    if (_isLnReader(EntityId(sourceId))) {
      return _lnrManager?.get(sourceId) != null;
    }
    if (_isMangayomi(EntityId(sourceId))) {
      return _mangayomiManager?.get(sourceId) != null;
    }
    if (_isStremio(EntityId(sourceId))) {
      return sl.isRegistered<StremioProvider>() &&
          sl.isRegistered<StremioManager>() &&
          sl<StremioManager>().enabled.isNotEmpty;
    }
    if (_isNuvio(EntityId(sourceId))) {
      return _nuvio?.hasSource(sourceId) ?? false;
    }
    if (_isSeanime(EntityId(sourceId))) {
      return _seanime?.hasSource(sourceId) ?? false;
    }
    if (_isShosetsu(EntityId(sourceId))) {
      return _shosetsu?.hasSource(sourceId) ?? false;
    }
    if (_isHayase(EntityId(sourceId))) {
      return _hayase?.hasSource(sourceId) ?? false;
    }
    // JS provider: check runtime first, then registry (TV: runtime may be
    // empty because loadAll was skipped).
    if (_manager.get(EntityId(sourceId)) != null) return true;
    if (sl.isRegistered<ProviderRegistry>()) {
      final entry = sl<ProviderRegistry>().entryFor(sourceId);
      if (entry != null && entry.enabled) return true;
    }
    return false;
  }

  /// Loads an installed JS provider on demand when its runtime isn't ready.
  /// Non-JS sources (CS/Aniyomi/etc.) use their native managers.
  ///
  /// Returns true if the provider is now available (was already loaded or
  /// loaded successfully). Returns false on timeout or failure — callers
  /// should skip the source.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async {
    if (_isCloudStream(EntityId(sourceId)) ||
        _isAniyomi(EntityId(sourceId)) ||
        _isMihon(EntityId(sourceId)) ||
        _isTsundoku(EntityId(sourceId)) ||
        _isIReader(EntityId(sourceId)) ||
        _isKotatsu(EntityId(sourceId)) ||
        _isLnReader(EntityId(sourceId)) ||
        _isMangayomi(EntityId(sourceId)) ||
        _isStremio(EntityId(sourceId)) ||
        _isNuvio(EntityId(sourceId)) ||
        _isSeanime(EntityId(sourceId)) ||
        _isShosetsu(EntityId(sourceId)) ||
        _isHayase(EntityId(sourceId))) {
      return true; // non-JS sources are always available
    }
    if (_manager.get(EntityId(sourceId)) != null) return true; // already loaded
    if (!sl.isRegistered<ProviderRegistry>()) return false;
    try {
      return await sl<ProviderRegistry>().ensureRuntimeLoaded(sourceId);
    } catch (e) {
      ErrorReporting.debug('ensureSourceLoaded failed for $sourceId: $e', context: 'source-repo');
      return false;
    }
  }

  /// Resolves the provider for a per-call [id], falling back to the active
  /// source when [id] is null. Lets cross-source items (Continue Watching,
  /// My List, etc.) route to their OWN provider instead of the active one.
  /// CloudStream ids (`cs:<name>`) route to the native plugin host; Aniyomi
  /// ids (`ani:<id>`) route to the Aniyomi manager; all others go to the JS
  /// runtime.
  BaseProvider _providerFor(EntityId? id) {
    final resolved = id ?? _active.state;
    // CloudStream ids carry a `@version@repoTag` suffix that differs between
    // installs, so resolve by provider IDENTITY (exact id first) — otherwise a
    // Watch Together room created on one device can't open on another that has
    // the same provider from a different repo/version.
    final BaseProvider? p;
    if (_isCloudStream(EntityId(resolved))) {
      p = _csManager.resolveCompatible(SourceId(resolved));
    } else if (_isAniyomi(EntityId(resolved))) {
      p = _aniManager.get(SourceId(resolved));
    } else if (_isMihon(EntityId(resolved))) {
      p = _mihonManager.get(SourceId(resolved));
    } else if (_isTsundoku(EntityId(resolved))) {
      p = _tsundokuManager.get(SourceId(resolved));
    } else if (_isIReader(EntityId(resolved))) {
      p = _ireaderManager.get(SourceId(resolved));
    } else if (_isKotatsu(EntityId(resolved))) {
      p = _kotatsuManager.get(SourceId(resolved));
    } else if (_isLnReader(EntityId(resolved))) {
      p = _lnrManager?.get(SourceId(resolved));
    } else if (_isMangayomi(EntityId(resolved))) {
      p = _mangayomiManager?.get(SourceId(resolved));
    } else if (_isStremio(EntityId(resolved))) {
      p = sl.isRegistered<StremioProvider>() ? sl<StremioProvider>() : null;
    } else if (_isNuvio(EntityId(resolved))) {
      p = _nuvio?.get(SourceId(resolved));
    } else if (_isSeanime(EntityId(resolved))) {
      p = _seanime?.get(SourceId(resolved));
    } else if (_isShosetsu(EntityId(resolved))) {
      p = _shosetsu?.get(SourceId(resolved));
    } else if (_isHayase(EntityId(resolved))) {
      p = _hayase?.get(SourceId(resolved));
    } else {
      p = _manager.get(EntityId(resolved));
    }
    if (p == null) {
      // Coded contract error (R28); AdapterException extends StateError
      // with the same message, so existing handling is unchanged.
      throw AdapterException(
        kind: AdapterKind.ofSourceId(resolved),
        code: AdapterErrorCode.notLoaded,
        operation: 'resolve',
        message: 'Provider not loaded: $resolved',
      );
    }
    return p;
  }

  /// [_providerFor], but gives a JS provider that is not in the runtime yet a
  /// chance to load before we give up on it.
  ///
  /// [ensureSourceLoaded] returns straight away for loaded providers and
  /// native sources. Home and title opening also work while the phone warms
  /// the remaining JS providers in the background.
  ///
  /// A source that still will not load falls through to [_providerFor] and
  /// throws exactly as it did before.
  Future<BaseProvider> _providerReady(EntityId? id) async {
    final resolved = id ?? _active.state;
    await ensureSourceLoaded(SourceId(resolved));
    return _providerFor(EntityId(resolved));
  }

  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
    SourceId? sourceId,
  }) async {
    final provider = await _providerReady(EntityId.fromNullable(sourceId));
    return guardAdapterCall(
      kind: AdapterKind.ofSourceId(provider.sourceId),
      operation: 'popular',
      call: () => provider.popular(
        category: category,
        dateRange: dateRange,
        page: page,
      ),
    );
  }

  /// CloudStream-style Home: the active provider's own named rows. When the
  /// provider defines `getHome` we render exactly what it returns (empty rows
  /// dropped). When it doesn't, we synthesize the legacy three rows from
  /// [popular] so older providers keep working. Each underlying fetch is
  /// fail-safe — one broken row never kills the others.
  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    final provider = await _providerReady(EntityId.fromNullable(sourceId));

    final sections = await provider.getHome(category: category);
    if (sections != null) {
      return sections.where((s) => s.items.isNotEmpty).toList();
    }

    // Fallback for providers without getHome. A broken row degrades to
    // empty, but never silently: the coded adapter error is logged the
    // same way for every ecosystem (R28).
    Future<List<MediaItem>> row(int days) => provider
        .popular(category: category, dateRange: days)
        .catchError((Object e) {
          ErrorReporting.debug(
            'home fallback row ${days}d failed '
            '[${classifyAdapterError(e).wire}] '
            '${AdapterKind.ofSourceId(provider.sourceId).name}: $e',
            context: 'source-repo',
          );
          return <MediaItem>[];
        });
    final results = await Future.wait([row(1), row(30), row(0)]);
    final fallback = <HomeSection>[
      HomeSection(title: 'Trending Now', items: results[0]),
      HomeSection(title: 'Popular This Month', items: results[1]),
      HomeSection(title: 'All-Time Favorites', items: results[2]),
    ];
    return fallback.where((s) => s.items.isNotEmpty).toList();
  }

  /// Fetches the next [page] of a paginable Home row (the "See all" grid's
  /// infinite scroll), routing on [BrowseMore.kind]:
  ///   * `ani_popular` → the Aniyomi/JS provider's `popular(page:)`
  ///   * `ani_latest`  → the Aniyomi provider's `latest(page:)`
  ///   * `mihon_popular` → the Mihon manga provider's `popular(page:)`
  ///   * `mihon_latest`  → the Mihon manga provider's `latest(page:)`
  ///   * `lnr_popular` → the LNReader novel provider's `popular(page:)`
  ///   * `cs_mainpage` → the CloudStream provider's `browseMainPage(id, page)`
  ///   * `js_home`    → a JS provider's `getHomePage(rowId, page)`
  ///
  /// Never throws — any failure (unknown kind, wrong provider type, provider
  /// error) degrades to an empty list so the caller just stops the scroll.
  Future<List<MediaItem>> browseMore(BrowseMore more, int page) async {
    try {
      if (more.kind == 'stremio_catalog') {
        if (!sl.isRegistered<StremioProvider>()) return const [];
        final raw = more.categoryId;
        if (raw == null) return const [];
        final handle = jsonDecode(raw) as Map;
        return await sl<StremioProvider>().catalogPage(
          installationId: InstallationId(handle['i'] as String),
          type: handle['t'] as String,
          catalogId: CatalogId(handle['c'] as String),
          page: page,
        );
      }
      final p = await _providerReady(EntityId(more.sourceId));
      return switch (more.kind) {
        'ani_popular' => p.popular(page: page),
        'ani_latest' =>
          p is AniyomiProvider ? p.latest(page: page) : const [],
        'mihon_popular' => p.popular(page: page),
        'mihon_latest' =>
          p is MihonProvider ? p.latest(page: page) : const [],
        'tsun_popular' => p.popular(page: page),
        'tsun_latest' =>
          p is TsundokuProvider ? p.latest(page: page) : const [],
        'iread_popular' => p.popular(page: page),
        'iread_latest' =>
          p is IReaderProvider ? p.latest(page: page) : const [],
        'kota_popular' => p.popular(page: page),
        'kota_latest' =>
          p is KotatsuProvider ? p.latest(page: page) : const [],
        'lnr_popular' => p.popular(page: page),
        'shos_popular' => p.popular(page: page),
        'mg_popular' => p.popular(page: page),
        'mg_latest' =>
          p is MangayomiProvider ? p.latest(page: page) : const [],
        'cs_mainpage' =>
          (p is CloudStreamProvider && more.categoryId != null)
              ? p.browseMainPage(more.categoryId!, page)
              : const [],
        'js_home' =>
          (p is JsProvider && more.categoryId != null)
              ? p.getHomePage(RowId(more.categoryId!), page)
              : const [],
        _ => const [],
      };
    } catch (e) {
      // Never-throws contract kept; the failure is coded + logged
      // uniformly instead of swallowed (R28).
      ErrorReporting.debug(
        'browseMore ${more.kind} failed '
        '[${classifyAdapterError(e).wire}] '
        '${AdapterKind.ofSourceId(more.sourceId).name}: $e',
        context: 'source-repo',
      );
      return const [];
    }
  }

  @override
  Future<List<MediaItem>> search(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    final provider = await _providerReady(EntityId.fromNullable(sourceId));
    return guardAdapterCall(
      kind: AdapterKind.ofSourceId(provider.sourceId),
      operation: 'search',
      call: () => provider.search(query, 1, category: category),
    );
  }

  /// Status-reporting search for the source-health feature (search ordering +
  /// the "Test sources" screen). Unlike [search] it surfaces whether a source
  /// FAILED vs simply returned nothing, so the caller can record health
  /// correctly (empty-without-error is ALIVE, only error/timeout is dead).
  ///
  ///  - `outcome` is one of [SourceOutcome] (ok / empty / timeout / blocked /
  ///    error). It NEVER throws — failures are mapped to an outcome.
  ///  - For JS providers, [BaseProvider.search] throws on error (caught here);
  ///    an empty list is reported as [SourceOutcome.empty].
  ///  - For CloudStream sources it routes to [CloudStreamProvider.searchWithStatus]
  ///    (native `searchStatus`), which distinguishes timeout/error from empty.
  ///  - For Aniyomi sources, [filtersJson] (when non-null) is forwarded to the
  ///    provider so the native bridge can apply the user's filter selection.
  ///    CloudStream and JS paths never receive it.
  ///  - Mihon manga sources forward [filtersJson] the same way (their bridge
  ///    takes the identical `filters` argument).
  ///
  /// CF suppression is reused automatically: JS search goes through the
  /// provider-manager `search` path (suppresses the solver) and CS search goes
  /// through native `searchStatus` (bumps `CfClearance.searchDepth`).
  /// [cache] opts this call into the short-TTL search cache + in-flight dedup
  /// (see [_searchCache]). Off by default so probes/tests and filter-apply always
  /// hit the network fresh; the cross-source search fan-out passes `cache: true`.
  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) {
    final resolved = sourceId ?? _active.state;
    if (!cache) {
      return _searchStatusUncached(
        query,
        category: category,
        sourceId: SourceId(resolved),
        filtersJson: filtersJson,
        page: page,
      );
    }
    final key = _searchKey(SourceId(resolved), query, category, filtersJson, page);
    final hit = _searchCache.get(key);
    if (hit != null) return Future.value(hit);
    // Share an already-running fetch for this key.
    return _searchInflight.run(
      key,
      () => _searchStatusUncached(
        query,
        category: category,
        sourceId: SourceId(resolved),
        filtersJson: filtersJson,
        page: page,
      ).then((res) {
        // Cache only successful outcomes so a transient failure isn't remembered.
        if (res.outcome == SourceOutcome.ok ||
            res.outcome == SourceOutcome.empty) {
          _searchCache.put(key, (items: res.items, outcome: res.outcome));
        }
        return res;
      }),
    );
  }

  Future<({List<MediaItem> items, SourceOutcome outcome})>
  _searchStatusUncached(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    int page = 1,
  }) async {
    final resolved = sourceId ?? _active.state;
    try {
      if (_isCloudStream(EntityId(resolved))) {
        final p = _csManager.get(SourceId(resolved));
        if (p is! CloudStreamProvider) {
          return (items: const <MediaItem>[], outcome: SourceOutcome.error);
        }
        final r = await p.searchWithStatus(query);
        if (r.error != null) {
          return (items: r.items, outcome: _outcomeFromError(r.error!));
        }
        return (
          items: r.items,
          outcome: r.items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        );
      }
      final provider = await _providerReady(EntityId(resolved));
      final items = (_isAniyomi(EntityId(resolved)) && provider is AniyomiProvider)
          ? await provider.search(
              query,
              page,
              category: category,
              filtersJson: filtersJson,
            )
          : (_isMihon(EntityId(resolved)) && provider is MihonProvider)
          ? await provider.search(
              query,
              page,
              category: category,
              filtersJson: filtersJson,
            )
          : (_isTsundoku(EntityId(resolved)) && provider is TsundokuProvider)
          ? await provider.search(
              query,
              page,
              category: category,
              filtersJson: filtersJson,
            )

          : (_isIReader(EntityId(resolved)) && provider is IReaderProvider)
          ? await provider.search(
              query,
              page,
              category: category,
              filtersJson: filtersJson,
            )
          : (_isKotatsu(EntityId(resolved)) && provider is KotatsuProvider)
          ? await provider.search(
              query,
              page,
              category: category,
              filtersJson: filtersJson,
            )
          : (_isMangayomi(EntityId(resolved)) && provider is MangayomiProvider)
          ? await provider.search(
              query,
              page,
              category: category,
              filtersJson: filtersJson,
            )
          : await provider.search(query, page, category: category);
      return (
        items: items,
        outcome: items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
      );
    } catch (e) {
      return (items: const <MediaItem>[], outcome: _outcomeFromError(e));
    }
  }

  /// Returns the typed Aniyomi filter schema for [sourceId], or an empty list
  /// for non-Aniyomi sources or when the source has no filters.
  Future<List<AniyomiFilter>> aniFilters(SourceId sourceId) async {
    if (!_isAniyomi(EntityId(sourceId))) return const [];
    final p = _providerFor(EntityId(sourceId));
    return p is AniyomiProvider ? p.getFilters() : const [];
  }

  Future<List<Map<String, dynamic>>> mangayomiFilters(SourceId sourceId) async {
    final provider = _mangayomiManager?.get(sourceId);
    if (provider == null) return const [];
    try {
      return await provider.getFilters();
    } catch (_) {
      return const [];
    }
  }

  /// Mihon twin of [aniFilters] — the typed manga filter schema for [sourceId],
  /// or an empty list for non-Mihon sources / sources with no filters. Separate
  /// method (and a separate `MihonFilter` type) rather than a shared one, per
  /// spec Decision 3: the anime path never changes for a manga change.
  Future<List<MihonFilter>> mihonFilters(SourceId sourceId) async {
    if (!_isMihon(EntityId(sourceId)) &&
        !_isTsundoku(EntityId(sourceId)) &&
        !_isKotatsu(EntityId(sourceId)) &&
        !_isIReader(EntityId(sourceId))) {
      return const [];
    }
    final p = _providerFor(EntityId(sourceId));
    if (p is MihonProvider) return p.getFilters();
    if (p is TsundokuProvider) return p.getFilters();
    if (p is IReaderProvider) return p.getFilters();
    if (p is KotatsuProvider) return p.getFilters();
    return const [];
  }

  /// Health outcome for an adapter failure, via the uniform coded
  /// contract (R28): typed errors classify by type, native error
  /// strings (CloudStream) by the same message fallback. Timeout and
  /// Cloudflare-block keep their distinct health marks; everything else
  /// is a plain error, exactly as the old string match behaved.
  static SourceOutcome _outcomeFromError(Object error) =>
      switch (classifyAdapterError(error)) {
        AdapterErrorCode.timeout => SourceOutcome.timeout,
        AdapterErrorCode.cloudflareBlocked => SourceOutcome.blocked,
        _ => SourceOutcome.error,
      };

  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    // A source detail arrives whole — there is no slow second half to skip
    // ahead of, so this is accepted for the interface and never called.
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) async {
    final sw = Stopwatch()..start();
    final sid = sourceId ?? _active.state;
    ErrorReporting.info(
      'source fetch start sourceId=$sid url=$url', context: 'detail',
    );
    try {
      final p = await _providerReady(EntityId.fromNullable(sourceId));
      // Only the JS providers share the serialized call queue this is meant to
      // unblock; the native ecosystems each run their own calls, so there is
      // nothing for them to wait behind and nothing to pass on.
      final d = p is JsProvider
          ? await p.getDetail(url, category: category, abandoned: abandoned)
          : await p.getDetail(url, category: category);
      ErrorReporting.info(
        '[detail] source fetch done title="${d.title}" eps=${d.episodes.length} '
        '${sw.elapsedMilliseconds}ms',
      );
      // Providers disagree on order (Aniyomi/Tachiyomi extensions are
      // newest-first); the toggle only flips, so normalize here, once.
      final ordered = normalizeEpisodeOrder(d.episodes);
      return identical(ordered, d.episodes) ? d : d.copyWith(episodes: ordered);
    } catch (e, st) {
      ErrorReporting.error(
        '[detail] source fetch failed ${sw.elapsedMilliseconds}ms: $e');
      ErrorReporting.logError(e, st);
      rethrow;
    }
  }

  /// Drop the native source HTTP cache (Mihon/Aniyomi) so a subsequent fetch is
  /// fresh — used by pull-to-refresh. No-op on platforms/sources without it.
  @override
  Future<void> clearHttpCache() => clearMihonHttpCache();

  @override
  Future<List<Episode>> episodes(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
  }) async => normalizeEpisodeOrder(
    await (await _providerReady(EntityId.fromNullable(sourceId))).getEpisodes(url, category: category),
  );

  /// The links resolved SO FAR for [episodeUrl], plus whether more may arrive.
  ///
  /// A fast [sources] call returns on the first usable link while the native
  /// resolve keeps running, so mirrors needing an extra round-trip land shortly
  /// afterwards. This reads that growing set without starting any work.
  ///
  /// CloudStream sources only — every other provider resolves in one shot, so
  /// there is nothing to poll. Those (and any failure) report `done: true` with
  /// no sources, which tells a caller to simply stop asking.
  @override
  Future<({List<VideoSource> sources, bool done})> polledSources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
  }) async {
    final provider = _providerFor(EntityId.fromNullable(sourceId));
    if (provider is! CloudStreamProvider) {
      return (sources: const <VideoSource>[], done: true);
    }
    try {
      return await provider.pollVideoSources(episodeUrl);
    } catch (_) {
      // Never surfaced: the caller already has a playable list.
      return (sources: const <VideoSource>[], done: true);
    }
  }

  /// Resolve playable sources. [fast] (playback) returns as soon as the first
  /// link(s) are ready; downloads leave it false to get every mirror. A fast
  /// call reuses a fresh [prefetch] for the same episode when one exists.
  ///
  /// This is the EXPLICIT path: consuming a speculative entry promotes
  /// it, so a later prefetch cancel cannot drop what Play itself used.
  /// In incognito a speculative entry is never consumed at all — it is
  /// dropped and the episode resolves fresh for the tap that asked.
  @override
  Future<List<VideoSource>> sources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
    bool fast = false,
  }) async {
    if (!fast) {
      return (await _providerReady(
        EntityId.fromNullable(sourceId),
      )).getVideoSources(episodeUrl, fast: fast);
    }
    return _fastSources(episodeUrl, sourceId: sourceId, speculative: false);
  }

  /// Speculative twin of the fast [sources] path, for Detail prefetch.
  ///
  /// Everything it caches is marked as a guess: [cancelPrefetch] drops
  /// it (including a result still in flight when the cancel lands),
  /// while an explicit Play consumption promotes it out of guesshood.
  /// Fail-closed in incognito: no resolve, no cache write.
  Future<List<VideoSource>> sourcesSpeculative(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
  }) {
    if (IncognitoMode.on) return Future.value(const []);
    final key = _prefetchKey(WebUrl(episodeUrl), sourceId);
    final pending = _speculativeFast[key];
    if (pending?.future != null) {
      // The same guess is already in the air (or was cancelled
      // underneath it): revive and join it instead of duplicating
      // the resolve.
      pending!.cancelled = false;
      return pending.future!;
    }
    // Registered BEFORE the first await inside [_fastSources]: a
    // cancel landing while the provider is still loading — or while
    // a prefetch entry is being consumed — must find this state and
    // tombstone it, or the late result would refill the cache the
    // cancel just cleared.
    final state = _SpeculativeFastState();
    _speculativeFast[key] = state;
    final future = _fastSources(
      episodeUrl,
      sourceId: sourceId,
      speculative: true,
      state: state,
    );
    state.future = future;
    unawaited(
      future.then<void>(
        (_) => _forgetSpeculativeFast(key, state),
        onError: (_) => _forgetSpeculativeFast(key, state),
      ),
    );
    return future;
  }

  void _forgetSpeculativeFast(String key, _SpeculativeFastState state) {
    if (identical(_speculativeFast[key], state)) {
      _speculativeFast.remove(key);
    }
  }

  Future<List<VideoSource>> _fastSources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
    required bool speculative,
    _SpeculativeFastState? state,
  }) async {
    final key = _prefetchKey(WebUrl(episodeUrl), sourceId);
    // A guess cancelled (or incognito-flipped) underneath this call
    // must neither refill the cache nor hand its streams on — unless
    // an explicit Play join promoted it meanwhile, in which case it
    // is the viewer's own resolve now.
    bool dropped() =>
        speculative &&
        !(state?.promoted ?? false) &&
        ((state?.cancelled ?? false) || IncognitoMode.on);
    if (speculative && IncognitoMode.on) return const [];
    if (!speculative) {
      // Explicit Play landing while a guess for this episode is
      // still in its pre-lookup window promotes that guess
      // synchronously, before any await: whatever it caches from
      // here is the viewer's own. Incognito never promotes — it
      // tombstones the guess instead.
      final pending = _speculativeFast[key];
      if (pending != null) {
        if (IncognitoMode.on) {
          if (!pending.promoted) pending.cancelled = true;
        } else {
          pending.promoted = true;
          pending.cancelled = false;
        }
      }
    }
    if (speculative) {
      // A guess cancelled through [prefetchAndWait] parked its
      // one-shot entry; re-scheduling through this path revives
      // that resolve instead of starting a second one.
      final parked = _cancelledPrefetch.remove(key);
      if (parked != null) _prefetch.put(key, parked);
    }
    // 1. One-shot prefetch started on the detail screen.
    final entry = _prefetch.lookup(key);
    _prefetch.remove(key);
    if (entry.hit && (speculative || !IncognitoMode.on)) {
      final cached = await entry.value!;
      // Fall through to a fresh resolve only if the prefetch came back empty
      // (or had failed → []), so this is never worse than no prefetch.
      if (cached.isNotEmpty) {
        if (dropped()) return const [];
        _resolved.put(key, cached);
        if (speculative && !(state?.promoted ?? false)) {
          _speculativeResolved.add(key);
        } else {
          _speculativeResolved.remove(key);
        }
        return cached;
      }
    }
    if (dropped()) return const [];
    // 2. Persistent TTL cache → instant re-open of a recent episode.
    // A guess cached before incognito flipped on is not served to an
    // incognito Play: drop it and resolve fresh for the explicit tap.
    final hit = _resolved.get(key);
    if (hit != null && hit.isNotEmpty) {
      if (!speculative &&
          IncognitoMode.on &&
          _speculativeResolved.contains(key)) {
        _resolved.remove(key);
        _speculativeResolved.remove(key);
      } else {
        if (!speculative) _speculativeResolved.remove(key);
        return hit;
      }
    }
    // 3. Fresh resolve → cache it for the next re-open.
    // The provider is resolved BEFORE the running-lookup check on purpose
    // (see pages()): an await between the check and the registration below
    // would let a second caller slip past it. A guess cancelled during
    // that await stops here instead of starting a resolve nobody wants.
    final provider = await _providerReady(EntityId.fromNullable(sourceId));
    if (dropped()) return const [];
    final running = _fastLookups[key];
    if (running != null) {
      final runningIsGuess = _speculativeLookups.contains(running);
      if (!speculative && IncognitoMode.on && runningIsGuess) {
        // Never join a guess in incognito; tombstone it so its late
        // result cannot refill the cache either, then resolve fresh.
        final pending = _speculativeFast[key];
        if (pending != null && !pending.promoted) pending.cancelled = true;
      } else {
        if (!speculative) {
          // Explicit join promotes the guess: its result becomes the
          // viewer's own cache and a later cancel must not drop it.
          _speculativeLookups.remove(running);
          final pending = _speculativeFast[key];
          if (pending != null) {
            pending.promoted = true;
            pending.cancelled = false;
          }
        }
        // A shared lookup that failed, found nothing, took too long, or was
        // overtaken by a reload must not decide an explicit call: it falls
        // through to its own fresh resolve, as without sharing. A guess
        // simply waits for the running resolve — a second speculative
        // resolve for the same episode is pure waste.
        final reloads = _reloads;
        final joined = speculative
            ? await awaitOrEmpty(running)
            : await awaitOrEmpty(
                running,
              ).timeout(fastJoinWait, onTimeout: () => const <VideoSource>[]);
        if (dropped()) return const [];
        if (joined.isNotEmpty && reloads == _reloads) return joined;
        if (speculative) return const [];
      }
    }
    final future = provider.getVideoSources(episodeUrl, fast: true);
    _fastLookups[key] = future;
    if (speculative) _speculativeLookups.add(future);
    try {
      final fresh = await future;
      // A reload while this was running forgets it (see invalidateSources),
      // so late links from before the reload never refill the cache the
      // reload just cleared. A cancel tombstones a guess the same way.
      if (fresh.isNotEmpty &&
          identical(_fastLookups[key], future) &&
          !dropped()) {
        _resolved.put(key, fresh);
        if (speculative &&
            _speculativeLookups.contains(future) &&
            !(state?.promoted ?? false)) {
          _speculativeResolved.add(key);
        } else {
          _speculativeResolved.remove(key);
        }
      }
      return dropped() ? const [] : fresh;
    } finally {
      if (identical(_fastLookups[key], future)) _fastLookups.remove(key);
      _speculativeLookups.remove(future);
    }
  }

  /// Manga leaf — ordered page images for [chapterUrl]. No expiry cache here:
  /// unlike stream links, page image URLs don't rot within a session, so this
  /// never touches [_prefetch]/[_resolved]. Throws [UnsupportedError] if the
  /// resolved source isn't a [ReadingProvider] (e.g. CloudStream/Aniyomi) —
  /// unreachable through mode-filtered UI, but a hard guard regardless.
  Future<List<PageImage>> pages(ChapterUrl chapterUrl, {SourceId? sourceId}) =>
      _pages(chapterUrl, sourceId: sourceId, speculative: false);

  Future<List<PageImage>> _pages(
    ChapterUrl chapterUrl, {
    SourceId? sourceId,
    required bool speculative,
  }) {
    final key = '${sourceId ?? _active.state}|$chapterUrl';
    if (!speculative &&
        !IncognitoMode.on &&
        _pageListCache.get(key) != null) {
      // Explicit opening promotes a guessed list synchronously, so a
      // forget landing during the downloaded-chapter lookup below
      // cannot drop what the reader is opening.
      _speculativePages.remove(key);
    }
    final existing = _pageFetchStates[key];
    if (existing?.future != null) {
      if (!speculative &&
          IncognitoMode.on &&
          existing!.speculative &&
          !existing.promoted) {
        // Never join a guess in incognito. Tombstone it so its late
        // result cannot refill the cache, then fetch fresh. The
        // explicit fetch takes over the slot — a later forget sees
        // an explicit state and leaves the reader's fetch alone —
        // while the tombstoned guess keeps its own state object.
        existing.cancelled = true;
        final state = _PageFetchState(speculative: false);
        _pageFetchStates[key] = state;
        final future = _pagesInner(
          chapterUrl,
          sourceId: sourceId,
          key: key,
          state: state,
        );
        state.future = future;
        _forgetPageStateOnSettle(key, state, future);
        return future;
      }
      if (!speculative && existing!.speculative) {
        // Explicit join promotes the guess, even after a cancel: the
        // reader asked for this chapter, so its list is cached for
        // real and a later forget must not drop it.
        existing.promoted = true;
        existing.cancelled = false;
        _speculativePages.remove(key);
      } else if (speculative && existing!.speculative && !existing.promoted) {
        // The same guess re-scheduled after a cancel revives the
        // running fetch instead of duplicating an 8–14s request.
        existing.cancelled = false;
      }
      return existing!.future!;
    }
    // Registered synchronously, before [_pagesInner]'s first await
    // (downloaded-chapter lookup, provider load): a forget landing
    // in that window tombstones this state instead of missing it
    // and letting the late fetch refill the 10-minute cache.
    final state = _PageFetchState(speculative: speculative);
    _pageFetchStates[key] = state;
    final future = _pagesInner(
      chapterUrl,
      sourceId: sourceId,
      key: key,
      state: state,
    );
    state.future = future;
    _forgetPageStateOnSettle(key, state, future);
    return future;
  }

  void _forgetPageStateOnSettle(
    String key,
    _PageFetchState state,
    Future<List<PageImage>> future,
  ) {
    void forget() {
      if (identical(_pageFetchStates[key], state)) {
        _pageFetchStates.remove(key);
      }
    }

    unawaited(future.then<void>((_) => forget(), onError: (_) => forget()));
  }

  Future<List<PageImage>> _pagesInner(
    ChapterUrl chapterUrl, {
    SourceId? sourceId,
    required String key,
    required _PageFetchState state,
  }) async {
    final speculative = state.speculative;
    // Saved chapter wins, so a download is actually worth having. Local paths
    // come back in `url` with no headers; the reader picks the file loader for
    // anything that isn't http.
    final local = await _localPages(chapterUrl, sourceId);
    if (local != null) return local;

    final hit = _pageListCache.get(key);
    if (hit != null) {
      if (!speculative &&
          IncognitoMode.on &&
          _speculativePages.contains(key)) {
        // A guess cached before incognito flipped on is not served to
        // an incognito reader: drop it and fetch fresh for the tap.
        _pageListCache.remove(key);
        _speculativePages.remove(key);
      } else {
        if (!speculative) _speculativePages.remove(key);
        return hit;
      }
    }

    // Someone is already fetching this exact chapter — [_pages]
    // joined that fetch synchronously, so reaching here means this
    // call owns the slot. The provider load is awaited only now:
    // the state was registered before it, so a cancel during the
    // load tombstones the fetch instead of missing it.
    final p = await _providerReady(EntityId.fromNullable(sourceId));
    if (p is! ReadingProvider) {
      throw UnsupportedError('${p.sourceId} does not support reading content');
    }
    // ReadingProvider is deliberately unrelated to BaseProvider (Task 3), so
    // the `is!` check above doesn't statically promote — cast explicitly.
    return _fetchPages(p as ReadingProvider, key, chapterUrl, state: state);
  }

  Future<List<PageImage>> _fetchPages(
    ReadingProvider p,
    String key,
    ChapterUrl chapterUrl, {
    required _PageFetchState state,
  }) async {
    final started = DateTime.now();
    final fetched = await p.getPages(chapterUrl);
    final ms = DateTime.now().difference(started).inMilliseconds;
    // The reader shows a spinner for exactly this long, and until now nothing
    // recorded it — so "it was black for a few seconds" was unanswerable from
    // a shared log. Cheap, and the number is the whole diagnosis. Only the
    // URL tail is logged: a speculative chapter URL is still the viewer's
    // reading trace, and signed query strings never belong in a log.
    ErrorReporting.debug(
      '${fetched.length} pages in ${ms}ms · ${_short(WebUrl(chapterUrl))}',
      context: 'reader',
    );
    if (fetched.isNotEmpty &&
        !(state.cancelled && !state.promoted) &&
        !(state.speculative && !state.promoted && IncognitoMode.on)) {
      _rememberPages(key, fetched);
      if (state.speculative && !state.promoted) {
        _speculativePages.add(key);
      } else {
        _speculativePages.remove(key);
      }
    }
    return fetched;
  }

  /// Provenance for speculative (prefetch / next-chapter warm) page
  /// lists, keyed like [_pageListCache], plus the state of each fetch
  /// still in the air. A cancel may only drop what a guess created and
  /// tombstones a guess still fetching, so its late result never
  /// refills the cache; an explicit reader opening promotes the entry
  /// (or the in-flight fetch) out of guesshood first.
  final Set<String> _speculativePages = {};
  final Map<String, _PageFetchState> _pageFetchStates = {};

  /// Page lists the reader has already fetched, so reopening the chapter you
  /// were just reading — or stepping back one — doesn't sit on a spinner
  /// waiting for a request whose answer hasn't changed.
  ///
  /// Deliberately in memory and deliberately short-lived. Plenty of sources
  /// hand back image URLs signed with a short-lived token; caching those to
  /// disk, or for an hour, would trade a spinner for broken pages. Ten minutes
  /// covers "flip forward, flip back" and nothing riskier, and the whole thing
  /// dies with the process.
  static const _pageCacheTtl = Duration(minutes: 10);
  static const _pageCacheMax = 12;

  // Fresh at exactly the TTL (the old stale check was age > ttl), a
  // hit does not move its entry, and remembering a chapter again
  // re-inserts it so the oldest key is first out.
  late final _pageListCache = MemoryCache<String, List<PageImage>>(
    capacity: _pageCacheMax,
    ttl: _pageCacheTtl,
    ttlInclusive: true,
    touchOnPut: true,
    clock: _clock,
  );

  void _rememberPages(String key, List<PageImage> pages) =>
      _pageListCache.put(key, pages);

  /// Fetches a chapter's pages into the cache without returning them — the
  /// reader calls this for the NEXT chapter once you're most of the way
  /// through the current one, so tapping through lands on pages instead of a
  /// spinner. Silent on failure: this is a guess about what you'll read next,
  /// and a wrong guess must never surface as an error.
  Future<void> warmPages(ChapterUrl chapterUrl, {SourceId? sourceId}) async {
    // Speculative work never runs in incognito: the request itself is
    // the trace, even though a guessed list is not cached there. The
    // Detail gate already blocks this; the reader's next-chapter warm
    // reaches here without one, so the block lives at the funnel.
    if (IncognitoMode.on) return;
    final key = '${sourceId ?? _active.state}|$chapterUrl';
    if (_pageListCache.get(key) != null) return;
    try {
      await _pages(chapterUrl, sourceId: sourceId, speculative: true);
    } catch (_) {}
  }

  /// Pages of a downloaded chapter, or null when it isn't saved. Resolved
  /// through the locator rather than a constructor field so the repository
  /// keeps working in tests that never register the store.
  Future<List<PageImage>?> _localPages(
    ChapterUrl chapterUrl,
    SourceId? sourceId,
  ) async {
    if (!sl.isRegistered<ChapterDownloadStore>()) return null;
    try {
      final store = sl<ChapterDownloadStore>();
      final rec = store.get(
        EntityId(ChapterDownload.idFor(SourceId(sourceId ?? _active.state), chapterUrl)),
      );
      if (rec == null || rec.status != ChapterDownloadStatus.done) return null;
      final paths = await store.localPages(rec);
      if (paths.isEmpty) return null;
      return [for (final path in paths) PageImage(url: WebUrl(path))];
    } catch (_) {
      return null; // a broken download must not stop the chapter opening
    }
  }

  /// Novel leaf — chapter text for [chapterUrl]. Same no-cache rationale and
  /// [ReadingProvider] guard as [pages].
  Future<ChapterText> chapterText(ChapterUrl chapterUrl, {SourceId? sourceId}) async {
    if (sl.isRegistered<ChapterDownloadStore>()) {
      try {
        final store = sl<ChapterDownloadStore>();
        final rec = store.get(
          EntityId(ChapterDownload.idFor(SourceId(sourceId ?? _active.state), chapterUrl)),
        );
        if (rec != null && rec.status == ChapterDownloadStatus.done) {
          final html = await store.localText(rec);
          if (html != null && html.isNotEmpty) {
            // The chapter's own folder on disk — a downloaded chapter's
            // images (if it has any) sit right next to text.html, and the
            // reader resolves their relative `src` against this.
            final folder = rec.textPath != null
                ? File(rec.textPath!).parent.path
                : (await store.dirFor(rec)).path;
            return ChapterText(html: html, folder: folder);
          }
        }
      } catch (_) {
        // fall through to the network
      }
    }
    final p = await _providerReady(EntityId.fromNullable(sourceId));
    if (p is! ReadingProvider) {
      throw UnsupportedError('${p.sourceId} does not support reading content');
    }
    return (p as ReadingProvider).getText(chapterUrl);
  }

  /// Drop the cached fast-resolution for an episode so the next [sources] call
  /// re-scrapes fresh links. Called when every mirror stalls — the cached links
  /// have likely expired. No-op when the episode isn't cached (e.g. downloads).
  ///
  /// [includePrefetch] also drops an in-flight/complete prefetch for the same
  /// episode. Off by default: the stall path wants the prefetch kept, since it
  /// may be the thing about to succeed. A user asking to reload links wants it
  /// gone — the next fast call consumes the prefetch before it ever looks at
  /// [_resolved], so leaving it would hand back the same stale links and make
  /// the reload look like it did nothing.
  void invalidateSources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
    bool includePrefetch = false,
  }) {
    final key = _prefetchKey(WebUrl(episodeUrl), sourceId);
    _speculativeResolved.remove(key);
    _cancelledPrefetch.remove(key);
    final hadResolved = _resolved.remove(key) != null;
    // A reload must never join a look-up that started before it.
    _fastLookups.remove(key);
    _reloads++;
    final hadPrefetch = includePrefetch && _prefetch.remove(key) != null;
    // Logged because there is otherwise no way to tell a working reload from a
    // no-op: the caches are in-memory, and a reload that cleared nothing looks
    // exactly like one that cleared everything.
    ErrorReporting.info(
      '[links] invalidate ${_short(WebUrl(episodeUrl))} '
      'resolved=${hadResolved ? "cleared" : "none"} '
      'prefetch=${hadPrefetch
          ? "cleared"
          : includePrefetch
          ? "none"
          : "kept"}',
    );
  }

  /// Tail of a URL — enough to tell two episodes apart in a log without
  /// printing signed query strings.
  static String _short(WebUrl url) {
    final path = url.split('?').first;
    return path.length <= 42 ? path : '…${path.substring(path.length - 42)}';
  }

  /// Fire-and-forget background resolution for [episodeUrl] (the episode the
  /// detail screen's Play will start) so the actual play is near-instant. Safe
  /// to call repeatedly — deduped within [_prefetchTtl], errors swallowed.
  void prefetch(EpisodeUrl episodeUrl, {SourceId? sourceId}) {
    unawaited(prefetchAndWait(episodeUrl, sourceId: sourceId));
  }

  /// Sources an earlier resolve already produced for [episodeUrl], or
  /// null when nothing is cached. Read-only: this never starts a
  /// resolve, a probe or any network work — it returns the fresh
  /// [_resolved] entry, or joins the one-shot prefetch future an
  /// earlier [prefetch]/[prefetchAndWait] already started. The Detail
  /// subtitle matrix uses it to learn the subtitle languages of the
  /// episodes prefetch already warmed, without resolving anything new.
  Future<List<VideoSource>?> peekResolvedSources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
  }) async {
    final key = _prefetchKey(WebUrl(episodeUrl), sourceId);
    final resolved = _resolved.get(key);
    if (resolved != null) return resolved;
    final pending = _prefetch.get(key);
    if (pending == null) return null;
    try {
      return await pending;
    } catch (_) {
      return null;
    }
  }

  /// [prefetch] that completes when the guessed resolve settles, so a
  /// caller warming two episodes can do them SEQUENTIALLY instead of
  /// launching both guesses at once. Deduped like [prefetch]: an
  /// already-running (or already-resolved) episode starts no second
  /// resolve, and a guess cancelled while in flight is revived, not
  /// duplicated, when the same warm is scheduled again.
  Future<void> prefetchAndWait(EpisodeUrl episodeUrl, {SourceId? sourceId}) {
    final key = _prefetchKey(WebUrl(episodeUrl), sourceId);
    final existing = _prefetch.get(key);
    if (existing != null) return existing.then((_) {}, onError: (_) {});
    final cancelled = _cancelledPrefetch.remove(key);
    if (cancelled != null) {
      _prefetch.put(key, cancelled);
      return cancelled.then((_) {}, onError: (_) {});
    }
    final resolved = _resolved.get(key);
    if (resolved != null && resolved.isNotEmpty) return Future.value();
    final pending = _speculativeFast[key];
    if (pending?.future != null) {
      // A [sourcesSpeculative] guess for this episode is already in
      // the air (or was cancelled underneath it): revive and join
      // it, parking its future as the one-shot entry Play consumes,
      // instead of resolving the same episode a second time.
      pending!.cancelled = false;
      _prefetch.put(key, pending.future!);
      return pending.future!.then((_) {}, onError: (_) {});
    }
    final future = _providerFor(EntityId.fromNullable(sourceId))
        .getVideoSources(episodeUrl, fast: true)
        .catchError((_) => <VideoSource>[]);
    _prefetch.put(key, future);
    // A guess that came back empty must not squat in the one-shot
    // entry for the whole TTL: re-scheduling the same warm after it
    // settles retries the resolve instead of replaying the failure.
    unawaited(
      future.then((streams) {
        if (streams.isEmpty && identical(_prefetch.get(key), future)) {
          _prefetch.remove(key);
        }
      }),
    );
    return future.then((_) {});
  }

  /// Drop everything a speculative warm cached for [episodeUrl]: the
  /// one-shot [prefetch] entry, a speculative [_resolved] entry (the
  /// 20-minute cache a Z Mode guess lands in under the source's own
  /// episode URL), and — via tombstone — a speculative resolve still
  /// in flight, whose late result then never refills either cache.
  ///
  /// Only guesses are dropped. An explicit Play resolve for the same
  /// episode (or a guess Play already consumed and promoted) is the
  /// viewer's own cache and survives, so leaving Detail after playing
  /// never throws away the links playback just proved.
  void cancelPrefetch(EpisodeUrl episodeUrl, {SourceId? sourceId}) {
    final key = _prefetchKey(WebUrl(episodeUrl), sourceId);
    // Tombstone a guess still in its pre-lookup window too: the
    // state was registered synchronously, so this cancel cannot
    // miss it and let the late result refill [_resolved]. A guess
    // Play already promoted is the viewer's own resolve — untouched.
    final pending = _speculativeFast[key];
    if (pending != null && !pending.promoted) pending.cancelled = true;
    if (!(pending?.promoted ?? false)) {
      final entry = _prefetch.remove(key);
      if (entry != null) {
        // Kept only while in flight, purely so re-scheduling the same
        // guess joins this resolve instead of duplicating it; the entry
        // is gone from [_prefetch], so nothing can consume it meanwhile,
        // and completion clears the reference so no URLs are retained.
        _cancelledPrefetch[key] = entry;
        unawaited(
          entry.whenComplete(() {
            if (identical(_cancelledPrefetch[key], entry)) {
              _cancelledPrefetch.remove(key);
            }
          }),
        );
      }
    }
    if (_speculativeResolved.remove(key)) _resolved.remove(key);
  }

  /// Revive a speculative resolve a cancel tombstoned, without
  /// starting a second one: the same guess was scheduled again while
  /// the first resolve is still in the air (Detail leave/re-enter in
  /// the stream-resolve window). Only the tombstone lifts; the entry
  /// stays speculative, so a later cancel still drops what it caches.
  /// A guess Play already promoted is untouched.
  void revivePrefetch(EpisodeUrl episodeUrl, {SourceId? sourceId}) {
    final pending = _speculativeFast[_prefetchKey(WebUrl(episodeUrl), sourceId)];
    if (pending != null && !pending.promoted) pending.cancelled = false;
  }

  /// Promote a speculative resolve to explicit, synchronously: Play
  /// joined the guess, so whatever it caches is the viewer's own and
  /// a prefetch cancel landing afterwards must not tombstone or drop
  /// it. Also lifts a tombstone a cancel already placed, for the
  /// cancel-then-Play order.
  void promotePrefetch(EpisodeUrl episodeUrl, {SourceId? sourceId}) {
    final key = _prefetchKey(WebUrl(episodeUrl), sourceId);
    final pending = _speculativeFast[key];
    if (pending != null) {
      pending.promoted = true;
      pending.cancelled = false;
    }
    _speculativeResolved.remove(key);
  }

  /// Drop a page list [warmPages] fetched on a guess, for the same
  /// reason [cancelPrefetch] drops a warmed resolve. A fetch still in
  /// flight is tombstoned so its late result never refills the cache;
  /// a list the reader itself opened (or is opening) is explicit and
  /// survives — it simply stays cached for the reader.
  void forgetWarmedPages(ChapterUrl chapterUrl, {SourceId? sourceId}) {
    final key = '${sourceId ?? _active.state}|$chapterUrl';
    final state = _pageFetchStates[key];
    if (state != null && state.speculative && !state.promoted) {
      state.cancelled = true;
    }
    if (_speculativePages.remove(key)) _pageListCache.remove(key);
  }
}

/// Provenance of one page-list fetch still in the air: whether a guess
/// started it, whether that guess was cancelled underneath it, and
/// whether an explicit reader opening promoted it meanwhile.
class _PageFetchState {
  _PageFetchState({required this.speculative});

  final bool speculative;
  bool cancelled = false;
  bool promoted = false;

  /// The fetch itself, set synchronously right after registration
  /// so a second caller joins it instead of fetching twice.
  Future<List<PageImage>>? future;
}

/// Provenance of one speculative fast resolve still in the air:
/// whether a cancel tombstoned it and whether an explicit Play join
/// promoted it meanwhile. Registered synchronously, before the
/// resolve's first await, so a cancel in that window cannot miss it.
class _SpeculativeFastState {
  bool cancelled = false;
  bool promoted = false;
  Future<List<VideoSource>>? future;
}

/// [SourceRepository.displayName] with its ecosystem in front —
/// "Ani · AniKoto".
///
/// For anywhere a source is named ON ITS OWN, with no list around it to give
/// context: the active-source line, the detail page's source pill. Two
/// ecosystems can ship the same name — the app's own AniKoto and Aniyomi's —
/// and a bare name can't say which one you are actually on.
///
/// An extension rather than a method on the class, deliberately: the fakes in
/// the tests `implement SourceRepository` and answer everything else through
/// noSuchMethod, so a new instance method would throw in each of them for a
/// name they only ever wanted composed from displayName.
extension SourceNameTag on SourceRepository {
  String taggedName(SourceId sourceId) {
    final name = displayName(sourceId);
    final tag = SourceRepository.ecosystemTag(EntityId(sourceId));
    return tag == null ? name : '$tag · $name';
  }
}

/// Chronological episode order (1→N) regardless of which provider served the
/// list. Aniyomi/Tachiyomi extensions — and several other ecosystems — return
/// episodes newest-first (N→1); without this, a title opens "reversed" with
/// the reverse toggle off, identically on TV and phone (both share this
/// funnel — the toggle only flips, it never sorts).
///
/// Sorts by (season, number) when every episode is numbered (keeps
/// 12 → 12.5 → 13 and multi-season lists correct) and returns the list
/// untouched when already ordered. Unnumbered lists keep arrival order:
/// direction is unprovable there, and flipping blindly would break
/// oldest-first sources. ponytail: one funnel, not one fix per provider.
List<Episode> normalizeEpisodeOrder(List<Episode> eps) {
  if (eps.length < 2 || eps.any((e) => e.number == null)) return eps;
  var ordered = true;
  for (var i = 1; i < eps.length; i++) {
    final p = eps[i - 1];
    final c = eps[i];
    final ps = p.season ?? 0;
    final cs = c.season ?? 0;
    if (cs < ps || (cs == ps && c.number! < p.number!)) {
      ordered = false;
      break;
    }
  }
  if (ordered) return eps;
  return stableSorted(eps, (a, b) {
    final s = (a.season ?? 0).compareTo(b.season ?? 0);
    if (s != 0) return s;
    final n = a.number!.compareTo(b.number!);
    if (n != 0) return n;
    final t = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    return t != 0 ? t : a.id.compareTo(b.id);
  });
}
