// Detail source transparency section: sources, health, quality
// and subtitle languages for the episode Play would start, plus
// the last source that returned playable links.
//
// Opening Detail auto-checks only the current/matched source,
// after the same stay-delay the prefetch uses, so browsing past
// a title probes nothing and opening one never sweeps every
// installed source. The full candidate sweep is the check
// button's job. All probing goes through SourceProbeGate
// (cache TTL, single-flight, concurrency cap, backoff, 429
// cooldown) and the fail-closed privacy gate in
// core/playback/source_transparency.dart: Kids / guest / incognito / unknown
// identity / adult title without the 18+ toggle render nothing
// and probe nothing, and NSFW sources are filtered out of the
// candidate list before any probe can name or ask them.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/aniyomi/aniyomi_provider.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/source_health_store.dart';
import '../../core/privacy/adult_genre.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/provider/cloudstream_provider.dart';
import '../../core/provider/provider_manager.dart';
import '../../core/provider/provider_registry.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../l10n/l10n.dart';
import 'detail_source_label.dart';
import '../../core/playback/source_transparency.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Shared across Detail pages so the cache, single-flight and
/// cooldowns survive navigating between titles.
final SourceProbeGate detailSourceProbeGate = SourceProbeGate();

class DetailSourceTransparency extends StatefulWidget {
  const DetailSourceTransparency({
    super.key,
    required this.item,
    required this.detail,
    required this.episode,
    required this.category,
    this.isTv = false,
    this.contextOverride,
    this.candidatesOverride,
    this.resolveOverride,
    this.probeOverride,
    this.autoSourceOverride,
    this.gateOverride,
    this.storeOverride,
    this.nsfwSourceIdsOverride,
    this.autoDelay = const Duration(milliseconds: 700),
  });

  final MediaItem item;
  final MediaDetail detail;

  /// The episode Play/Continue would start; null when the title
  /// lists none, in which case rows show unknown and no probe
  /// runs.
  final Episode? episode;
  final String category;
  final bool isTv;

  // Test seams. Production leaves all of these null and reads
  // the live stores/resolver through the injector.
  final SourceTransparencyContext? contextOverride;
  final List<({EntityId id, String name})>? candidatesOverride;
  final Future<List<VideoSource>> Function(EntityId id)? resolveOverride;
  final Stream<SourceProbeEvent> Function()? probeOverride;
  final EntityId? autoSourceOverride;
  final SourceProbeGate? gateOverride;
  final LastSuccessfulSourceStore? storeOverride;

  /// Test seam: NSFW source ids to filter when the 18+ toggle
  /// is off. Production reads every ecosystem manager instead.
  final Set<EntityId>? nsfwSourceIdsOverride;
  final Duration autoDelay;

  @override
  State<DetailSourceTransparency> createState() =>
      _DetailSourceTransparencyState();
}

class _DetailSourceTransparencyState
    extends State<DetailSourceTransparency> {
  SourceProbeGate get _gate => widget.gateOverride ?? detailSourceProbeGate;
  LastSuccessfulSourceStore get _store =>
      widget.storeOverride ??
      (sl.isRegistered<LastSuccessfulSourceStore>()
          ? sl<LastSuccessfulSourceStore>()
          : LastSuccessfulSourceStore());

  var _generation = 0;
  Timer? _autoTimer;
  var _checking = false;
  SourceTransparencyContext? _context;
  List<SourceTransparencyRow> _rows = const [];
  LastSuccessfulSource? _last;
  DateTime? _retryAt;

  bool get _isZMode =>
      widget.episode != null && ZmodeIds.isZ(WebUrl(widget.episode!.url));

  String get _titleKey =>
      sourceTransparencyTitleKey(widget.item.sourceId, ShowUrl(widget.item.url));

  String _checkKey(SourceTransparencyContext ctx) {
    final ep = widget.episode;
    final epHash = ep == null
        ? 'none'
        : sourceTransparencyTitleKey(widget.item.sourceId, ShowUrl(ep.url));
    // Owner+profile hash, never profileId alone: profile ids
    // collide across accounts, cached rows must not.
    final who = ctx.profileId == null
        ? 'unknown'
        : sourceTransparencyIdentityHash(ctx.identityKey, ctx.profileId!);
    return '$who|$_titleKey|$epHash|${widget.category}';
  }

  SourceTransparencyContext _readContext() {
    final override = widget.contextOverride;
    if (override != null) return override;
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final prefs = sl.isRegistered<PlaybackPrefs>()
        ? sl<PlaybackPrefs>()
        : null;
    final titleAdult =
        widget.detail.isAdult ||
        widget.item.isAdult ||
        widget.detail.genres.any(isAdultGenreName);
    if (profiles == null || prefs == null) {
      // Unknown context is a refusal, never a guess.
      return SourceTransparencyContext(
        identityLoaded: false,
        isKids: false,
        isGuest: false,
        isIncognito: IncognitoMode.on,
        adultToggle18: false,
        titleAdult: titleAdult,
        profileId: null,
        identityKey: '',
      );
    }
    return SourceTransparencyContext(
      identityLoaded: profiles.isLoadedForCurrentUser,
      isKids: profiles.activeProfile.isKids,
      isGuest: profiles.dataProfileId == kGuestProfileId,
      isIncognito: IncognitoMode.on,
      adultToggle18: prefs.nsfwSources,
      titleAdult: titleAdult,
      profileId: profiles.dataProfileId,
      identityKey: profiles.torrentIdentity,
    );
  }

  Set<EntityId> _nsfwSourceIds() {
    final ids = <EntityId>{};
    if (sl.isRegistered<ProviderRegistry>()) {
      ids.addAll(sl<ProviderRegistry>().nsfwSourceIds().map(EntityId.new));
    }
    if (sl.isRegistered<AniyomiManager>()) {
      for (final p in sl<AniyomiManager>().all) {
        if (p is AniyomiProvider && p.info.nsfw) ids.add(EntityId(p.sourceId));
      }
    }
    // CloudStream: a plugin flagged NSFW in its repo catalog
    // (or advertising the NSFW TvType) is filtered exactly like
    // the JS/Aniyomi ones — never shown, never probed, and the
    // cache/last-successful re-filter through candidates drops
    // it too while the toggle is off.
    if (sl.isRegistered<CloudStreamManager>()) {
      ids.addAll(
        sl<CloudStreamManager>().nsfwSourceIds().map(EntityId.new),
      );
    }
    final override = widget.nsfwSourceIdsOverride;
    if (override != null) ids.addAll(override);
    return ids;
  }

  List<({EntityId id, String name})> _candidates(
    SourceTransparencyContext ctx,
  ) {
    final override = widget.candidatesOverride;
    final List<({EntityId id, String name})> all;
    if (override != null) {
      all = override;
    } else if (_isZMode && sl.isRegistered<PlaybackResolver>()) {
      all = sl<PlaybackResolver>().candidatesForEpisode(
        EpisodeUrl(widget.episode!.url),
      );
    } else {
      final id = _directSourceId();
      all = id == null
          ? const []
          : [
              (
                id: EntityId(id),
                name: detailSourceLabel(id, url: widget.item.url),
              ),
            ];
    }
    if (ctx.adultToggle18) return all;
    final nsfw = _nsfwSourceIds();
    return [for (final c in all) if (!nsfw.contains(c.id)) c];
  }

  /// The one source a non-Z-Mode episode resolves through:
  /// the detail's own source, else the item's. Never the zm
  /// pseudo-source (asking the catalogue for that sweeps
  /// every candidate, which an auto-check must never do),
  /// and never MatchStore.bestFor: that record is global
  /// (pin / last-played / any match, no owner+profile
  /// scoping), so another account's source would become this
  /// context's candidate and then its recorded
  /// last-successful — laundering across accounts. A
  /// metadata title with no direct source simply has no
  /// direct candidate here.
  SourceId? _directSourceId() {
    final detailId = widget.detail.sourceId;
    if (detailId.isNotEmpty && detailId != ZmodeIds.sourceId) {
      return detailId;
    }
    final itemId = widget.item.sourceId;
    return itemId.isNotEmpty && itemId != ZmodeIds.sourceId ? itemId : null;
  }

  /// The one source an auto-check may probe. Non-Z-Mode: the
  /// current (only) candidate. Z-Mode: only this context's
  /// own recorded last-successful source, when still a
  /// visible candidate — that record is owner+profile scoped,
  /// unlike the global MatchStore bestFor/lastPlayed, which
  /// must never pick (or become) another viewer's source.
  /// No scoped record means no auto-probe; the check button's
  /// full sweep remains available.
  EntityId? _autoSource(List<({EntityId id, String name})> candidates) {
    if (widget.autoSourceOverride != null) return widget.autoSourceOverride;
    if (!_isZMode) {
      return candidates.isEmpty ? null : candidates.first.id;
    }
    final last = _last;
    if (last == null) return null;
    return candidates.any((c) => c.id == last.sourceId)
        ? last.sourceId
        : null;
  }

  /// Rows for [candidates] in candidate order, reusing the
  /// existing row for a source still visible and dropping
  /// rows for sources no longer candidates (filtered out,
  /// uninstalled, context changed). A check must never run
  /// on, or resurrect, a stale row set.
  List<SourceTransparencyRow> _reconcileRows(
    List<({EntityId id, String name})> candidates,
    List<SourceTransparencyRow> existing,
  ) {
    final byId = {for (final r in existing) r.sourceId: r};
    return [
      for (final c in candidates) byId[c.id] ?? _initialRow(c),
    ];
  }

  SourceTransparencyRow _initialRow(({EntityId id, String name}) c) {
    // Never the raw id: it can be a host/path-shaped string.
    final name =
        sanitizeTransparencyLabel(c.name) ??
        sanitizeTransparencyLabel(c.id) ??
        '—';
    var health = SourceTransparencyHealth.unknown;
    DateTime? checkedAt;
    if (widget.candidatesOverride == null &&
        sl.isRegistered<SourceHealthStore>()) {
      final record = sl<SourceHealthStore>().recordOf(c.id);
      if (record != null) {
        checkedAt = record.checkedAt;
        health = switch (record.status) {
          SourceHealth.ok => SourceTransparencyHealth.responding,
          SourceHealth.slow => SourceTransparencyHealth.slow,
          // A stale dead mark is retryable, i.e. unknown again —
          // the health store's own rule, mirrored honestly.
          SourceHealth.dead =>
            sl<SourceHealthStore>().isSkippable(c.id)
                ? SourceTransparencyHealth.unavailable
                : SourceTransparencyHealth.unknown,
        };
        if (health == SourceTransparencyHealth.unknown) checkedAt = null;
      }
    }
    if (_gate.isCoolingDown(c.id)) {
      health = SourceTransparencyHealth.rateLimited;
    }
    return SourceTransparencyRow(
      sourceId: c.id,
      name: name,
      health: health,
      checkedAt: checkedAt,
    );
  }

  LastSuccessfulSource? _readLast(
    SourceTransparencyContext ctx,
    List<({EntityId id, String name})> candidates,
  ) {
    final profileId = ctx.profileId;
    if (profileId == null) return null;
    final stored = _store.read(ctx.identityKey, profileId, _titleKey);
    if (stored == null) return null;
    // A source that is no longer visible (NSFW toggle off,
    // uninstalled) is not named again.
    return candidates.any((c) => c.id == stored.sourceId) ? stored : null;
    // Deliberately NO legacy MatchStore.lastPlayed fallback:
    // that record is global (no owner/profile scoping), so it
    // cannot be proven to belong to the active account/profile
    // and showing it would leak another viewer's source.
  }

  void _reset({required bool scheduleAuto}) {
    _autoTimer?.cancel();
    final ctx = _readContext();
    _context = ctx;
    _checking = false;
    _retryAt = null;
    if (!ctx.allowed || widget.item.sourceId == stremioSourceId) {
      _rows = const [];
      _last = null;
      return;
    }
    final candidates = _candidates(ctx);
    _last = _readLast(ctx, candidates);
    var rows = [for (final c in candidates) _initialRow(c)];
    final cached = _gate.cached(_checkKey(ctx));
    if (cached != null) {
      // Reconcile the cache with today's candidates: a row
      // cached while the 18+ toggle was on must not reappear
      // after it was turned off, and a candidate added since
      // gets its own unknown row instead of vanishing.
      rows = _reconcileRows(candidates, cached.rows);
    }
    _rows = _markLast(rows);
    if (scheduleAuto && cached == null && widget.episode != null) {
      final generation = _generation;
      _autoTimer = Timer(widget.autoDelay, () {
        if (!mounted || generation != _generation) return;
        unawaited(_check(full: false, force: false));
      });
    }
  }

  List<SourceTransparencyRow> _markLast(List<SourceTransparencyRow> rows) {
    final last = _last;
    if (last == null) return rows;
    return [
      for (final r in rows)
        r.copyWith(isLastSuccessful: r.sourceId == last.sourceId),
    ];
  }

  void _onContextChanged() {
    if (!mounted) return;
    // Profile / incognito / 18+ toggle changed: cancel any
    // running check and discard everything captured under the
    // old context before re-evaluating the gate.
    _generation++;
    scheduleMicrotask(() {
      if (!mounted) return;
      setState(() => _reset(scheduleAuto: true));
    });
  }

  @override
  void initState() {
    super.initState();
    _reset(scheduleAuto: true);
    if (widget.contextOverride == null) {
      if (sl.isRegistered<ViewerProfileStore>()) {
        sl<ViewerProfileStore>().contextRevision
            .addListener(_onContextChanged);
        sl<ViewerProfileStore>().identityRevision
            .addListener(_onContextChanged);
      }
      IncognitoMode.notifier.addListener(_onContextChanged);
      PlaybackPrefs.nsfwSourcesChanges.addListener(_onContextChanged);
    }
  }

  @override
  void didUpdateWidget(DetailSourceTransparency old) {
    super.didUpdateWidget(old);
    // Adult context arriving after mount (metadata loads late)
    // must close the section and cancel any running check, not
    // leave rows/probes from the pre-adult context on screen.
    final adultChanged =
        old.detail.isAdult != widget.detail.isAdult ||
        old.item.isAdult != widget.item.isAdult ||
        old.detail.genres.join('\u0001') !=
            widget.detail.genres.join('\u0001') ||
        old.contextOverride?.titleAdult !=
            widget.contextOverride?.titleAdult ||
        old.contextOverride?.adultToggle18 !=
            widget.contextOverride?.adultToggle18 ||
        old.contextOverride?.identityKey !=
            widget.contextOverride?.identityKey;
    if (adultChanged ||
        old.item.url != widget.item.url ||
        old.item.sourceId != widget.item.sourceId ||
        old.episode?.url != widget.episode?.url ||
        old.category != widget.category) {
      _generation++;
      _reset(scheduleAuto: true);
    }
  }

  @override
  void dispose() {
    _generation++;
    _autoTimer?.cancel();
    if (widget.contextOverride == null) {
      if (sl.isRegistered<ViewerProfileStore>()) {
        sl<ViewerProfileStore>().contextRevision
            .removeListener(_onContextChanged);
        sl<ViewerProfileStore>().identityRevision
            .removeListener(_onContextChanged);
      }
      IncognitoMode.notifier.removeListener(_onContextChanged);
      PlaybackPrefs.nsfwSourcesChanges.removeListener(_onContextChanged);
    }
    super.dispose();
  }

  Future<List<VideoSource>> _resolveStreams(EntityId id) {
    final override = widget.resolveOverride;
    if (override != null) return override(id);
    final ep = widget.episode!;
    if (_isZMode) {
      return sl<PlaybackResolver>().sourcesFrom(
        EpisodeUrl(ep.url),
        SourceId(id),
        fast: true,
        category: widget.category,
      );
    }
    return sl<CatalogueRepository>().sources(
      EpisodeUrl(ep.url),
      sourceId: SourceId(id),
      fast: true,
    );
  }

  Stream<SourceProbeEvent>? _probeStream(
    List<({EntityId id, String name})> candidates,
  ) {
    final override = widget.probeOverride;
    if (override != null) return override();
    if (!_isZMode || !sl.isRegistered<PlaybackResolver>()) return null;
    final resolver = sl<PlaybackResolver>();
    final epUrl = EpisodeUrl(widget.episode!.url);
    // probeEach walks its own candidate list; skip everything
    // this section filtered out (NSFW with the toggle off) AND
    // every source in 429 cooldown, so a forbidden or cooling
    // source is never even asked — however often the check
    // button is tapped.
    final visible = {for (final c in candidates) c.id};
    final skip = {
      for (final c in resolver.candidatesForEpisode(epUrl))
        if (!visible.contains(c.id) || _gate.isCoolingDown(c.id)) c.id,
    };
    return resolver
        .probeEach(epUrl, wallClock: const Duration(seconds: 15), skip: skip)
        .map(
          (p) => (
            id: EntityId(p.sourceId),
            checking: p.checking,
            skipped: p.skipped,
            hasEpisode: p.hasEpisode,
            rateLimited: p.rateLimited,
            retryAfter: p.retryAfter,
          ),
        );
  }

  Future<void> _check({required bool full, required bool force}) async {
    final ctx = _readContext();
    _context = ctx;
    if (!ctx.allowed ||
        widget.episode == null ||
        _checking ||
        widget.item.sourceId == stremioSourceId) {
      return;
    }
    final generation = _generation;
    final candidates = _candidates(ctx);
    if (candidates.isEmpty) return;
    bool cancelled() {
      if (!mounted || generation != _generation) return true;
      final now = _readContext();
      return !now.allowed ||
          now.identityKey != ctx.identityKey ||
          now.titleAdult != ctx.titleAdult ||
          now.adultToggle18 != ctx.adultToggle18;
    }

    setState(() {
      _checking = true;
      _retryAt = null;
    });
    final runner = SourceTransparencyRunner(gate: _gate);
    final snapshot = await runner.run(
      key: _checkKey(ctx),
      // Reconciled against the candidates visible NOW, never
      // the raw _rows a previous context/candidate set left.
      initialRows: _reconcileRows(candidates, _rows),
      resolveStreams: _resolveStreams,
      probeStream: full && (_isZMode || widget.probeOverride != null)
          ? () => _probeStream(candidates)!
          : null,
      autoSourceId: full ? null : _autoSource(candidates),
      full: full,
      force: force,
      cancelled: cancelled,
      onUpdate: (rows) {
        if (!mounted || generation != _generation) return;
        setState(() => _rows = _markLast(rows));
      },
      onSuccess: (row) {
        if (cancelled()) return;
        final profileId = ctx.profileId;
        if (profileId == null) return;
        _last = LastSuccessfulSource(
          sourceId: row.sourceId,
          name: row.name,
          quality: row.qualities?.firstOrNull,
          at: _gate.now(),
        );
        unawaited(
          _store
              .record(
                ctx.identityKey,
                profileId,
                _titleKey,
                LastSuccessfulSource(
                  sourceId: row.sourceId,
                  name: row.name,
                  quality: row.qualities?.firstOrNull,
                  at: _gate.now(),
                ),
              )
              .catchError((_) {}),
        );
      },
    );
    if (!mounted || generation != _generation || cancelled()) {
      if (mounted && generation == _generation) {
        setState(() => _checking = false);
      }
      return;
    }
    setState(() {
      _checking = false;
      if (snapshot != null) _rows = _markLast(snapshot.rows);
      // Re-validate the remembered source against today's
      // visible candidates; never resurrect a filtered one.
      final stored = _readLast(ctx, candidates);
      final current = _last;
      _last =
          stored ??
          (current != null &&
                  candidates.any((c) => c.id == current.sourceId)
              ? current
              : null);
      _rows = _markLast(_rows);
      _retryAt =
          _gate.backoffUntil(_checkKey(ctx)) ??
          _gate.nextSweepAt(_checkKey(ctx));
    });
  }

  String _statusLabel(BuildContext context, SourceTransparencyHealth h) {
    final l10n = context.l10n;
    return switch (h) {
      SourceTransparencyHealth.unknown => l10n.sourceHealthUnknown,
      SourceTransparencyHealth.checking => l10n.checkingSources,
      SourceTransparencyHealth.available => l10n.sourceAvailable,
      SourceTransparencyHealth.responding => l10n.sourceResponding,
      SourceTransparencyHealth.slow => l10n.sourceRespondingSlowly,
      SourceTransparencyHealth.unavailable => l10n.sourceUnavailable,
      SourceTransparencyHealth.skipped => l10n.sourceSkipped,
      SourceTransparencyHealth.rateLimited => l10n.sourceRateLimited,
    };
  }

  IconData _statusIcon(SourceTransparencyHealth h) => switch (h) {
    SourceTransparencyHealth.available => Icons.check_circle_rounded,
    SourceTransparencyHealth.responding => Icons.circle_rounded,
    SourceTransparencyHealth.slow => Icons.schedule_rounded,
    SourceTransparencyHealth.checking => Icons.hourglass_top_rounded,
    SourceTransparencyHealth.unavailable => Icons.cancel_rounded,
    SourceTransparencyHealth.skipped => Icons.skip_next_rounded,
    SourceTransparencyHealth.rateLimited => Icons.timer_rounded,
    SourceTransparencyHealth.unknown => Icons.help_outline_rounded,
  };

  String _qualityText(BuildContext context, SourceTransparencyRow row) {
    final q = row.qualities;
    if (q == null || q.isEmpty) return context.l10n.sourceQualityUnknown;
    return context.l10n.sourceQualityList(q.join(', '));
  }

  String _subtitleText(BuildContext context, SourceTransparencyRow row) {
    final subs = row.subtitleLanguages;
    if (subs == null) return context.l10n.sourceSubtitlesUnknown;
    if (subs.isEmpty) return context.l10n.sourceSubtitlesNone;
    return context.l10n.sourceSubtitlesList(subs.join(', '));
  }

  String _timeText(BuildContext context, DateTime at) {
    final local = MaterialLocalizations.of(context);
    return '${local.formatShortDate(at)} '
        '${local.formatTimeOfDay(TimeOfDay.fromDateTime(at))}';
  }

  Widget _row(BuildContext context, SourceTransparencyRow row) {
    final status = _statusLabel(context, row.health);
    final quality = _qualityText(context, row);
    final subtitles = _subtitleText(context, row);
    final semantic = context.l10n.sourceRowSemantic(
      row.name,
      status,
      quality,
      subtitles,
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            _statusIcon(row.health),
            size: 20,
            color: row.health == SourceTransparencyHealth.available
                ? AppColors.accent
                : AppColors.textSecondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  row.isLastSuccessful
                      ? '${row.name} · ${context.l10n.lastSuccessfulSource}'
                      : row.name,
                  style: AppText.body.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  row.checkedAt == null
                      ? '$status · $quality · $subtitles'
                      : '$status · $quality · $subtitles · '
                            '${context.l10n.sourceCheckedAt(_timeText(context, row.checkedAt!))}',
                  style: AppText.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (widget.isTv) {
      // D-pad must be able to reach every row; OK re-checks.
      return TvFocusable(
        variant: TvFocusVariant.row,
        scale: 1.0,
        semanticLabel: semantic,
        isButton: false,
        onTap: () => unawaited(_check(full: true, force: true)),
        child: ExcludeSemantics(child: content),
      );
    }
    return Semantics(label: semantic, child: ExcludeSemantics(child: content));
  }

  @override
  Widget build(BuildContext context) {
    final ctx = _context ?? _readContext();
    if (!ctx.allowed || widget.item.sourceId == stremioSourceId) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final rank = <SourceTransparencyHealth, int>{
      SourceTransparencyHealth.available: 0,
      SourceTransparencyHealth.responding: 1,
      SourceTransparencyHealth.slow: 2,
      SourceTransparencyHealth.checking: 3,
      SourceTransparencyHealth.unknown: 4,
      SourceTransparencyHealth.skipped: 5,
      SourceTransparencyHealth.rateLimited: 6,
      SourceTransparencyHealth.unavailable: 7,
    };
    final indexed = _rows.indexed.toList()
      ..sort((a, b) {
        final byRank = rank[a.$2.health]!.compareTo(rank[b.$2.health]!);
        return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
      });
    final shown = [for (final e in indexed.take(15)) e.$2];
    final more = _rows.length - shown.length;
    final last = _last;
    final retryAt = _retryAt;

    final checkButton = widget.isTv
        ? TvFocusable(
            variant: TvFocusVariant.pill,
            scale: 1.0,
            semanticLabel: l10n.checkSources,
            onTap: () => unawaited(_check(full: true, force: true)),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 12,
              ),
              child: Text(
                _checking ? l10n.checkingSources : l10n.checkSources,
                style: AppText.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          )
        : OutlinedButton.icon(
            onPressed: _checking || widget.episode == null
                ? null
                : () => unawaited(_check(full: true, force: true)),
            icon: _checking
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.radar_rounded, size: 18),
            label: Text(
              _checking ? l10n.checkingSources : l10n.checkSources,
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: AppColors.accent,
              side: BorderSide(color: AppColors.hairline),
            ),
          );

    return Padding(
      padding: widget.isTv
          ? const EdgeInsets.fromLTRB(48, 24, 48, 8)
          : const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.sourceTransparencyTitle,
            style: AppText.headline.copyWith(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.sourceTransparencyBody,
            style: AppText.caption.copyWith(color: AppColors.textSecondary),
          ),
          if (last != null) ...[
            const SizedBox(height: 10),
            Semantics(
              label:
                  '${l10n.lastSuccessfulSource}: '
                  '${last.at == null ? last.name : l10n.lastSuccessfulSourceValue(last.name, _timeText(context, last.at!))}',
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        last.at == null
                            ? '${l10n.lastSuccessfulSource}: ${last.name}'
                            : '${l10n.lastSuccessfulSource}: '
                                  '${last.quality == null ? l10n.lastSuccessfulSourceValue(last.name, _timeText(context, last.at!)) : l10n.lastSuccessfulSourceQuality(last.name, last.quality!, _timeText(context, last.at!))}',
                        style: AppText.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        l10n.sourceTransparencyEmpty,
                        style: AppText.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final row in shown) _row(context, row),
                        if (more > 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              l10n.smartMoreTitles(more),
                              style: AppText.caption.copyWith(
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          checkButton,
          if (retryAt != null) ...[
            const SizedBox(height: 8),
            Text(
              l10n.sourceTransparencyRetryAt(_timeText(context, retryAt)),
              style: AppText.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
