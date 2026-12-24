import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../mode/content_mode.dart';
import '../platform/platform_info.dart';
import '../models/episode.dart';
import '../subscriptions/subscription_store.dart';
import '../playback/watch_history.dart';
import '../reading/read_history.dart';
import '../repository/catalogue_repository.dart';
import '../time/clock.dart';
import '../ui/data_saver_prefs.dart';
import 'chapter_download.dart';
import 'chapter_download_store.dart';
import 'chapter_downloader.dart';
import 'download_manager.dart';
import 'download_prefs.dart';
import 'download_record.dart';
import 'metered_download_policy.dart';
import 'smart_download.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Production [NetworkGate]. Android answers through the existing
/// download MethodChannel (`ConnectivityManager.isActiveNetworkMetered`,
/// the same signal the torrent engine uses; the channel name is the
/// preserved legacy identifier, reused rather than re-typed). iOS
/// answers through the Apple companion bridge's NWPathMonitor facts
/// (ronde 74 — before this, Wi-Fi-only smart downloads were held
/// forever on iOS because the gate could only say unknown). Every
/// other platform has no metered signal, so it honestly reports
/// [NetworkGateState.unknown] and Wi-Fi-only stays held there.
class PlatformNetworkGate implements NetworkGate {
  PlatformNetworkGate({
    PlatformInfo? platform,
    MethodChannel? channel,
    MethodChannel? appleChannel,
  }) : _platform = platform ?? PlatformInfo.system(),
       _channel = channel ?? DownloadManager.downloadChannel,
       _appleChannel = appleChannel;

  final PlatformInfo _platform;
  final MethodChannel _channel;

  /// Apple companion bridge channel, injected by the injector so
  /// this file never re-types its preserved legacy name.
  final MethodChannel? _appleChannel;

  @override
  Future<NetworkGateState> state() async {
    if (_platform.isIos) {
      final apple = _appleChannel;
      if (apple == null) return NetworkGateState.unknown;
      try {
        final env = await apple.invokeMethod<Map<Object?, Object?>>(
          'bgTaskEnvironment',
        );
        if (env == null) return NetworkGateState.unknown;
        final satisfied = env['networkSatisfied'];
        final expensive = env['networkExpensive'];
        if (satisfied == false) return NetworkGateState.none;
        if (satisfied == true && expensive == false) {
          return NetworkGateState.wifi;
        }
        if (satisfied == true && expensive == true) {
          return NetworkGateState.metered;
        }
        return NetworkGateState.unknown;
      } catch (_) {
        return NetworkGateState.unknown;
      }
    }
    if (!_platform.isAndroid) return NetworkGateState.unknown;
    try {
      final metered = await _channel.invokeMethod<bool>('isMetered');
      if (metered == null) return NetworkGateState.none;
      return metered ? NetworkGateState.metered : NetworkGateState.wifi;
    } catch (_) {
      return NetworkGateState.unknown;
    }
  }

  /// Detailed network for the metered policy (B8): roaming-aware on
  /// Android via the `networkFacts` channel method, expensive-aware on
  /// iOS. Falls back to [state] when facts are unavailable — the
  /// fallback can say metered/unknown but never invents unmetered.
  Future<DownloadNetwork> detailed() async {
    if (_platform.isIos) {
      final apple = _appleChannel;
      if (apple == null) return DownloadNetwork.unknown;
      try {
        final env = await apple.invokeMethod<Map<Object?, Object?>>(
          'bgTaskEnvironment',
        );
        if (env == null) return DownloadNetwork.unknown;
        return downloadNetworkFromFacts(
          satisfied: networkFactBool(env['networkSatisfied']),
          expensive: networkFactBool(env['networkExpensive']),
          constrained: networkFactBool(env['networkConstrained']),
        );
      } catch (_) {
        return DownloadNetwork.unknown;
      }
    }
    if (!_platform.isAndroid) return DownloadNetwork.unknown;
    try {
      final facts = await _channel.invokeMethod<Map<Object?, Object?>>(
        'networkFacts',
      );
      if (facts != null) {
        return downloadNetworkFromFacts(
          satisfied: networkFactBool(facts['hasNetwork']),
          expensive: networkFactBool(facts['metered']),
          roaming: networkFactBool(facts['roaming']),
        );
      }
    } catch (_) {
      // Older native side without networkFacts: fall through to isMetered.
    }
    return downloadNetworkFromGate(await state());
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

  /// Every history anchor of the active profile (watch + read), read
  /// locally. Must include the anchor of every show [shows] can return:
  /// eviction inference and the no-anchor fetch skip rely on it.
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

/// Runs [tasks] with at most [concurrency] in flight, preserving
/// order; a failing task yields null instead of failing the batch.
/// Used for provider episode-list fetches so a sweep of 40 titles is
/// bounded by batches, not by 40 serial 25-second timeouts locking
/// the single-flight cycle for a quarter of an hour.
Future<List<T?>> smartBoundedFetch<T>(
  List<Future<T?> Function()> tasks, {
  int concurrency = 6,
}) async {
  final results = List<T?>.filled(tasks.length, null);
  var next = 0;
  Future<void> worker() async {
    while (next < tasks.length) {
      final i = next++;
      try {
        results[i] = await tasks[i]();
      } catch (_) {
        results[i] = null; // dead source: skip this title this cycle
      }
    }
  }

  final workers = tasks.isEmpty
      ? 0
      : concurrency.clamp(1, tasks.length);
  await Future.wait([for (var i = 0; i < workers; i++) worker()]);
  return results;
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
    bool Function()? workAllowed,

    /// Chapter-store revision listenable (production:
    /// `ChapterDownloadStore.listenable()`). Chapter records are
    /// removed/updated through the store without touching either
    /// engine notifier, so without this subscription deleting a
    /// chapter (or its bytes becoming known) never released a
    /// budget/storage hold until some unrelated trigger ran.
    Listenable? storeRevision,
  }) : _prefs = prefs,
       _profileId = profileId,
       _networkGate = networkGate,
       _clock = clock,
       _workAllowed = workAllowed,
       _storeRevision = storeRevision {
    _storeRevision?.addListener(handleEngineChange);
  }

  final SmartDownloadHost host;
  final SmartDownloadPrefs Function() _prefs;
  final String Function() _profileId;
  final NetworkGate _networkGate;
  final Clock _clock;

  /// Platform gate for starting/continuing a cycle (ronde 74
  /// fix2/fix3): on iOS a cycle may only run in the
  /// foreground, or inside an actually-open BGProcessingTask
  /// window — opt-in alone is not a window, and a process
  /// merely alive in the background must not run smart
  /// cycles ungated by battery/Wi-Fi/deadline. Never from a
  /// cold BG launch before identity loads, an auth
  /// transition, Kids, or incognito. Null (Android / tests)
  /// keeps the existing behaviour.
  final bool Function()? _workAllowed;
  final Listenable? _storeRevision;

  SmartPlan? _lastPlan;
  SmartHoldReason? _lastHold;
  Future<void>? _running;
  bool _rerunRequested = false;

  /// Cooperative-cancel checks of callers whose cycle is
  /// running or rerun-queued (iOS BGProcessingTask deadline /
  /// profile change, fix2 F4/F5). A cycle checks them before
  /// every side effect — stamp, evict (delete!), fetch,
  /// enqueue — so nothing mutates after the window closes,
  /// even when the BG caller merely JOINED a foreground cycle
  /// already in flight. Rerun requests carry their check too:
  /// a rerun queued by a since-cancelled BG window never runs.
  final Set<bool Function()> _cancelChecks = {};
  final List<({bool Function()? isCancelled, String? expectedProfileId})>
  _rerunRequests = [];

  bool get _cancelled =>
      List.of(_cancelChecks).any((check) => check());

  /// Work may start/continue right now: no BG window cancel
  /// and the platform gate (foreground, or an actually-open
  /// BG processing window on iOS) still allows it. Checked
  /// before every side effect, not only at cycle entry — a
  /// cycle that started in the foreground must stop
  /// stamp/evict/enqueue when the app leaves the foreground
  /// outside any gated window (fix3 MEDIUM).
  bool get _stopped =>
      _cancelled || (_workAllowed != null && !_workAllowed());
  Timer? _retryTimer;
  final Map<String, List<Episode>> _freshBySourceUrl = {};
  final Map<String, SmartItemStatus> _prevStatus = {};

  /// Last observed budget-relevant state per item id, seeded by every
  /// cycle and engine change. A hold can only release on a change
  /// this map can see: an item deleted, an unknown size becoming
  /// known, or recorded bytes dropping — including changes with no
  /// status transition (a chapter store `remove`, a size measured
  /// after the fact). Without the cycle seeding, an item that was
  /// never engine-observed could be deleted and the hold would
  /// never notice.
  final Map<String, ({SmartItemStatus status, int bytes, bool unknown})>
  _prevBudgetState = {};

  void _observeBudgetItems(List<SmartItem> items) {
    _prevBudgetState
      ..clear()
      ..addEntries(
        items.map(
          (i) => MapEntry(i.id, (
            status: i.status,
            bytes: i.bytes,
            unknown: smartBudgetSizeUnknown(i),
          )),
        ),
      );
  }

  SmartPlan? get lastPlan => _lastPlan;
  SmartHoldReason? get lastHold => _lastHold;
  /// Effective prefs: T8 Data Saver forces Wi-Fi-only starts without
  /// rewriting the saved smart-downloads toggle.
  SmartDownloadPrefs get prefs {
    final saved = _prefs();
    final wifiOnly = DataSaverPrefs.effectiveWifiOnly(saved.wifiOnly);
    return wifiOnly == saved.wifiOnly
        ? saved
        : saved.copyWith(wifiOnly: wifiOnly);
  }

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
        bytes = smartSaturatingAdd(bytes, i.bytes);
      }
    }
    return (
      poolBytes: bytes,
      poolUnknownCount: unknown,
      capBytes: _prefs().clampedCapBytes,
    );
  }

  /// Live total-budget snapshot for the settings label: known bytes
  /// of ALL downloads occupying disk (manual + smart, every profile;
  /// done/active plus failed/canceled partials), how many sizes are
  /// unknown, and this profile's budget.
  ({int usageBytes, int unknownCount, int budgetBytes})
  get budgetSnapshot {
    final usage = smartBudgetUsage(host.items());
    return (
      usageBytes: usage.bytes,
      unknownCount: usage.unknownCount,
      budgetBytes: _prefs().clampedBudgetBytes,
    );
  }

  int get _nowMs => _clock.now().millisecondsSinceEpoch;

  /// One planning cycle. Concurrent triggers collapse into the running
  /// cycle plus at most one rerun, so two triggers can never double-queue.
  ///
  /// [isCancelled] is the background window's cooperative
  /// cancel (deadline, profile switch, opt-out): the cycle
  /// stops before its next side effect once it flips, and a
  /// BG caller never schedules the retry timer — a timer
  /// firing later would start background work outside any
  /// gated window. [expectedProfileId] binds the cycle to the
  /// profile the window was granted to; if the active profile
  /// is already another one, no cycle runs at all.
  Future<void> runOnce({
    bool Function()? isCancelled,
    String? expectedProfileId,
  }) {
    if (_workAllowed != null && !_workAllowed()) {
      return Future<void>.value();
    }
    if (expectedProfileId != null &&
        _profileId() != expectedProfileId) {
      return Future<void>.value();
    }
    if (isCancelled != null) _cancelChecks.add(isCancelled);
    final running = _running;
    if (running != null) {
      _rerunRequested = true;
      _rerunRequests.add((
        isCancelled: isCancelled,
        expectedProfileId: expectedProfileId,
      ));
      if (isCancelled == null) return running;
      return running.whenComplete(() {
        _cancelChecks.remove(isCancelled);
      });
    }
    late final Future<void> future;
    future = _runLoop(
      suppressRetryTimer: isCancelled != null,
    ).whenComplete(() {
      if (identical(_running, future)) _running = null;
      if (isCancelled != null) _cancelChecks.remove(isCancelled);
    });
    _running = future;
    return future;
  }

  Future<void> _runLoop({required bool suppressRetryTimer}) async {
    var suppress = suppressRetryTimer;
    while (true) {
      _rerunRequested = false;
      _rerunRequests.clear();
      await _runCycle(suppressRetryTimer: suppress);
      if (!_rerunRequested) return;
      // Only rerun for a request that is still valid: a BG
      // window that expired or lost its profile while the
      // joined cycle ran must not get a second, ungated cycle
      // under whoever is active now (fix2 F4/F5).
      final valid = _rerunRequests.where(
        (r) =>
            !(r.isCancelled?.call() ?? false) &&
            (r.expectedProfileId == null ||
                r.expectedProfileId == _profileId()) &&
            // A rerun queued in the foreground must not start
            // after the app left it outside a gated window.
            (_workAllowed == null || _workAllowed()),
      );
      if (valid.isEmpty) return;
      suppress = valid.every((r) => r.isCancelled != null);
    }
  }

  Future<void> _runCycle({required bool suppressRetryTimer}) async {
    final prefs = _prefs();
    if (!prefs.enabled) {
      _lastPlan = const SmartPlan();
      _lastHold = SmartHoldReason.optInOff;
      notifyListeners();
      return;
    }
    final profile = _profileId();
    // The network gate is read BEFORE any provider fetch: on a metered
    // network with Wi-Fi-only on, no episode list is fetched at all.
    // Stamp/evict below runs from local history alone, so eviction is
    // never queued behind up to 40 provider fetches either.
    final network = await _networkGate.state();
    if (_stopped || !_prefs().enabled || _profileId() != profile) {
      return;
    }
    final anchors = host.anchors();
    final cycleItems = host.items();
    _observeBudgetItems(cycleItems);
    final plan = planSmartDownloads(
      prefs: prefs,
      activeProfileId: profile,
      items: cycleItems,
      shows: const [],
      anchors: anchors,
      network: network,
      nowMs: _nowMs,
    );
    _lastPlan = plan;
    final wifiHeld = prefs.wifiOnly && network != NetworkGateState.wifi;
    _lastHold = wifiHeld
        ? SmartHoldReason.waitingWifi
        : plan.capCorrupt
        ? SmartHoldReason.unknownSize
        : plan.storageFull
        ? SmartHoldReason.storageFull
        : plan.budgetCorrupt
        ? SmartHoldReason.budgetUnknownSize
        : plan.budgetExceeded
        ? SmartHoldReason.budgetExceeded
        : prefs.clampedBudgetBytes > 0 && plan.budgetUnknownCount > 0
        ? SmartHoldReason.budgetUnknownSize
        : null;
    notifyListeners();

    SmartAnchor? anchorFor(SmartItem item) {
      for (final a in anchors) {
        if (smartAnchorMatchesItem(item, a) &&
            a.sourceId == item.sourceId &&
            (a.showId == item.showId ||
                (item.showUrl != null && a.showUrl == item.showUrl))) {
          return a;
        }
      }
      return null;
    }

    bool stillCandidate(SmartItem item, {required bool needStamp}) {
      // Opt-in switched off mid-cycle stops stamp/evict too, not just
      // enqueue: no eviction follows a disable (O2).
      if (_stopped) return false; // window closed: no stamp/evict
      if (!_prefs().enabled) return false;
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
    // Only evictions that actually ran may be credited by the enqueue
    // replan below; a skipped (pinned meanwhile) or failed delete
    // frees nothing this cycle.
    final executedEvictIds = <String>{};
    for (final item in plan.evict) {
      if (!stillCandidate(item, needStamp: true)) continue;
      try {
        await host.evict(host.itemById(item.id)!);
        // Credit only a delete that actually landed: a store remove
        // that quietly no-ops (box closed) frees nothing.
        if (host.itemById(item.id) == null) {
          executedEvictIds.add(item.id);
        }
      } catch (_) {
        // Delete failed (IO/SAF): skip this item, try the next candidate.
        // No loop, no force.
        continue;
      }
    }

    // Fetch provider lists only when an enqueue is actually possible:
    // opted in, a window to fill, an anchor to start from, the Wi-Fi
    // gate open, the pool provably under its cap, and no manual work
    // ahead. Every hold above is already labelled honestly.
    if (_stopped || !_prefs().enabled || _profileId() != profile) {
      return;
    }
    if (prefs.clampedCount <= 0 || anchors.isEmpty) {
      if (!suppressRetryTimer) _scheduleRetryTimer(profile);
      notifyListeners();
      return;
    }
    if (wifiHeld) {
      _lastHold = SmartHoldReason.waitingWifi;
      if (!suppressRetryTimer) _scheduleRetryTimer(profile);
      notifyListeners();
      return;
    }
    // A due smart retry gets one unknown-hold slot in the planner;
    // the pre-fetch gates below must not return before fetching
    // when such a retry exists, or an unmeasured partial (its own
    // or a manual failed/canceled one) would lock smart downloads
    // forever. Without a due retry every gate stays fail-safe.
    final hasDueRetry = host.items().any(
      (i) => smartIsDueRetry(i, activeProfileId: profile, nowMs: _nowMs),
    );
    // Corrupt stored limits hold explicitly before any fetch; they
    // never read as "no limit", and no retry slot bypasses an
    // unreadable limit.
    if (_prefs().capCorrupt) {
      _lastHold = SmartHoldReason.unknownSize;
      if (!suppressRetryTimer) _scheduleRetryTimer(profile);
      notifyListeners();
      return;
    }
    if (_prefs().budgetCorrupt) {
      _lastHold = SmartHoldReason.budgetUnknownSize;
      if (!suppressRetryTimer) _scheduleRetryTimer(profile);
      notifyListeners();
      return;
    }
    // Storage-full is re-read from the ACTUAL pool after eviction,
    // against current prefs: the first plan credited evictions that
    // may have been skipped or failed, and crediting those phantom
    // frees here would enqueue past the cap.
    final currentCap = _prefs().clampedCapBytes;
    if (currentCap > 0 && poolSnapshot.poolBytes > currentCap) {
      _lastHold = SmartHoldReason.storageFull;
      if (!suppressRetryTimer) _scheduleRetryTimer(profile);
      notifyListeners();
      return;
    }
    if (currentCap > 0 &&
        !hasDueRetry &&
        host.items().any(
          (i) =>
              i.origin == DownloadOrigin.smart &&
              i.profileId == profile &&
              i.sizeUnknown,
        )) {
      // Re-read after eviction: an unknown-size candidate evicted above
      // no longer blocks; one still present holds enqueue (never
      // counted as 0 bytes) — unless a due retry may use its one
      // slot, which the planner decides per item.
      _lastHold = SmartHoldReason.unknownSize;
      if (!suppressRetryTimer) _scheduleRetryTimer(profile);
      notifyListeners();
      return;
    }
    // Budget gate before any provider fetch, re-read after eviction
    // (an evicted unknown/over-budget item no longer blocks) and
    // against the CURRENT prefs, so lowering the budget mid-cycle
    // holds the very next start. The budget never deletes anything
    // and never blocks manual downloads — it only holds smart ones.
    // A due retry proceeds to the planner, which applies the one
    // unknown slot / max(partial, estimate) projection per item.
    final budget = _prefs().clampedBudgetBytes;
    if (budget > 0 && !hasDueRetry) {
      final usage = smartBudgetUsage(host.items());
      if (usage.unknownCount > 0 || usage.bytes >= budget) {
        _lastHold = usage.unknownCount > 0
            ? SmartHoldReason.budgetUnknownSize
            : SmartHoldReason.budgetExceeded;
        if (!suppressRetryTimer) _scheduleRetryTimer(profile);
        notifyListeners();
        return; // engine-change trigger replans when usage drops
      }
    }
    if (host.manualQueued) {
      _lastHold = SmartHoldReason.manualFirst;
      if (!suppressRetryTimer) _scheduleRetryTimer(profile);
      notifyListeners();
      return; // engine-change trigger replans when manual clears
    }

    final shows = await host.shows(Map.of(_freshBySourceUrl));
    if (_stopped || !_prefs().enabled || _profileId() != profile) {
      return;
    }
    // Replan enqueueing on fresh items/prefs. This plan's stamp/evict
    // lists are deliberately NOT executed: stamp/evict already ran
    // above, and an item stamped this cycle must keep its grace cycle.
    // Its projections therefore credit ONLY the evictions executed
    // above — never this plan's own evict list, whose grace-cycle /
    // failed-delete entries freed nothing and must not let the real
    // total pass the budget (or the cap) on a phantom credit.
    final enqueuePlan = planSmartDownloads(
      prefs: prefs,
      activeProfileId: profile,
      items: host.items(),
      shows: shows,
      anchors: host.anchors(),
      network: network,
      nowMs: _nowMs,
      creditedEvictIds: executedEvictIds,
    );
    _lastPlan = enqueuePlan;
    _lastHold = enqueuePlan.waitingWifi
        ? SmartHoldReason.waitingWifi
        : enqueuePlan.storageFull
        ? SmartHoldReason.storageFull
        : enqueuePlan.holds.values.contains(
            SmartHoldReason.budgetExceeded,
          )
        ? SmartHoldReason.budgetExceeded
        : enqueuePlan.holds.values.contains(
            SmartHoldReason.budgetUnknownSize,
          )
        ? SmartHoldReason.budgetUnknownSize
        : enqueuePlan.holds.values.contains(SmartHoldReason.unknownSize)
        ? SmartHoldReason.unknownSize
        : null;
    notifyListeners();

    // Enqueue grouped by show, preserving planner order across shows.
    final byShow = <String, (SmartShowInput, List<Episode>)>{};
    for (final e in enqueuePlan.enqueue) {
      final entry = byShow.putIfAbsent(e.show.showKey, () => (e.show, []));
      entry.$2.add(e.episode);
    }
    // Reservations for items already dispatched THIS cycle. The plan
    // reserved their estimates once, but the world can move between
    // shows — cap or budget lowered in settings, a big manual
    // download finishing, an unknown-size item appearing — so every
    // show's dispatch revalidates BOTH the cap (pool + reservations)
    // and the budget (usage + reservations) against current prefs,
    // and holds explicitly (storageFull / unknownSize /
    // budgetExceeded / budgetUnknownSize) when it no longer fits.
    // Reservations are recorded even while no limit is set, in case
    // one is set mid-dispatch. Cap and budget reservations differ
    // for a retry: the pool will count its full final size, the
    // budget already counts its partial, so the budget reservation
    // is max(partial, estimate).
    var dispatchedCapReservedBytes = 0;
    var dispatchedBudgetReservedBytes = 0;
    var dispatchedReservedUnknown = false;
    var unknownRetrySlotUsed = false;
    final dispatchedCapEstimateById = <String, int>{};
    final dispatchedBudgetEstimateById = <String, int>{};
    SmartHoldReason? dispatchHold;
    for (final (show, episodes) in byShow.values) {
      // Revalidate the world before each show's dispatch.
      if (_stopped || !_prefs().enabled || _profileId() != profile) {
        return;
      }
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
      // Same verdict as the planner: a record that turned unsupported,
      // exhausted its retries, entered backoff, or belongs to another
      // profile between planning and dispatch is not re-enqueued.
      var fresh = episodes
          .where(
            (ep) => !smartExistingVerdict(
              existing: host.existingFor(show, ep),
              activeProfileId: profile,
              nowMs: _nowMs,
            ).blocked,
          )
          .toList();
      if (fresh.isEmpty) continue;
      // Cap + budget revalidation for THIS show, on current
      // prefs/pool/usage. Items dispatched earlier this cycle are
      // excluded from pool/usage (their reservations below stand in
      // for them; an active chapter's partial bytes or a
      // not-yet-measured video would otherwise read as unknown and
      // hold every later show), except any size they revealed
      // beyond their estimate, which is real usage the reservation
      // did not cover.
      final dispatchPrefs = _prefs();
      if (dispatchPrefs.capCorrupt || dispatchPrefs.budgetCorrupt) {
        // A limit became unreadable mid-dispatch: hold explicitly,
        // never dispatch as if there were no limit.
        dispatchHold ??= dispatchPrefs.capCorrupt
            ? SmartHoldReason.unknownSize
            : SmartHoldReason.budgetUnknownSize;
        continue;
      }
      final dispatchCap = dispatchPrefs.clampedCapBytes;
      final dispatchBudget = dispatchPrefs.clampedBudgetBytes;
      final kept = <Episode>[];
      // Per-episode reservation figures for the kept items, applied
      // to the dispatched totals after the enqueue runs.
      final keptReservations =
          <
            Episode,
            ({int capBytes, int budgetBytes, bool unknown, bool slot})
          >{};
      if (dispatchCap > 0 || dispatchBudget > 0) {
        final currentItems = host.items();
        final usage = smartBudgetUsage([
          for (final i in currentItems)
            if (!dispatchedBudgetEstimateById.containsKey(i.id)) i,
        ]);
        var budgetReserved = smartSaturatingAdd(
          usage.bytes,
          dispatchedBudgetReservedBytes,
        );
        var poolBytes = 0;
        var poolUnknown = 0;
        for (final i in currentItems) {
          if (dispatchedBudgetEstimateById.containsKey(i.id)) continue;
          if (i.origin == DownloadOrigin.smart &&
              i.profileId == profile &&
              i.status == SmartItemStatus.done) {
            if (i.sizeUnknown) {
              poolUnknown++;
            } else {
              poolBytes = smartSaturatingAdd(poolBytes, i.bytes);
            }
          }
        }
        var capReserved = smartSaturatingAdd(
          poolBytes,
          dispatchedCapReservedBytes,
        );
        for (final i in currentItems) {
          final budgetEstimate = dispatchedBudgetEstimateById[i.id];
          if (budgetEstimate != null && i.bytes > budgetEstimate) {
            budgetReserved = smartSaturatingAdd(
              budgetReserved,
              i.bytes - budgetEstimate,
            );
          }
          final capEstimate = dispatchedCapEstimateById[i.id];
          if (capEstimate != null && i.bytes > capEstimate) {
            capReserved = smartSaturatingAdd(
              capReserved,
              i.bytes - capEstimate,
            );
          }
        }
        var reservedUnknown = dispatchedReservedUnknown;
        for (final ep in fresh) {
          final existing = host.existingFor(show, ep);
          final isRetry =
              existing != null &&
              smartIsDueRetry(
                existing,
                activeProfileId: profile,
                nowMs: _nowMs,
              );
          final estimate = show.estimatedBytesByEpisodeId[ep.id];
          final partialBytes = isRetry && existing.bytes > 0
              ? existing.bytes
              : 0;
          final budgetAdditional = estimate != null && estimate > 0
              ? (estimate > partialBytes ? estimate - partialBytes : 0)
              : null;
          final capUnknownBlocked = dispatchCap > 0 && poolUnknown > 0;
          final budgetUnknownBlocked =
              dispatchBudget > 0 &&
              (usage.unknownCount > 0 || reservedUnknown);
          var useUnknownSlot = false;
          if (capUnknownBlocked || budgetUnknownBlocked) {
            // Same one due-retry slot as the planner, revalidated
            // on the dispatch-time world.
            final canUseSlot =
                isRetry &&
                !unknownRetrySlotUsed &&
                !reservedUnknown &&
                (dispatchBudget <= 0 ||
                    budgetReserved < dispatchBudget ||
                    budgetAdditional == 0) &&
                (dispatchCap <= 0 || capReserved <= dispatchCap);
            if (!canUseSlot) {
              dispatchHold ??= capUnknownBlocked
                  ? SmartHoldReason.unknownSize
                  : SmartHoldReason.budgetUnknownSize;
              continue;
            }
            useUnknownSlot = true;
          }
          if (dispatchCap > 0 &&
              (capReserved > dispatchCap ||
                  (estimate != null &&
                      estimate > 0 &&
                      smartProjectionExceeds(
                        reservedBytes: capReserved,
                        estimateBytes: estimate,
                        limitBytes: dispatchCap,
                      )))) {
            // Cap lowered mid-dispatch (or the pool grew): this
            // show no longer fits the smart pool. Explicit hold,
            // a smaller later show may still fit.
            dispatchHold = SmartHoldReason.storageFull;
            continue;
          }
          if (dispatchBudget > 0 &&
              (budgetAdditional == null
                  ? budgetReserved >= dispatchBudget
                  : budgetAdditional > 0 &&
                        smartProjectionExceeds(
                          reservedBytes: budgetReserved,
                          estimateBytes: budgetAdditional,
                          limitBytes: dispatchBudget,
                        ))) {
            dispatchHold = SmartHoldReason.budgetExceeded;
            continue;
          }
          kept.add(ep);
          final capBytes = estimate != null && estimate > 0 ? estimate : 0;
          // Budget reservation for a dispatched retry replaces its
          // partial in usage, so it is max(partial, estimate);
          // with no estimate the measured partial is the floor.
          final budgetBytes = budgetAdditional == null
              ? partialBytes
              : partialBytes + budgetAdditional;
          keptReservations[ep] = (
            capBytes: capBytes,
            budgetBytes: budgetBytes,
            unknown: estimate == null || estimate <= 0,
            slot: useUnknownSlot,
          );
          capReserved = smartSaturatingAdd(capReserved, capBytes);
          if (budgetAdditional != null && budgetAdditional > 0) {
            budgetReserved = smartSaturatingAdd(
              budgetReserved,
              budgetAdditional,
            );
          }
          if (useUnknownSlot) {
            unknownRetrySlotUsed = true;
            if (dispatchBudget > 0) reservedUnknown = true;
          } else if (dispatchBudget > 0 &&
              (estimate == null || estimate <= 0)) {
            reservedUnknown = true;
          }
        }
        fresh = kept;
        if (fresh.isEmpty) continue; // a smaller later show may fit
      } else {
        // No limit set at dispatch time: still record reservations
        // in case one is set before the next show.
        for (final ep in fresh) {
          final existing = host.existingFor(show, ep);
          final isRetry =
              existing != null &&
              smartIsDueRetry(
                existing,
                activeProfileId: profile,
                nowMs: _nowMs,
              );
          final estimate = show.estimatedBytesByEpisodeId[ep.id];
          final partialBytes = isRetry && existing.bytes > 0
              ? existing.bytes
              : 0;
          keptReservations[ep] = (
            capBytes: estimate != null && estimate > 0 ? estimate : 0,
            budgetBytes: estimate != null && estimate > 0
                ? (estimate > partialBytes ? estimate : partialBytes)
                : partialBytes,
            unknown: estimate == null || estimate <= 0,
            slot: false,
          );
        }
      }
      try {
        if (show.isChapter) {
          await host.enqueueChapters(show, fresh, profile);
        } else {
          await host.enqueueVideo(show, fresh, profile, _nowMs);
        }
      } catch (_) {
        // Enqueue failure is recorded by the engine as a failed record;
        // the failure transition schedules the bounded retry. The
        // reservation below still counts this cycle: a partial may
        // already be on disk.
      }
      for (final ep in fresh) {
        final reservation = keptReservations[ep];
        if (reservation == null) continue;
        dispatchedCapReservedBytes = smartSaturatingAdd(
          dispatchedCapReservedBytes,
          reservation.capBytes,
        );
        dispatchedBudgetReservedBytes = smartSaturatingAdd(
          dispatchedBudgetReservedBytes,
          reservation.budgetBytes,
        );
        // Record the unknown reservation even when THIS show
        // dispatched with no budget set: a budget installed
        // before the next show must still see it and hold the
        // rest, or every unknown-estimate show starts under a
        // budget that was meant to fail safe on unknown sizes.
        if (reservation.slot || reservation.unknown) {
          dispatchedReservedUnknown = true;
        }
        if (reservation.slot) unknownRetrySlotUsed = true;
        final dispatched = host.existingFor(show, ep);
        if (dispatched != null) {
          dispatchedCapEstimateById[dispatched.id] = reservation.capBytes;
          dispatchedBudgetEstimateById[dispatched.id] =
              reservation.budgetBytes;
        }
      }
    }
    if (dispatchHold != null) {
      // A show held at dispatch is the honest final label, even if a
      // smaller later show still dispatched.
      _lastHold = dispatchHold;
    }
    _observeBudgetItems(host.items());
    if (!suppressRetryTimer) _scheduleRetryTimer(profile);
    notifyListeners();
  }

  /// Internal triggers (engine change, profile change, retry
  /// timer, checker callback) inherit the cancel of a BG
  /// cycle already in flight, so they cannot queue a second,
  /// ungated cycle that outlives the window (fix2 F4).
  Future<void> _triggerRunOnce() {
    if (_cancelChecks.isEmpty) return runOnce();
    // Snapshot the checks being inherited. The old closure
    // read `_cancelled` itself and runOnce added that very
    // closure to `_cancelChecks`, so evaluating the set
    // re-entered itself without bound — any internal trigger
    // (engine change, checker callback, profile change, retry
    // timer) landing mid-BG-cycle overflowed the stack the
    // next time the cycle checked its cancel (fix3 HIGH1).
    final inherited = List.of(_cancelChecks);
    return runOnce(
      isCancelled: () => inherited.any((check) => check()),
      expectedProfileId: _profileId(),
    );
  }

  void _scheduleRetryTimer(String profile) {
    _retryTimer?.cancel();
    _retryTimer = null;
    // A BG window participated in this cycle (started it, or
    // JOINED a foreground cycle already in flight): never
    // schedule the retry timer. The starter-only suppress
    // flag missed the join — the foreground cycle scheduled
    // a timer that later fired a smart cycle in the
    // background outside any gated window (fix3 MEDIUM).
    // The next foreground/BG cycle replans the due retry.
    if (_cancelChecks.isNotEmpty) return;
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
    // Clamp clock skew: a retry time further out than any real backoff
    // (clock moved backwards) never parks the timer for the skew.
    final delayMs = (earliest - _nowMs).clamp(0, smartMaxRetryDelayMs);
    if (delayMs <= 0) return;
    _retryTimer = Timer(Duration(milliseconds: delayMs), () {
      // Firing outside the foreground / a gated BG window is
      // refused by runOnce's workAllowed gate; the retry is
      // replanned by the next allowed cycle, never run
      // ungated in the background.
      unawaited(_triggerRunOnce());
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
    await _triggerRunOnce();
  }

  /// Profile switched: drop cached lists and replan under the new
  /// profile's own rules (usually disabled → nothing happens).
  void onProfileChanged() {
    _freshBySourceUrl.clear();
    _prevStatus.clear();
    _prevBudgetState.clear();
    unawaited(_triggerRunOnce());
  }

  /// SubscriptionChecker callback: a fresh episode/chapter list for a
  /// subscribed show. Cached for the planner and triggers a cycle.
  void onSubscriptionEpisodes(Subscription sub, List<Episode> episodes) {
    _freshBySourceUrl['${sub.sourceId}|${sub.url}'] = episodes;
    unawaited(_triggerRunOnce());
  }

  /// Engine-change observer (DownloadManager / ChapterDownloader / chapter
  /// store notifications). Smart done → replan (next window, eviction).
  /// Smart failed → record the bounded retry. Holds never reach here, so
  /// Wi-Fi/storage waits never consume retry attempts.
  void handleEngineChange() {
    var replan = false;
    final profile = _profileId();
    final items = host.items();
    // A budget/storage hold depends on EVERY download (manual
    // included): any item finishing/failing or being deleted can
    // free or reveal room, so it replans. So can a change with NO
    // status transition — a chapter deleted through the store
    // (revision listenable), an unknown size becoming known, or
    // recorded bytes dropping. Progress-only notifies (same status,
    // bytes only growing, still unknown) do not: they cannot
    // release a hold and must not spin cycles per progress tick.
    final usageHeld =
        _lastHold == SmartHoldReason.budgetExceeded ||
        _lastHold == SmartHoldReason.budgetUnknownSize ||
        _lastHold == SmartHoldReason.storageFull ||
        _lastHold == SmartHoldReason.unknownSize;
    final currentIds = {for (final i in items) i.id};
    if (usageHeld &&
        _prevBudgetState.keys.any((id) => !currentIds.contains(id))) {
      replan = true; // something was deleted: usage may have dropped
    }
    if (usageHeld) {
      for (final item in items) {
        final prev = _prevBudgetState[item.id];
        if (prev == null) continue;
        final unknown = smartBudgetSizeUnknown(item);
        if (prev.unknown != unknown || item.bytes < prev.bytes) {
          replan = true; // size revealed / usage dropped, same status
          break;
        }
      }
    }
    _observeBudgetItems(items);
    _prevStatus.removeWhere((id, _) => !currentIds.contains(id));
    for (final item in items) {
      final prev = _prevStatus[item.id];
      _prevStatus[item.id] = item.status;
      if (usageHeld && prev != null && prev != item.status) {
        replan = true; // manual/other-profile transitions count too
      }
      if (item.origin != DownloadOrigin.smart) continue;
      // Another profile's bookkeeping is not this profile's to change:
      // its failures are recorded when that profile is active.
      if (item.profileId != profile) continue;
      final firstSight = prev == null;
      if (!firstSight && prev == item.status) continue;
      if (item.status == SmartItemStatus.done) {
        // Also on first sight after a restart: it finished while the
        // app was dead, so the next window/eviction is due a cycle.
        replan = true;
      } else if (item.status == SmartItemStatus.failed) {
        if (item.isChapter && item.error == null) {
          // Interrupted (kill / BG-window pause), not a real
          // failure: never consume a retry attempt. First
          // sight after a restart replans under the usual
          // gates; a live pause transition must NOT replan —
          // that would re-enqueue inside the very window whose
          // gates just closed (fix2 F2).
          if (firstSight) replan = true;
          continue;
        }
        if (firstSight &&
            (item.smartAttempts > 0 || item.nextRetryAtMs != null)) {
          // Failure already recorded before the restart; do not count
          // it twice. A due retry still deserves a cycle.
          if (item.smartAttempts < smartMaxAttempts) replan = true;
          continue;
        }
        if (item.smartAttempts >= smartMaxAttempts) continue;
        // Includes first sight with no bookkeeping: it failed while
        // the app was dead and must not get a free unrecorded retry.
        final attempts = item.smartAttempts + 1;
        final nextRetry = attempts >= smartMaxAttempts
            ? null
            : _nowMs + smartRetryDelayMs(attempts);
        unawaited(host.recordFailure(item, attempts, nextRetry));
        replan = true;
      } else if (item.status == SmartItemStatus.unsupported) {
        if (item.smartAttempts >= smartMaxAttempts &&
            item.nextRetryAtMs == null) {
          continue; // already terminal
        }
        // DASH-only and friends: terminal for smart, manual may still try.
        unawaited(host.recordFailure(item, smartMaxAttempts, null));
      }
    }
    // Manual queue draining also replans a manualFirst hold.
    if (_lastHold == SmartHoldReason.manualFirst && !host.manualQueued) {
      replan = true;
    }
    if (replan && _prefs().enabled) {
      scheduleMicrotask(() => unawaited(_triggerRunOnce()));
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _storeRevision?.removeListener(handleEngineChange);
    super.dispose();
  }
}

/// Measured partial bytes a failed/canceled video record left on
/// disk: recorded progress × expected total, clamped to the total,
/// or the figure captured at cancel time ([DownloadRecord.partialBytes],
/// since cancel resets progress). 0 when neither figure exists
/// (HLS/torrent with no known total, a resolve failure) — the
/// budget gate reads that 0 as UNKNOWN, never as free space; the
/// planner's one due-retry slot keeps it from locking smart
/// downloads forever.
int smartVideoPartialBytes(DownloadRecord r) {
  var partial = r.partialBytes > 0 ? r.partialBytes : 0;
  if (r.bytesTotal > 0 && r.progress > 0) {
    final fraction = r.progress > 1 ? 1.0 : r.progress;
    final measured = (r.bytesTotal * fraction).round();
    final clamped = measured > r.bytesTotal ? r.bytesTotal : measured;
    if (clamped > partial) partial = clamped;
  }
  return partial;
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
    // Failed/canceled: the partial MP4 on disk, measured from the
    // recorded progress — not the expected total, and not 0/free
    // when it cannot be measured (0 = unknown to the budget gate).
    bytes: switch (r.status) {
      DownloadStatus.failed ||
      DownloadStatus.canceled => smartVideoPartialBytes(r),
      _ => r.bytesTotal,
    },
    createdAt: r.createdAt,
    sourceId: r.sourceId,
    showId: r.showId,
    showUrl: r.showUrl,
    number: r.episodeNumber,
    isTorrent: r.isTorrent,
    mode: ContentMode.anime,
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
    mode: c.mode,
    finishedObservedAtMs: c.finishedObservedAtMs,
    smartAttempts: c.smartAttempts,
    nextRetryAtMs: c.nextRetryAtMs,
    error: c.error,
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
    final watch = watchHistory.all();
    final read = readHistory.all();
    // Bounded sweep: the 20 most recently progressed titles of each
    // kind, fetched with bounded concurrency (never 40 serial 25s
    // timeouts). Older titles re-enter the window as soon as progress
    // moves again. Lists the subscription checker just fetched are
    // reused, not fetched twice.
    final tasks = <Future<SmartShowInput?> Function()>[
      for (final e in watch.take(20))
        () async {
          var episodes = freshBySourceUrl['${e.sourceId}|${e.showUrl}'];
          episodes ??= await repo
              .episodes(
                WebUrl(e.showUrl),
                category: e.category,
                sourceId: e.sourceId,
              )
              .timeout(const Duration(seconds: 25));
          final records = manager.all.where(
            (r) =>
                r.sourceId == e.sourceId &&
                (r.showId == e.showId || r.showUrl == e.showUrl),
          );
          return SmartShowInput(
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
          );
        },
      for (final e in read.take(20))
        () async {
          final url = e.detailUrl;
          var episodes = freshBySourceUrl['${e.sourceId}|$url'];
          episodes ??= await repo
              .episodes(WebUrl(url), sourceId: e.sourceId)
              .timeout(const Duration(seconds: 25));
          final mode = e.type.name == 'manga'
              ? ContentMode.manga
              : ContentMode.novel;
          final chapters = _chapters().where(
            (c) => c.sourceId == e.sourceId && c.showId == e.showId,
          );
          return SmartShowInput(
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
          );
        },
    ];
    final fetched = await smartBoundedFetch(tasks);
    final out = fetched.whereType<SmartShowInput>().toList();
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
  bool Function()? workAllowed,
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
    workAllowed: workAllowed,
    // Chapter add/update/delete through the store (including the
    // user deleting a chapter) must reach the service: neither
    // engine notifier fires for a store-only remove, and a budget
    // hold would otherwise never release.
    storeRevision: chapterStore.listenable(),
  );
  manager.addListener(service.handleEngineChange);
  chapterDownloader.addListener(service.handleEngineChange);
  return service;
}
