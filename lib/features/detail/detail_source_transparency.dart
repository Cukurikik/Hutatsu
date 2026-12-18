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
// and probe nothing. While the toggle is off every production
// candidate — direct or sweep — must be proven non-NSFW by its
// own ecosystem over everything installed on the device
// (allInstalled/allRepos, never the active profile's view);
// unknown or unflagged-ecosystem sources fail closed. Stremio
// is never a candidate: its addons sit behind credential-
// bearing manifest URLs collapsed into one pseudo-source.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../../core/aniyomi/aniyomi_provider.dart';
import '../../core/di/injector.dart';
import '../../core/hayase/hayase_manager.dart';
import '../../core/hayase/hayase_ref.dart';
import '../../core/ireader/ireader_manager.dart';
import '../../core/kotatsu/kotatsu_manager.dart';
import '../../core/mangayomi/mangayomi_manager.dart';
import '../../core/mihon/mihon_manager.dart';
import '../../core/nuvio/nuvio_manager.dart';
import '../../core/seanime/seanime_manager.dart';
import '../../core/seanime/seanime_ref.dart';
import '../../core/shosetsu/shosetsu_manager.dart';
import '../../core/shosetsu/shosetsu_repo_url.dart';
import '../../core/tsundoku/tsundoku_manager.dart';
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
import '../../core/provider/provider_repo_registry.dart';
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

  String _checkKey(
    SourceTransparencyContext ctx,
    List<({EntityId id, String name})> candidates,
  ) {
    final ep = widget.episode;
    final epHash = ep == null
        ? 'none'
        : sourceTransparencyTitleKey(widget.item.sourceId, ShowUrl(ep.url));
    // Owner+profile hash, never profileId alone: profile ids
    // collide across accounts, cached rows must not.
    final who = ctx.profileId == null
        ? 'unknown'
        : sourceTransparencyIdentityHash(ctx.identityKey, ctx.profileId!);
    // The visible candidate set is part of the key: a source
    // installed/uninstalled or an NSFW flag learned late
    // changes the set, and a snapshot cached for the old set
    // must neither suppress the new set's auto-check nor
    // resurrect its rows.
    final candHash = sourceTransparencyCandidatesHash([
      for (final c in candidates) c.id,
    ]);
    return '$who|$_titleKey|$epHash|${widget.category}|$candHash';
  }

  /// Adult marking from every metadata surface the title
  /// carries: explicit flags, detail AND item genres, detail
  /// tags, and adult markers in any title spelling (the
  /// spotlight rule). A source that only marks the listing
  /// item — or only a tag/title — must close the section
  /// exactly like an explicit flag does.
  bool _metadataAdult() {
    final detail = widget.detail;
    final item = widget.item;
    bool adultName(String? name) =>
        name != null && name.isNotEmpty && isAdultGenreName(name);
    return detail.isAdult ||
        item.isAdult ||
        detail.genres.any(isAdultGenreName) ||
        item.genres.any(isAdultGenreName) ||
        detail.tags.any((t) => isAdultGenreName(t.name)) ||
        adultName(item.title) ||
        adultName(item.englishTitle) ||
        adultName(detail.title) ||
        adultName(detail.englishTitle) ||
        adultName(detail.nativeTitle) ||
        detail.synonyms.any(adultName);
  }

  SourceTransparencyContext _readContext() {
    final override = widget.contextOverride;
    if (override != null) {
      // The test seam may narrow the context, never widen it
      // past the title's own adult marking.
      return override.copyWith(
        titleAdult: override.titleAdult || _metadataAdult(),
      );
    }
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final prefs = sl.isRegistered<PlaybackPrefs>()
        ? sl<PlaybackPrefs>()
        : null;
    final titleAdult = _metadataAdult();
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

  /// NSFW-flagged source ids from EVERY ecosystem that carries
  /// a flag, enumerated over everything installed on the
  /// device (allInstalled / allRepos), never the active
  /// profile's view: an NSFW flag is a safety property, not a
  /// visibility one, and a direct title opened from another
  /// profile's source must be filtered exactly like a
  /// candidate. A manager whose store cannot be read right
  /// now contributes nothing here — [_provenNonNsfw] is the
  /// fail-closed half that then refuses its candidates.
  Set<EntityId> _nsfwSourceIds() {
    final ids = <EntityId>{};
    void collect(void Function() read) {
      try {
        read();
      } catch (_) {
        // Unreadable ecosystem: no flags learned; proof below
        // fails closed for its candidates instead.
      }
    }

    if (sl.isRegistered<ProviderRegistry>()) {
      collect(
        () => ids.addAll(
          sl<ProviderRegistry>().nsfwSourceIds().map(EntityId.new),
        ),
      );
    }
    if (sl.isRegistered<AniyomiManager>()) {
      collect(() {
        for (final p in sl<AniyomiManager>().allInstalled) {
          if (p is AniyomiProvider && p.info.nsfw) {
            ids.add(EntityId(p.sourceId));
          }
        }
      });
    }
    // CloudStream: a plugin flagged NSFW in its repo catalog
    // (or advertising the NSFW TvType) is filtered exactly like
    // the JS/Aniyomi ones — never shown, never probed, and the
    // cache/last-successful re-filter through candidates drops
    // it too while the toggle is off.
    if (sl.isRegistered<CloudStreamManager>()) {
      collect(
        () => ids.addAll(
          sl<CloudStreamManager>().nsfwSourceIds().map(EntityId.new),
        ),
      );
    }
    if (sl.isRegistered<MihonManager>()) {
      collect(() {
        for (final p in sl<MihonManager>().allInstalled) {
          if (p.info.nsfw) ids.add(EntityId(p.sourceId));
        }
      });
    }
    if (sl.isRegistered<TsundokuManager>()) {
      collect(() {
        for (final p in sl<TsundokuManager>().allInstalled) {
          if (p.info.nsfw) ids.add(EntityId(p.sourceId));
        }
      });
    }
    if (sl.isRegistered<IReaderManager>()) {
      collect(() {
        for (final p in sl<IReaderManager>().allInstalled) {
          if (p.info.nsfw) ids.add(EntityId(p.sourceId));
        }
      });
    }
    if (sl.isRegistered<KotatsuManager>()) {
      collect(() {
        for (final p in sl<KotatsuManager>().allInstalled) {
          if (p.info.nsfw) ids.add(EntityId(p.sourceId));
        }
      });
    }
    if (sl.isRegistered<MangayomiManager>()) {
      collect(() {
        for (final i in sl<MangayomiManager>().allInstalled) {
          if (i.source.isNsfw) ids.add(EntityId(i.source.key));
        }
      });
    }
    if (sl.isRegistered<HayaseManager>()) {
      collect(() {
        for (final repo in sl<HayaseManager>().allRepos) {
          for (final ext in repo.extensions) {
            if (ext.isNsfw) {
              ids.add(EntityId(hayaseSourceId(repo.tag, ext.id)));
            }
          }
        }
      });
    }
    if (sl.isRegistered<SeanimeManager>()) {
      collect(() {
        for (final repo in sl<SeanimeManager>().allRepos) {
          for (final ext in repo.extensions) {
            if (ext.isNsfw) {
              ids.add(EntityId(seanimeSourceId(repo.tag, ext.id)));
            }
          }
        }
      });
    }
    if (sl.isRegistered<ShosetsuManager>()) {
      collect(() {
        for (final repo in sl<ShosetsuManager>().allRepos) {
          for (final script in repo.scripts) {
            if (script.isNsfw) {
              ids.add(EntityId(shosetsuSourceId(repo.tag, script.id)));
            }
          }
        }
      });
    }
    final override = widget.nsfwSourceIdsOverride;
    if (override != null) ids.addAll(override);
    return ids;
  }

  /// Whether [id] is PROVEN non-NSFW by its own ecosystem,
  /// over everything installed on the device. While the 18+
  /// toggle is off this proof is required of every production
  /// candidate — direct or sweep: an uninstalled, unknown,
  /// unreadable or unflagged-ecosystem (LNReader/Nuvio carry
  /// no NSFW flag at all) source cannot be proven safe, so it
  /// is neither named nor probed (fail-closed, the iOS
  /// known-safe allowlist rule). JS sources prove themselves
  /// through the repo-manifest known-safe set, which already
  /// excludes anything any manifest flags.
  bool _provenNonNsfw(EntityId id, Set<EntityId> nsfw) {
    if (nsfw.contains(id)) return false;
    try {
      if (id.startsWith('ani:')) {
        if (!sl.isRegistered<AniyomiManager>()) return false;
        return sl<AniyomiManager>().allInstalled.any(
          (p) =>
              '${p.sourceId}' == '$id' && p is AniyomiProvider && !p.info.nsfw,
        );
      }
      if (id.startsWith('cs:')) {
        if (!sl.isRegistered<CloudStreamManager>()) return false;
        final p = sl<CloudStreamManager>().get(SourceId(id));
        return p is CloudStreamProvider && !p.isNsfw;
      }
      if (id.startsWith('mihon:')) {
        if (!sl.isRegistered<MihonManager>()) return false;
        return sl<MihonManager>().allInstalled.any(
          (p) => '${p.sourceId}' == '$id' && !p.info.nsfw,
        );
      }
      if (id.startsWith('tsun:')) {
        if (!sl.isRegistered<TsundokuManager>()) return false;
        return sl<TsundokuManager>().allInstalled.any(
          (p) => '${p.sourceId}' == '$id' && !p.info.nsfw,
        );
      }
      if (id.startsWith('iread:')) {
        if (!sl.isRegistered<IReaderManager>()) return false;
        return sl<IReaderManager>().allInstalled.any(
          (p) => '${p.sourceId}' == '$id' && !p.info.nsfw,
        );
      }
      if (id.startsWith('kota:')) {
        if (!sl.isRegistered<KotatsuManager>()) return false;
        return sl<KotatsuManager>().allInstalled.any(
          (p) => '${p.sourceId}' == '$id' && !p.info.nsfw,
        );
      }
      if (id.startsWith('mg:')) {
        if (!sl.isRegistered<MangayomiManager>()) return false;
        return sl<MangayomiManager>().allInstalled.any(
          (i) => i.source.key == '$id' && !i.source.isNsfw,
        );
      }
      if (id.startsWith(hayaseSourcePrefix)) {
        if (!sl.isRegistered<HayaseManager>()) return false;
        return sl<HayaseManager>().allRepos.any(
          (repo) => repo.extensions.any(
            (ext) =>
                '${hayaseSourceId(repo.tag, ext.id)}' == '$id' && !ext.isNsfw,
          ),
        );
      }
      if (id.startsWith(seanimeSourcePrefix)) {
        if (!sl.isRegistered<SeanimeManager>()) return false;
        return sl<SeanimeManager>().allRepos.any(
          (repo) => repo.extensions.any(
            (ext) =>
                '${seanimeSourceId(repo.tag, ext.id)}' == '$id' && !ext.isNsfw,
          ),
        );
      }
      if (id.startsWith(shosetsuSourcePrefix)) {
        if (!sl.isRegistered<ShosetsuManager>()) return false;
        return sl<ShosetsuManager>().allRepos.any(
          (repo) => repo.scripts.any(
            (script) =>
                shosetsuSourceId(repo.tag, script.id) == '$id' &&
                !script.isNsfw,
          ),
        );
      }
      // Any other prefixed id (lnr:, nuvio:, echo:, metadata
      // catalogues, unknown ecosystems) carries no proof here.
      if (id.contains(':')) return false;
      // Bare id: a JS provider, proven only by a repo manifest
      // that lists it without an NSFW flag.
      if (!sl.isRegistered<ProviderRegistry>()) return false;
      return sl<ProviderRegistry>()
          .knownSafeSourceIds()
          .contains(SourceId(id));
    } catch (_) {
      return false;
    }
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
                // detailSourceLabel reads the registry/CS
                // manager unguarded; before they register
                // (early boot) the friendly id is the label.
                name:
                    sl.isRegistered<ProviderRegistry>() &&
                        sl.isRegistered<CloudStreamManager>()
                    ? detailSourceLabel(id, url: widget.item.url)
                    : friendlyDetailSourceId(id),
              ),
            ];
    }
    // Stremio is never a transparency candidate — not as a
    // direct source and not in the sweep list. Its addons are
    // reached through credential-bearing manifest URLs held
    // in secure storage, collapsed behind one pseudo-source;
    // probing them from Detail (auto-check included) would
    // fan out to every configured addon, and a row could not
    // honestly name which one answered.
    final visible = [
      for (final c in all)
        if (c.id != EntityId(stremioSourceId)) c,
    ];
    if (ctx.adultToggle18) return visible;
    final nsfw = _nsfwSourceIds();
    if (override != null) {
      // Test seam: fake ids have no ecosystem to prove
      // themselves through; the NSFW set still filters them.
      return [for (final c in visible) if (!nsfw.contains(c.id)) c];
    }
    // Production, toggle off: proof required of every
    // candidate, direct and sweep alike (fail-closed).
    return [
      for (final c in visible)
        if (_provenNonNsfw(c.id, nsfw)) c,
    ];
  }

  /// A Stremio title, whether the item or the loaded detail
  /// names it: the section stays hidden entirely (see the
  /// candidate rule above).
  bool get _isStremioTitle =>
      widget.item.sourceId == stremioSourceId ||
      widget.detail.sourceId == stremioSourceId;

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
      for (final c in candidates)
        if (byId[c.id] case final row?)
          // Health/quality carry over; the NAME is today's
          // candidate name, never a stale one from a previous
          // candidate set.
          SourceTransparencyRow(
            sourceId: row.sourceId,
            name:
                sanitizeTransparencyLabel(c.name) ??
                sanitizeTransparencyLabel(c.id) ??
                '—',
            health: row.health,
            qualities: row.qualities,
            subtitleLanguages: row.subtitleLanguages,
            checkedAt: row.checkedAt,
            isLastSuccessful: row.isLastSuccessful,
          )
        else
          _initialRow(c),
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
      // The health record's timestamp is not when this
      // cooldown was learned; showing it would date the
      // rate-limit verdict with stale evidence.
      checkedAt = null;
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
    if (!ctx.allowed || _isStremioTitle) {
      _rows = const [];
      _last = null;
      _candidateFingerprint = '';
      return;
    }
    final candidates = _candidates(ctx);
    _candidateFingerprint = _fingerprintOf(candidates);
    _last = _readLast(ctx, candidates);
    var rows = [for (final c in candidates) _initialRow(c)];
    final cached = _gate.cached(_checkKey(ctx, candidates));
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

  /// Ecosystem managers whose install/flag changes must
  /// refresh the candidate set: a source installed,
  /// uninstalled or newly flagged NSFW while Detail is open
  /// re-filters the rows and cancels any running check,
  /// instead of leaving the mount-time candidate set on
  /// screen until the page is reopened.
  final List<Listenable> _managerListeners = [];

  /// Fingerprint of the candidate set the rows were built
  /// from; manager notifications that change neither the
  /// candidates nor their names must not cancel a running
  /// sweep (update checks notify too).
  String _candidateFingerprint = '';

  String _fingerprintOf(List<({EntityId id, String name})> candidates) =>
      candidates.map((c) => '${c.id}\u0002${c.name}').join('\u0001');

  void _onManagerChanged() {
    if (!mounted) return;
    final ctx = _readContext();
    final fingerprint = ctx.allowed && !_isStremioTitle
        ? _fingerprintOf(_candidates(ctx))
        : '';
    if (fingerprint == _candidateFingerprint) return;
    _onContextChanged();
  }

  void _listenManagers() {
    void add<T extends Listenable>() {
      if (sl.isRegistered<T>()) {
        final manager = sl<T>();
        manager.addListener(_onManagerChanged);
        _managerListeners.add(manager);
      }
    }

    add<AniyomiManager>();
    add<CloudStreamManager>();
    add<MihonManager>();
    add<TsundokuManager>();
    add<IReaderManager>();
    add<KotatsuManager>();
    add<MangayomiManager>();
    add<HayaseManager>();
    add<SeanimeManager>();
    add<ShosetsuManager>();
    add<NuvioManager>();
    // JS NSFW flags live in the repo-manifest cache, which has
    // no ChangeNotifier: watch both Hive boxes so a manifest
    // landing (or a source install) refreshes candidates and
    // flags the same way a manager notification does.
    for (final boxName in [
      ProviderRegistry.boxName,
      ProviderReposRegistry.boxName,
    ]) {
      if (Hive.isBoxOpen(boxName)) {
        _boxWatches.add(
          Hive.box<dynamic>(boxName).watch().listen(
            (_) => _onManagerChanged(),
          ),
        );
      }
    }
  }

  final List<StreamSubscription<dynamic>> _boxWatches = [];

  @override
  void initState() {
    super.initState();
    _reset(scheduleAuto: true);
    _listenManagers();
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
    // Every metadata surface _metadataAdult reads is compared,
    // plus the direct source, the candidate seam and the full
    // context seam: any of them changing re-evaluates the gate
    // and the candidate set instead of showing mount-time rows.
    String join(List<String> xs) => xs.join('\u0001');
    final adultChanged =
        old.detail.isAdult != widget.detail.isAdult ||
        old.item.isAdult != widget.item.isAdult ||
        join(old.detail.genres) != join(widget.detail.genres) ||
        join(old.item.genres) != join(widget.item.genres) ||
        join([for (final t in old.detail.tags) t.name]) !=
            join([for (final t in widget.detail.tags) t.name]) ||
        old.item.title != widget.item.title ||
        old.item.englishTitle != widget.item.englishTitle ||
        old.detail.title != widget.detail.title ||
        old.detail.englishTitle != widget.detail.englishTitle ||
        old.detail.nativeTitle != widget.detail.nativeTitle ||
        join(old.detail.synonyms) != join(widget.detail.synonyms);
    final oc = old.contextOverride;
    final nc = widget.contextOverride;
    final contextChanged =
        oc?.identityLoaded != nc?.identityLoaded ||
        oc?.isKids != nc?.isKids ||
        oc?.isGuest != nc?.isGuest ||
        oc?.isIncognito != nc?.isIncognito ||
        oc?.titleAdult != nc?.titleAdult ||
        oc?.adultToggle18 != nc?.adultToggle18 ||
        oc?.profileId != nc?.profileId ||
        oc?.identityKey != nc?.identityKey;
    String candKey(List<({EntityId id, String name})>? xs) => xs == null
        ? ''
        : xs.map((c) => '${c.id}\u0002${c.name}').join('\u0001');
    final candidatesChanged =
        candKey(old.candidatesOverride) !=
            candKey(widget.candidatesOverride) ||
        join([
              for (final id in old.nsfwSourceIdsOverride ?? const <EntityId>{})
                '$id',
            ]) !=
            join([
              for (final id
                  in widget.nsfwSourceIdsOverride ?? const <EntityId>{})
                '$id',
            ]) ||
        old.autoSourceOverride != widget.autoSourceOverride;
    if (adultChanged ||
        contextChanged ||
        candidatesChanged ||
        old.item.url != widget.item.url ||
        old.item.sourceId != widget.item.sourceId ||
        old.detail.url != widget.detail.url ||
        old.detail.sourceId != widget.detail.sourceId ||
        old.episode?.url != widget.episode?.url ||
        old.episode?.id != widget.episode?.id ||
        old.category != widget.category) {
      _generation++;
      _reset(scheduleAuto: true);
    }
  }

  @override
  void dispose() {
    _generation++;
    _autoTimer?.cancel();
    for (final manager in _managerListeners) {
      manager.removeListener(_onManagerChanged);
    }
    _managerListeners.clear();
    for (final watch in _boxWatches) {
      unawaited(watch.cancel());
    }
    _boxWatches.clear();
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
        _isStremioTitle) {
      return;
    }
    final generation = _generation;
    final candidates = _candidates(ctx);
    if (candidates.isEmpty) {
      // Every candidate was filtered out since the rows were
      // built (flag learned, uninstall, toggle): clear them
      // instead of leaving stale rows named on screen.
      if (mounted && (_rows.isNotEmpty || _last != null)) {
        setState(() {
          _rows = const [];
          _last = null;
          _checking = false;
        });
      }
      return;
    }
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
      key: _checkKey(ctx, candidates),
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
      // A retry time only when a retry is actually owed:
      // failure backoff, or a refused sweep. After a
      // successful sweep the min-interval alone is not a
      // "retry at" message.
      _retryAt =
          _gate.backoffUntil(_checkKey(ctx, candidates)) ??
          (snapshot == null
              ? _gate.nextSweepAt(_checkKey(ctx, candidates))
              : null);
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
    if (!ctx.allowed || _isStremioTitle) {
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
