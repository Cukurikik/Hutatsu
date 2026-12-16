import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../mode/content_mode.dart';
import '../platform/platform_info.dart';
import '../models/episode.dart';
import '../notify/subscription_store.dart';
import '../playback/watch_history.dart';
import '../reading/read_history.dart';
import '../repository/catalogue_repository.dart';
import '../time/clock.dart';
import 'chapter_download.dart';
import 'chapter_download_store.dart';
import 'chapter_downloader.dart';
import 'download_manager.dart';
import 'download_prefs.dart';
import 'download_record.dart';
import 'smart_download.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Production [NetworkGate]. Android answers through the existing
/// download MethodChannel (`ConnectivityManager.isActiveNetworkMetered`,
/// the same signal the torrent engine uses; the channel name is the
/// preserved legacy identifier, reused rather than re-typed). Every
/// other platform has no metered signal in Dart, so it honestly reports
/// [NetworkGateState.unknown] and Wi-Fi-only smart downloads stay held
/// there until the user turns Wi-Fi-only off.
class PlatformNetworkGate implements NetworkGate {
  PlatformNetworkGate({PlatformInfo? platform, MethodChannel? channel})
    : _platform = platform ?? PlatformInfo.system(),
      _channel = channel ?? DownloadManager.downloadChannel;

  final PlatformInfo _platform;
  final MethodChannel _channel;

  @override
  Future<NetworkGateState> state() async {
    if (!_platform.isAndroid) return NetworkGateState.unknown;
    try {
      final metered = await _channel.invokeMethod<bool>('isMetered');
      if (metered == null) return NetworkGateState.none;
      return metered ? NetworkGateState.metered : NetworkGateState.wifi;
    } catch (_) {
      return NetworkGateState.unknown;
    }
  }
}

/// The engine surface the smart executor needs. Production wires this to
/// [DownloadManager] + [ChapterDownloader]/[ChapterDownloadStore]; tests
/// wire a fake. Every mutating method goes through the EXISTING download
/// paths — smart downloads never bypass torrent consent, never resolve a
/// source themselves, and DASH stays undownloadable exactly as manual.
abstract interface class SmartDownloadHost {
  List<SmartItem> items();
  SmartItem? itemById(String id);
  List<SmartAnchor> anchors();

  /// Followed shows with fresh episode/chapter lists. [freshBySourceUrl]
  /// carries lists the subscription checker just fetched (key
  /// `sourceId|url`) so they are not fetched twice.
  Future<List<SmartShowInput>> shows(
    Map<String, List<Episode>> freshBySourceUrl,
  );

  SmartItem? existingFor(SmartShowInput show, Episode episode);

  /// True while a MANUAL download is queued/resolving. Manual work the
  /// user asked for explicitly goes first; smart dispatch waits for the
  /// next engine change instead of jumping the FIFO queues.
  bool get manualQueued;

  Future<void> enqueueVideo(
    SmartShowInput show,
    List<Episode> episodes,
    String profileId,
    int nowMs,
  );
  Future<void> enqueueChapters(
    SmartShowInput show,
    List<Episode> chapters,
    String profileId,
  );
  Future<void> evict(SmartItem item);
  Future<void> stampFinished(String id, bool isChapter, int nowMs);
  Future<void> recordFailure(
    SmartItem item,
    int attempts,
    int? nextRetryAtMs,
  );
  Future<void> cancelQueuedSmart(String profileId);
}

/// Coordinator for smart downloads: single-flight planning cycles,
/// per-action revalidation, bounded retry scheduling, and the status the
/// settings UI labels honestly (waiting for Wi-Fi / storage full / size
/// unknown). Triggers while the app lives: subscription-checker callback,
/// prefs change, profile change, app resume, and smart download
/// done/failed transitions. There is no polling timer; the only timer is
/// the bounded retry backoff. Chapter downloads are foreground-only and
/// `cs:` subscriptions are checked by the native worker, so those titles
/// only smart-download while the app is open — stated in the UI.
class SmartDownloadService extends ChangeNotifier {
  SmartDownloadService({
    required this.host,
    required SmartDownloadPrefs Function() prefs,
    required String Function() profileId,
    required NetworkGate networkGate,
    Clock clock = const SystemClock(),
  }) : _prefs = prefs,
       _profileId = profileId,
       _networkGate = networkGate,
       _clock = clock;

  final SmartDownloadHost host;
  final SmartDownloadPrefs Function() _prefs;
  final String Function() _profileId;
  final NetworkGate _networkGate;
  final Clock _clock;

  SmartPlan? _lastPlan;
  SmartHoldReason? _lastHold;
  Future<void>? _running;
  bool _rerunRequested = false;
  Timer? _retryTimer;
  final Map<String, List<Episode>> _freshBySourceUrl = {};
  final Map<String, SmartItemStatus> _prevStatus = {};

  SmartPlan? get lastPlan => _lastPlan;
  SmartHoldReason? get lastHold => _lastHold;
  SmartDownloadPrefs get prefs => _prefs();

  /// Live pool snapshot for the settings label, even before a cycle ran.
  ({int poolBytes, int poolUnknownCount, int capBytes}) get poolSnapshot {
    final profile = _profileId();
    var bytes = 0;
    var unknown = 0;
    for (final i in host.items()) {
      if (i.origin != DownloadOrigin.smart ||
          i.profileId != profile ||
          i.status != SmartItemStatus.done) {
        continue;
      }
      if (i.sizeUnknown) {
        unknown++;
      } else {
        bytes += i.bytes;
      }
    }
    return (
      poolBytes: bytes,
      poolUnknownCount: unknown,
      capBytes: _prefs().clampedCapBytes,
    );
  }

  int get _nowMs => _clock.now().millisecondsSinceEpoch;

  /// One planning cycle. Concurrent triggers collapse into the running
  /// cycle plus at most one rerun, so two triggers can never double-queue.
  Future<void> runOnce() {
    final running = _running;
    if (running != null) {
      _rerunRequested = true;
      return running;
    }
    final future = _runLoop();
    _running = future;
    return future.whenComplete(() {
      if (identical(_running, future)) _running = null;
    });
  }

  Future<void> _runLoop() async {
    do {
      _rerunRequested = false;
      await _runCycle();
    } while (_rerunRequested);
  }

  Future<void> _runCycle() async {
    final prefs = _prefs();
    if (!prefs.enabled) {
      _lastPlan = const SmartPlan();
      _lastHold = SmartHoldReason.optInOff;
      notifyListeners();
      return;
    }
    final profile = _profileId();
    final network = await _networkGate.state();
    final shows = await host.shows(Map.of(_freshBySourceUrl));
    final items = host.items();
    final plan = planSmartDownloads(
      prefs: prefs,
      activeProfileId: profile,
      items: items,
      shows: shows,
      network: network,
      nowMs: _nowMs,
    );
    _lastPlan = plan;
    _lastHold = plan.waitingWifi
        ? SmartHoldReason.waitingWifi
        : plan.storageFull
        ? SmartHoldReason.storageFull
        : plan.holds.values.contains(SmartHoldReason.unknownSize)
        ? SmartHoldReason.unknownSize
        : null;
    notifyListeners();

    final anchors = host.anchors();
    SmartAnchor? anchorFor(SmartItem item) {
      for (final a in anchors) {
        if (a.sourceId == item.sourceId &&
            (a.showId == item.showId ||
                (item.showUrl != null && a.showUrl == item.showUrl))) {
          return a;
        }
      }
      return null;
    }

    bool stillCandidate(SmartItem item, {required bool needStamp}) {
      if (_profileId() != profile) return false; // profile switched mid-cycle
      final fresh = host.itemById(item.id);
      if (fresh == null) return false;
      if (needStamp && fresh.finishedObservedAtMs == null) return false;
      return smartIsEvictionCandidate(
        item: fresh,
        activeProfileId: profile,
        anchor: anchorFor(fresh),
      );
    }

    // Stamp first-observed-finished items (evictable next cycle).
    for (final id in plan.stampFinishedIds) {
      final item = host.itemById(id);
      if (item == null) continue;
      if (!stillCandidate(item, needStamp: false)) continue;
      if (item.finishedObservedAtMs != null) continue;
      try {
        await host.stampFinished(id, item.isChapter, _nowMs);
      } catch (_) {
        // A failed stamp just defers eviction a cycle; never fatal.
      }
    }

    // Evict in planner order, revalidating each item right before delete.
    for (final item in plan.evict) {
      if (!stillCandidate(item, needStamp: true)) continue;
      try {
        await host.evict(host.itemById(item.id)!);
      } catch (_) {
        // Delete failed (IO/SAF): skip this item, try the next candidate.
        // No loop, no force.
        continue;
      }
    }

    // Enqueue grouped by show, preserving planner order across shows.
    final byShow = <String, (SmartShowInput, List<Episode>)>{};
    for (final e in plan.enqueue) {
      final entry = byShow.putIfAbsent(e.show.showKey, () => (e.show, []));
      entry.$2.add(e.episode);
    }
    for (final (show, episodes) in byShow.values) {
      // Revalidate the world before each show's dispatch.
      if (!_prefs().enabled || _profileId() != profile) return;
      if (prefs.wifiOnly &&
          await _networkGate.state() != NetworkGateState.wifi) {
        _lastHold = SmartHoldReason.waitingWifi;
        notifyListeners();
        return;
      }
      if (host.manualQueued) {
        _lastHold = SmartHoldReason.manualFirst;
        notifyListeners();
        return; // engine-change trigger replans when manual clears
      }
      final fresh = episodes.where((ep) {
        final existing = host.existingFor(show, ep);
        if (existing == null) return true;
        if (existing.origin == DownloadOrigin.manual) return false;
        return existing.status != SmartItemStatus.done &&
            existing.status != SmartItemStatus.active;
      }).toList();
      if (fresh.isEmpty) continue;
      try {
        if (show.isChapter) {
          await host.enqueueChapters(show, fresh, profile);
        } else {
          await host.enqueueVideo(show, fresh, profile, _nowMs);
        }
      } catch (_) {
        // Enqueue failure is recorded by the engine as a failed record;
        // the failure transition schedules the bounded retry.
      }
    }
    _scheduleRetryTimer(profile);
    notifyListeners();
  }

  void _scheduleRetryTimer(String profile) {
    _retryTimer?.cancel();
    _retryTimer = null;
    int? earliest;
    for (final i in host.items()) {
      if (i.origin != DownloadOrigin.smart || i.profileId != profile) {
        continue;
      }
      if (i.status != SmartItemStatus.failed) continue;
      if (i.smartAttempts >= smartMaxAttempts) continue;
      final at = i.nextRetryAtMs;
      if (at == null) continue;
      if (earliest == null || at < earliest) earliest = at;
    }
    if (earliest == null) return;
    final delayMs = earliest - _nowMs;
    if (delayMs <= 0) return;
    _retryTimer = Timer(Duration(milliseconds: delayMs), () {
      unawaited(runOnce());
    });
  }

  /// Settings changed. Turning smart downloads OFF cancels queued smart
  /// work (running downloads finish; no eviction follows). Turning it on
  /// or changing any rule replans immediately.
  Future<void> onPrefsChanged() async {
    if (!_prefs().enabled) {
      _retryTimer?.cancel();
      await host.cancelQueuedSmart(_profileId());
      _lastPlan = const SmartPlan();
      _lastHold = SmartHoldReason.optInOff;
      notifyListeners();
      return;
    }
    await runOnce();
  }

  /// Profile switched: drop cached lists and replan under the new
  /// profile's own rules (usually disabled → nothing happens).
  void onProfileChanged() {
    _freshBySourceUrl.clear();
    _prevStatus.clear();
    unawaited(runOnce());
  }

  /// SubscriptionChecker callback: a fresh episode/chapter list for a
  /// subscribed show. Cached for the planner and triggers a cycle.
  void onSubscriptionEpisodes(Subscription sub, List<Episode> episodes) {
    _freshBySourceUrl['${sub.sourceId}|${sub.url}'] = episodes;
    unawaited(runOnce());
  }

  /// Engine-change observer (DownloadManager / ChapterDownloader / chapter
  /// store notifications). Smart done → replan (next window, eviction).
  /// Smart failed → record the bounded retry. Holds never reach here, so
  /// Wi-Fi/storage waits never consume retry attempts.
  void handleEngineChange() {
    var replan = false;
    for (final item in host.items()) {
      final prev = _prevStatus[item.id];
      _prevStatus[item.id] = item.status;
      if (item.origin != DownloadOrigin.smart) continue;
      if (prev == item.status) continue;
      if (item.status == SmartItemStatus.done && prev != null) {
        replan = true;
      } else if (item.status == SmartItemStatus.failed && prev != null) {
        final attempts = item.smartAttempts + 1;
        final nextRetry = attempts >= smartMaxAttempts
            ? null
            : _nowMs + smartRetryDelayMs(attempts);
        unawaited(host.recordFailure(item, attempts, nextRetry));
        replan = true;
      } else if (item.status == SmartItemStatus.unsupported &&
          prev != null) {
        // DASH-only and friends: terminal for smart, manual may still try.
        unawaited(
          host.recordFailure(item, smartMaxAttempts, null),
        );
      }
    }
    // Manual queue draining also replans a manualFirst hold.
    if (_lastHold == SmartHoldReason.manualFirst && !host.manualQueued) {
      replan = true;
    }
    if (replan && _prefs().enabled) {
      scheduleMicrotask(() => unawaited(runOnce()));
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }
}

/// Production [SmartDownloadHost] over the real engines and histories.
class EngineSmartDownloadHost implements SmartDownloadHost {
  EngineSmartDownloadHost({
    required this.manager,
    required this.chapterDownloader,
    required this.chapterStore,
    required this.repo,
    required this.watchHistory,
    required this.readHistory,
    required this.subscriptions,
  });

  final DownloadManager manager;
  final ChapterDownloader chapterDownloader;
  final ChapterDownloadStore chapterStore;
  final CatalogueRepository repo;
  final WatchHistory watchHistory;
  final ReadHistory readHistory;
  final SubscriptionStore subscriptions;

  static SmartItemStatus _videoStatus(DownloadStatus s) => switch (s) {
    DownloadStatus.done => SmartItemStatus.done,
    // finalizing/paused are ACTIVE here even though isActive omits
    // finalizing — a file being remuxed must never be evicted/re-queued.
    DownloadStatus.queued ||
    DownloadStatus.resolving ||
    DownloadStatus.downloading ||
    DownloadStatus.finalizing ||
    DownloadStatus.paused => SmartItemStatus.active,
    DownloadStatus.failed => SmartItemStatus.failed,
    DownloadStatus.unsupported => SmartItemStatus.unsupported,
    DownloadStatus.canceled => SmartItemStatus.canceled,
  };

  static SmartItem _fromRecord(DownloadRecord r) => SmartItem(
    id: r.id,
    isChapter: false,
    origin: r.origin,
    profileId: r.profileId,
    pinned: r.pinned,
    status: _videoStatus(r.status),
    bytes: r.bytesTotal,
    createdAt: r.createdAt,
    sourceId: r.sourceId,
    showId: r.showId,
    showUrl: r.showUrl,
    number: r.episodeNumber,
    isTorrent: r.isTorrent,
    finishedObservedAtMs: r.finishedObservedAtMs,
    smartAttempts: r.smartAttempts,
    nextRetryAtMs: r.nextRetryAtMs,
  );

  static SmartItem _fromChapter(ChapterDownload c) => SmartItem(
    id: c.id,
    isChapter: true,
    origin: c.origin,
    profileId: c.profileId,
    pinned: c.pinned,
    status: switch (c.status) {
      ChapterDownloadStatus.done => SmartItemStatus.done,
      ChapterDownloadStatus.queued ||
      ChapterDownloadStatus.downloading => SmartItemStatus.active,
      ChapterDownloadStatus.failed => SmartItemStatus.failed,
    },
    bytes: c.bytes,
    createdAt: c.createdAt,
    sourceId: c.sourceId,
    showId: c.showId,
    number: c.number,
    finishedObservedAtMs: c.finishedObservedAtMs,
    smartAttempts: c.smartAttempts,
    nextRetryAtMs: c.nextRetryAtMs,
  );

  List<ChapterDownload> _chapters() {
    final byId = <String, ChapterDownload>{
      for (final c in chapterStore.all()) c.id: c,
    };
    // Live records carry fresher status/progress than the store copy.
    for (final c in chapterDownloader.inFlight.values) {
      byId[c.id] = c;
    }
    return byId.values.toList();
  }

  @override
  List<SmartItem> items() => [
    for (final r in manager.all) _fromRecord(r),
    for (final c in _chapters()) _fromChapter(c),
  ];

  @override
  SmartItem? itemById(String id) {
    for (final r in manager.all) {
      if (r.id == id) return _fromRecord(r);
    }
    final live = chapterDownloader.inFlight[id];
    if (live != null) return _fromChapter(live);
    final stored = chapterStore.get(EntityId(id));
    return stored == null ? null : _fromChapter(stored);
  }

  @override
  List<SmartAnchor> anchors() => [
    for (final e in watchHistory.all())
      SmartAnchor(
        sourceId: e.sourceId,
        showId: e.showId,
        showUrl: e.showUrl,
        episodeId: e.episodeId,
        episodeUrl: e.episodeUrl,
        number: e.episodeNumber,
        finished: e.finished,
        updatedAt: e.updatedAt,
        mode: ContentMode.anime,
        category: e.category,
      ),
    for (final e in readHistory.all())
      SmartAnchor(
        sourceId: e.sourceId,
        showId: e.showId,
        showUrl: e.detailUrl,
        episodeId: e.chapterId,
        episodeUrl: e.chapterUrl,
        number: e.chapterNumber,
        finished: e.finished,
        updatedAt: e.updatedMs,
        mode: e.type.name == 'manga' ? ContentMode.manga : ContentMode.novel,
      ),
  ];

  @override
  Future<List<SmartShowInput>> shows(
    Map<String, List<Episode>> freshBySourceUrl,
  ) async {
    final out = <SmartShowInput>[];
    final watch = watchHistory.all();
    final read = readHistory.all();
    // Bounded sweep: the 20 most recently progressed titles of each kind.
    // Older titles re-enter the window as soon as progress moves again.
    for (final e in watch.take(20)) {
      final url = e.showUrl;
      var episodes = freshBySourceUrl['${e.sourceId}|$url'];
      if (episodes == null) {
        try {
          episodes = await repo
              .episodes(WebUrl(url), category: e.category, sourceId: e.sourceId)
              .timeout(const Duration(seconds: 25));
        } catch (_) {
          continue; // dead source: skip this cycle, retry next trigger
        }
      }
      final records = manager.all.where(
        (r) =>
            r.sourceId == e.sourceId &&
            (r.showId == e.showId || r.showUrl == e.showUrl),
      );
      out.add(
        SmartShowInput(
          sourceId: e.sourceId,
          showId: e.showId,
          showTitle: e.showTitle,
          showUrl: e.showUrl,
          cover: e.cover,
          coverHeaders: e.coverHeaders,
          mode: ContentMode.anime,
          category: e.category,
          // Keep the quality the user last downloaded this show at;
          // 'best' only when there is no precedent.
          quality: records.isEmpty ? 'best' : records.first.quality,
          malId: e.malId,
          anchor: SmartAnchor(
            sourceId: e.sourceId,
            showId: e.showId,
            showUrl: e.showUrl,
            episodeId: e.episodeId,
            episodeUrl: e.episodeUrl,
            number: e.episodeNumber,
            finished: e.finished,
            updatedAt: e.updatedAt,
            mode: ContentMode.anime,
            category: e.category,
          ),
          episodes: episodes,
          existingByEpisodeId: {
            for (final r in records) r.episodeId: _fromRecord(r),
          },
          existingByUrl: {
            for (final r in records) r.episodeUrl: _fromRecord(r),
          },
        ),
      );
    }
    for (final e in read.take(20)) {
      final url = e.detailUrl;
      var episodes = freshBySourceUrl['${e.sourceId}|$url'];
      if (episodes == null) {
        try {
          episodes = await repo
              .episodes(WebUrl(url), sourceId: e.sourceId)
              .timeout(const Duration(seconds: 25));
        } catch (_) {
          continue;
        }
      }
      final mode = e.type.name == 'manga'
          ? ContentMode.manga
          : ContentMode.novel;
      final chapters = _chapters().where(
        (c) => c.sourceId == e.sourceId && c.showId == e.showId,
      );
      out.add(
        SmartShowInput(
          sourceId: e.sourceId,
          showId: e.showId,
          showTitle: e.title,
          showUrl: url,
          cover: e.cover,
          mode: mode,
          anchor: SmartAnchor(
            sourceId: e.sourceId,
            showId: e.showId,
            showUrl: url,
            episodeId: e.chapterId,
            episodeUrl: e.chapterUrl,
            number: e.chapterNumber,
            finished: e.finished,
            updatedAt: e.updatedMs,
            mode: mode,
          ),
          episodes: episodes,
          existingByEpisodeId: {
            for (final c in chapters) c.chapterId: _fromChapter(c),
          },
          existingByUrl: {
            for (final c in chapters) c.chapterUrl: _fromChapter(c),
          },
        ),
      );
    }
    // Subscribed but never watched/read: offered with no anchor so the
    // planner records the honest noHistory hold instead of guessing E1.
    final anchored = out.map((s) => '${s.sourceId}|${s.showUrl}').toSet();
    for (final sub in subscriptions.all()) {
      final key = '${sub.sourceId}|${sub.url}';
      final episodes = freshBySourceUrl[key];
      if (episodes == null || anchored.contains(key)) continue;
      out.add(
        SmartShowInput(
          sourceId: sub.sourceId,
          showId: sub.url,
          showTitle: sub.title,
          showUrl: sub.url,
          cover: sub.cover,
          coverHeaders: sub.coverHeaders,
          mode: sub.mode,
          episodes: episodes,
        ),
      );
    }
    return out;
  }

  @override
  SmartItem? existingFor(SmartShowInput show, Episode episode) {
    if (show.isChapter) {
      final id = ChapterDownload.idFor(
        SourceId(show.sourceId),
        ChapterUrl(episode.url),
      );
      return itemById(id);
    }
    final rec = manager.recordFor(
      SourceId(show.sourceId),
      ShowId(show.showId),
      EpisodeId(episode.id),
    );
    return rec == null ? null : _fromRecord(rec);
  }

  @override
  bool get manualQueued =>
      manager.all.any(
        (r) =>
            r.origin == DownloadOrigin.manual &&
            (r.status == DownloadStatus.queued ||
                r.status == DownloadStatus.resolving),
      ) ||
      chapterDownloader.inFlight.values.any(
        (c) =>
            c.origin == DownloadOrigin.manual &&
            c.status == ChapterDownloadStatus.queued,
      );

  @override
  Future<void> enqueueVideo(
    SmartShowInput show,
    List<Episode> episodes,
    String profileId,
    int nowMs,
  ) => manager.enqueueEpisodes(
    sourceId: SourceId(show.sourceId),
    showId: ShowId(show.showId),
    showTitle: show.showTitle,
    cover: ImageUrl.fromNullable(show.cover),
    coverHeaders: show.coverHeaders,
    showUrl: ShowUrl(show.showUrl ?? show.showId),
    category: show.category,
    quality: show.quality,
    episodes: episodes,
    nowMs: nowMs,
    malId: MalId.fromNullable(show.malId),
    origin: DownloadOrigin.smart,
    profileId: ProfileId(profileId),
  );

  @override
  Future<void> enqueueChapters(
    SmartShowInput show,
    List<Episode> chapters,
    String profileId,
  ) => chapterDownloader.enqueueMany(
    chapters: chapters,
    sourceId: SourceId(show.sourceId),
    showId: ShowId(show.showId),
    showTitle: show.showTitle,
    cover: ImageUrl.fromNullable(show.cover),
    mode: show.mode,
    origin: DownloadOrigin.smart,
    profileId: ProfileId(profileId),
  );

  @override
  Future<void> evict(SmartItem item) async {
    if (item.isChapter) {
      await chapterStore.remove(EntityId(item.id));
      return;
    }
    final rec = manager.all.where((r) => r.id == item.id).firstOrNull;
    if (rec != null) await manager.delete(rec);
  }

  @override
  Future<void> stampFinished(String id, bool isChapter, int nowMs) async {
    if (isChapter) {
      final c = chapterStore.get(EntityId(id));
      if (c != null) {
        await chapterStore.put(
          c.copyWith(finishedObservedAtMs: () => nowMs),
        );
      }
      return;
    }
    manager.updateSmartMeta(
      EntityId(id),
      finishedObservedAtMs: () => nowMs,
    );
  }

  @override
  Future<void> recordFailure(
    SmartItem item,
    int attempts,
    int? nextRetryAtMs,
  ) async {
    if (item.isChapter) {
      final c = chapterStore.get(EntityId(item.id));
      if (c != null) {
        await chapterStore.put(
          c.copyWith(
            smartAttempts: attempts,
            nextRetryAtMs: () => nextRetryAtMs,
          ),
        );
      }
      return;
    }
    manager.updateSmartMeta(
      EntityId(item.id),
      smartAttempts: attempts,
      nextRetryAtMs: () => nextRetryAtMs,
    );
  }

  @override
  Future<void> cancelQueuedSmart(String profileId) async {
    for (final r in manager.all.toList()) {
      if (r.origin == DownloadOrigin.smart &&
          r.profileId == profileId &&
          (r.status == DownloadStatus.queued ||
              r.status == DownloadStatus.resolving)) {
        await manager.delete(r);
      }
    }
    for (final c in chapterDownloader.inFlight.values.toList()) {
      if (c.origin == DownloadOrigin.smart &&
          c.profileId == profileId &&
          c.status == ChapterDownloadStatus.queued) {
        await chapterDownloader.cancel(c.id);
      }
    }
  }
}

/// Convenience for the injector: prefs/profile closures over the real
/// stores, so wiring stays one call.
SmartDownloadService buildSmartDownloadService({
  required DownloadManager manager,
  required ChapterDownloader chapterDownloader,
  required ChapterDownloadStore chapterStore,
  required CatalogueRepository repo,
  required WatchHistory watchHistory,
  required ReadHistory readHistory,
  required SubscriptionStore subscriptions,
  required DownloadPrefs prefs,
  required ProfileId Function() profileId,
  NetworkGate? networkGate,
}) {
  final service = SmartDownloadService(
    host: EngineSmartDownloadHost(
      manager: manager,
      chapterDownloader: chapterDownloader,
      chapterStore: chapterStore,
      repo: repo,
      watchHistory: watchHistory,
      readHistory: readHistory,
      subscriptions: subscriptions,
    ),
    prefs: () => prefs.smart,
    profileId: () => profileId(),
    networkGate: networkGate ?? PlatformNetworkGate(),
  );
  manager.addListener(service.handleEngineChange);
  chapterDownloader.addListener(service.handleEngineChange);
  return service;
}
