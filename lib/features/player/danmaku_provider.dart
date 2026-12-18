import 'dart:async';

import '../../core/types/id_url_types.dart';
import 'danmaku_overlay.dart';

/// Provider wiring for danmaku (bullet comments).
///
/// The overlay seam deliberately shipped without a feed. This file is the
/// host side of that seam: a provider resolves timed items for one episode,
/// the registry tries providers in order, and [DanmakuFeed] schedules the
/// result against the player's real position stream.
///
/// Binding rules:
/// * Nothing is requested until the user has opted in AND the fail-closed
///   [DanmakuGateContext] is open. Kids, incognito, an unloaded identity,
///   or unproven-safe content without the 18+ toggle therefore causes no
///   provider call at all — not merely a hidden overlay.
/// * Provider output is untrusted: it is capped, sorted, de-duplicated,
///   and still passes through [DanmakuOverlayController.add], which
///   sanitises text and enforces the active-item cap. Item text and
///   request identity are never logged here.
/// * A provider failure is silent and failover continues. There is no
///   retry loop: danmaku is decorative, and a broken source must never
///   disturb playback.
/// * The production registry is empty until a real source is chosen.
///   An empty registry is an honest no-feed state, never synthetic
///   comments.
const int kDanmakuMaxTimedItems = 5000;
const int kDanmakuMaxBurstPerTick = 24;

/// Identity of the episode a provider is asked about.
///
/// Only stable playback identity is carried. In particular there is no
/// user/profile/account field: a danmaku source needs to know what is
/// playing, never who is watching.
class DanmakuRequest {
  const DanmakuRequest({
    required this.sourceId,
    required this.episodeId,
    required this.episodeUrl,
    this.showUrl,
    this.showTitle,
    this.episodeNumber,
    this.season,
    this.category,
    this.malId,
    this.tmdbId,
    this.tmdbIsTv = false,
    this.imdbId,
  });

  final SourceId sourceId;
  final EpisodeId episodeId;
  final EpisodeUrl episodeUrl;
  final ShowUrl? showUrl;
  final String? showTitle;
  final double? episodeNumber;
  final int? season;
  final String? category;
  final MalId? malId;
  final TmdbId? tmdbId;
  final bool tmdbIsTv;
  final ImdbId? imdbId;

  /// Reload identity. A title correction alone does not reload, but
  /// source/show/episode/category and catalogue matching metadata do:
  /// a provider may match by any of those fields.
  String get key => [
    sourceId,
    showUrl ?? '',
    episodeId,
    episodeUrl,
    category ?? '',
    episodeNumber?.toString() ?? '',
    season?.toString() ?? '',
    malId?.toString() ?? '',
    tmdbId?.toString() ?? '',
    tmdbIsTv ? 'tv' : 'movie',
    imdbId ?? '',
  ].join('\u0000');

  @override
  bool operator ==(Object other) =>
      other is DanmakuRequest &&
      other.sourceId == sourceId &&
      other.episodeId == episodeId &&
      other.episodeUrl == episodeUrl &&
      other.showUrl == showUrl &&
      other.showTitle == showTitle &&
      other.episodeNumber == episodeNumber &&
      other.season == season &&
      other.category == category &&
      other.malId == malId &&
      other.tmdbId == tmdbId &&
      other.tmdbIsTv == tmdbIsTv &&
      other.imdbId == imdbId;

  @override
  int get hashCode => Object.hash(
    sourceId,
    episodeId,
    episodeUrl,
    showUrl,
    showTitle,
    episodeNumber,
    season,
    category,
    malId,
    tmdbId,
    tmdbIsTv,
    imdbId,
  );
}

/// One provider item pinned to a playback offset.
class DanmakuTimedItem {
  const DanmakuTimedItem({required this.offset, required this.item});

  final Duration offset;
  final HutatsuDanmakuItem item;
}

/// A danmaku source. Implementations own their transport and parsing;
/// they receive a request only after opt-in + gate checks pass.
abstract interface class DanmakuProvider {
  /// Stable provider id for ordering/diagnostics. Never item text.
  String get id;

  Future<List<DanmakuTimedItem>> load(DanmakuRequest request);
}

/// Ordered provider failover with untrusted-output normalisation.
class DanmakuProviderRegistry {
  DanmakuProviderRegistry([
    Iterable<DanmakuProvider> providers = const [],
    this.timeout = const Duration(seconds: 10),
    this.totalTimeout = const Duration(seconds: 15),
  ]) : providers = List.unmodifiable(providers);

  final List<DanmakuProvider> providers;

  /// Per-provider ceiling. A hanging decorative source falls through
  /// instead of holding the feed (or a later provider) forever.
  final Duration timeout;

  /// Whole-registry ceiling across sequential failover.
  final Duration totalTimeout;

  bool get isEmpty => providers.isEmpty;

  /// First provider returning a non-empty usable feed wins. Empty,
  /// unusable, and throwing providers fall through to the next one.
  Future<List<DanmakuTimedItem>> load(DanmakuRequest request) async {
    final deadline = DateTime.now().add(totalTimeout);
    for (final provider in providers) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) break;
      try {
        final items = normalizeDanmakuItems(
          await provider
              .load(request)
              .timeout(remaining < timeout ? remaining : timeout),
        );
        if (items.isNotEmpty) return items;
      } on Object {
        // Decorative feed: no log (errors can embed URLs/titles), no
        // retry, and playback is never disturbed.
        continue;
      }
    }
    return const [];
  }
}

/// Caps, sorts, and de-duplicates untrusted provider output.
///
/// Negative offsets are dropped. Exact duplicates (same offset, type,
/// colour, and sanitised text) collapse. At most the first
/// `maxItems * 4` raw entries are scanned; within that bounded scan the
/// retained items are the earliest `maxItems` after sorting. Text is
/// length-bounded before sanitising and only the sanitised text is
/// retained, so neither regex work nor scheduler memory scales with a
/// hostile provider's raw string size.
List<DanmakuTimedItem> normalizeDanmakuItems(
  Iterable<DanmakuTimedItem> raw, {
  int maxItems = kDanmakuMaxTimedItems,
}) {
  if (maxItems <= 0) return const [];
  final seen = <String>{};
  final items = <DanmakuTimedItem>[];
  for (final timed in raw.take(maxItems * 4)) {
    if (timed.offset.isNegative) continue;
    final bounded = timed.item.text.length <= 512
        ? timed.item.text
        : String.fromCharCodes(timed.item.text.runes.take(512));
    final text = sanitizeDanmakuText(bounded);
    if (text == null) continue;
    final key = [
      timed.offset.inMilliseconds,
      timed.item.type.name,
      timed.item.color.toARGB32(),
      text,
    ].join('\u0000');
    if (!seen.add(key)) continue;
    items.add(
      DanmakuTimedItem(
        offset: timed.offset,
        item: HutatsuDanmakuItem(
          text,
          type: timed.item.type,
          color: timed.item.color,
        ),
      ),
    );
  }
  items.sort((a, b) => a.offset.compareTo(b.offset));
  if (items.length > maxItems) items.length = maxItems;
  return List.unmodifiable(items);
}

/// Schedules a provider feed into a [DanmakuOverlayController].
///
/// The host calls [update] whenever request/opt-in/gate/playing changes
/// and [onPosition] for player position ticks. Loading starts only in
/// the enabled state. Closing the gate clears the overlay, invalidates
/// any in-flight load, and drops the loaded feed; reopening reloads
/// rather than resurrecting comments fetched under an older identity
/// or profile state.
class DanmakuFeed {
  DanmakuFeed({
    required this.registry,
    required this.controller,
    this.maxBurstPerTick = kDanmakuMaxBurstPerTick,
  });

  final DanmakuProviderRegistry registry;
  final DanmakuOverlayController controller;
  final int maxBurstPerTick;

  DanmakuRequest? _request;
  bool _enabled = false;
  bool _playing = false;
  bool _disposed = false;
  int _generation = 0;
  String? _loadedKey;
  String? _loadingKey;
  List<DanmakuTimedItem> _items = const [];
  int _cursor = 0;
  Duration _lastPosition = Duration.zero;
  bool _hasPosition = false;

  /// Whether a feed for the current request has finished loading.
  bool get loaded => _loadedKey != null && _loadedKey == _request?.key;

  /// Number of scheduled items currently held (diagnostics/tests).
  int get itemCount => _items.length;

  void update({
    required DanmakuRequest request,
    required bool optIn,
    required DanmakuGateContext gate,
    required bool playing,
  }) {
    if (_disposed) return;
    final enabled = optIn && gate.canShow;
    final requestChanged = _request?.key != request.key;
    _request = request;
    _playing = playing;

    if (!enabled) {
      if (_enabled || _items.isNotEmpty || _loadingKey != null) {
        _generation++;
        _items = const [];
        _loadedKey = null;
        _loadingKey = null;
        _cursor = 0;
        controller.clear();
      }
      _enabled = false;
      return;
    }

    final wasEnabled = _enabled;
    _enabled = true;
    if (requestChanged) {
      _generation++;
      _items = const [];
      _loadedKey = null;
      _loadingKey = null;
      _cursor = 0;
      _hasPosition = false;
      controller.clear();
    }
    if ((!wasEnabled || requestChanged) && _loadingKey != request.key) {
      unawaited(_load(request));
    }
  }

  Future<void> _load(DanmakuRequest request) async {
    if (registry.isEmpty) {
      _loadedKey = request.key;
      _items = const [];
      return;
    }
    final generation = _generation;
    _loadingKey = request.key;
    final items = await registry.load(request);
    if (_disposed ||
        generation != _generation ||
        !_enabled ||
        _request?.key != request.key) {
      return;
    }
    _loadingKey = null;
    _loadedKey = request.key;
    _items = items;
    _cursor = _hasPosition ? _lowerBound(_lastPosition) : 0;
  }

  /// Offers every item due at [position].
  ///
  /// Normal forward playback emits items in (last, position]. A seek
  /// (backwards, or a forward jump over more than the burst window)
  /// repositions the cursor without replaying the skipped span. Items
  /// are never emitted while paused or gated off.
  void onPosition(Duration position) {
    if (_disposed) return;
    final previous = _lastPosition;
    final hadPosition = _hasPosition;
    // The raw player position stream fires per decoded frame. Coarse
    // ticks are plenty for danmaku and keep paused/gated ticks O(1).
    if (hadPosition &&
        position >= previous &&
        position - previous < const Duration(milliseconds: 50)) {
      return;
    }
    _lastPosition = position;
    _hasPosition = true;
    if (!_enabled || !_playing || _items.isEmpty) {
      if (_items.isNotEmpty) _cursor = _firstAfter(position);
      return;
    }
    if (!hadPosition || position < previous) {
      _cursor = _lowerBound(position);
      return;
    }
    // A large forward jump is a seek, not a burst to replay. Small
    // position steps emit due items, bounded by maxBurstPerTick.
    if (position - previous > const Duration(seconds: 5)) {
      _cursor = _lowerBound(position);
      return;
    }
    if (!controller.attached) {
      // Overlay has not rebuilt/re-attached yet (resume, gate reopen).
      // Keep the cursor where it is and retry next tick; the burst cap
      // below still prevents a stale backlog dump once attached.
      _lastPosition = previous;
      return;
    }
    var emitted = 0;
    while (_cursor < _items.length &&
        _items[_cursor].offset <= position &&
        emitted < maxBurstPerTick) {
      if (_items[_cursor].offset >= previous) {
        controller.add(_items[_cursor].item);
        emitted++;
      }
      _cursor++;
    }
    // If the burst cap stopped us, skip the rest of this tick's span:
    // stale comments surfacing seconds late are worse than dropping.
    while (_cursor < _items.length && _items[_cursor].offset <= position) {
      _cursor++;
    }
  }

  /// First item at or after [position] (seek/resume landing exactly on
  /// an item keeps it eligible).
  int _lowerBound(Duration position) {
    var lo = 0;
    var hi = _items.length;
    while (lo < hi) {
      final mid = lo + ((hi - lo) >> 1);
      if (_items[mid].offset < position) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// First item strictly after [position] (paused/gated span is skipped).
  int _firstAfter(Duration position) {
    var lo = 0;
    var hi = _items.length;
    while (lo < hi) {
      final mid = lo + ((hi - lo) >> 1);
      if (_items[mid].offset <= position) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _items = const [];
    _loadedKey = null;
    _loadingKey = null;
    controller.clear();
  }
}
