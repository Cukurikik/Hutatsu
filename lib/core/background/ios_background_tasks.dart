import 'dart:async';

import 'package:flutter/services.dart' show MethodCall;

import '../subscriptions/subscription_store.dart';
import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';
import '../types/id_url_types.dart';

/// Ronde 74: honest iOS background work via BGTaskScheduler
/// (pilihan 15). The owner reversed the old "episode alerts are
/// Android-only" decision, so iOS now gets:
///
///   • BGAppRefreshTask — re-check subscriptions for new
///     episodes/chapters and post a local notification.
///   • BGProcessingTask — continue smart downloads and resume
///     journaled HLS jobs while the system grants a window.
///
/// Honest limits, stated in the settings UI and never papered over:
/// iOS decides if and when these run (Background App Refresh off,
/// Low Power Mode, a force-quit, or an unused app can mean they
/// never run); a refresh window is ~30 seconds including boot, so
/// a cold start that waits on the boot gate can miss it entirely;
/// a processing window ends when iOS says so and downloads then
/// pause until the next window or the next foreground launch —
/// the HLS journal is what makes that resume safe, not a promise
/// of continuous downloading.
///
/// Privacy gates are fail-closed and read live at run time:
/// opt-in is per profile and defaults OFF, Kids and incognito
/// never run background work, an unloaded profile identity never
/// runs it, NSFW-source subscriptions are never checked in the
/// background, and notification titles are generic while any
/// NSFW switch is on. Battery and Wi-Fi gates hold the processing
/// task (the expensive one); the refresh task is a small fetch
/// and is only held by Low Power Mode / a nearly empty battery.
///
/// Degradation: Android keeps its existing foreground-service /
/// native-worker paths untouched, tvOS has no BGTask surface here
/// (no-op), and iOS < 13 has no BGTaskScheduler at all — the
/// native bridge answers nil and Dart treats that as unsupported.
/// The deployment target is iOS 15, so in practice every iPhone
/// that can install the app has the scheduler; the guard stays
/// for honesty, not because it is expected to fire.

/// Which system task woke us.
enum IosBgTaskKind {
  refresh,
  processing;

  static IosBgTaskKind? parse(Object? raw) => switch (raw) {
    'refresh' => IosBgTaskKind.refresh,
    'processing' => IosBgTaskKind.processing,
    _ => null,
  };
}

/// Whether this device has the iOS background-task surface at all
/// (iPhone/iPad; Android and tvOS hide the settings tiles instead
/// of promising a surface that is not there).
bool get iosBackgroundTasksSupported =>
    PlatformInfo.system().isIos && !isAppleTv;

/// Live device facts the native bridge reports at run time.
/// Unknown is represented as null and gates fail closed on it
/// wherever the work is expensive.
class IosBgEnvironment {
  const IosBgEnvironment({
    this.batteryLevel,
    this.charging,
    this.lowPowerMode,
    this.networkSatisfied,
    this.networkExpensive,
  });

  /// Tolerant decode of the bridge map: wrong types become
  /// unknown, never a guessed "fine".
  factory IosBgEnvironment.fromMap(Object? raw) {
    if (raw is! Map) return const IosBgEnvironment();
    final level = raw['batteryLevel'];
    return IosBgEnvironment(
      batteryLevel: level is num && level >= 0 && level <= 1
          ? level.toDouble()
          : null,
      // Unknown stays unknown (null), never a guessed "fine":
      // a missing/wrong-typed fact holds the task (fail-closed).
      charging: raw['charging'] is bool ? raw['charging'] as bool : null,
      lowPowerMode: raw['lowPowerMode'] is bool
          ? raw['lowPowerMode'] as bool
          : null,
      networkSatisfied: raw['networkSatisfied'] is bool
          ? raw['networkSatisfied'] as bool
          : null,
      networkExpensive: raw['networkExpensive'] is bool
          ? raw['networkExpensive'] as bool
          : null,
    );
  }

  /// 0..1, or null when iOS reports unknown (-1).
  final double? batteryLevel;

  /// Null = the bridge did not prove it; gates hold on null.
  final bool? charging;
  final bool? lowPowerMode;

  /// NWPathMonitor facts: satisfied = a usable path exists,
  /// expensive = cellular / personal hotspot class path.
  final bool? networkSatisfied;
  final bool? networkExpensive;

  /// Proven unmetered path (Wi-Fi / wired). Unknown is not Wi-Fi.
  bool get onWifi => networkSatisfied == true && networkExpensive == false;
}

/// Snapshot of every user/profile gate, read live by the injector
/// each time a task runs or the schedule is synced.
class IosBgGate {
  const IosBgGate({
    required this.supported,
    required this.identityLoaded,
    required this.optedIn,
    required this.wifiOnly,
    required this.incognito,
    required this.isKids,
    this.identityKey = '',
  });

  final bool supported;

  /// Profile identity resolved for the current account. During a
  /// logout/account transition the active profile may still be
  /// the previous identity's — never run background work then.
  final bool identityLoaded;

  /// Per-profile opt-in, default off.
  final bool optedIn;

  /// Per-profile: processing (downloads) only on Wi-Fi.
  final bool wifiOnly;
  final bool incognito;
  final bool isKids;

  /// Owner+profile fingerprint of the loaded identity ('' when
  /// unknown). A run captures it at start; if it changes
  /// mid-run the run is cancelled — work started under one
  /// profile must never finish (notify, enqueue, evict, pause)
  /// under another (fix2 F5). A same-identity reload keeps the
  /// same key and does not cancel.
  final String identityKey;
}

/// Why a task did not run. [none] means it may run.
enum IosBgHold {
  none,
  unsupported,
  identityNotLoaded,
  optInOff,
  incognito,
  kids,
  lowPowerMode,
  lowBattery,
  waitingWifi,
  networkUnknown,

  /// The native environment could not be proven (bridge absent,
  /// battery/Low Power/network facts missing). Fail-closed:
  /// unknown never runs background work.
  environmentUnknown,
}

/// Battery floor for the processing task when not charging.
const double iosBgProcessingBatteryFloor = 0.20;

/// Battery floor for the refresh task when not charging.
const double iosBgRefreshBatteryFloor = 0.10;

/// The pure gate decision. Order matters only for which reason is
/// reported; every hold is fail-closed.
IosBgHold iosBgHold(
  IosBgTaskKind kind,
  IosBgGate gate,
  IosBgEnvironment env,
) {
  if (!gate.supported) return IosBgHold.unsupported;
  if (!gate.identityLoaded) return IosBgHold.identityNotLoaded;
  if (!gate.optedIn) return IosBgHold.optInOff;
  if (gate.incognito) return IosBgHold.incognito;
  if (gate.isKids) return IosBgHold.kids;
  if (env.lowPowerMode == null) return IosBgHold.environmentUnknown;
  if (env.lowPowerMode!) return IosBgHold.lowPowerMode;
  final level = env.batteryLevel;
  if (env.charging == null) return IosBgHold.environmentUnknown;
  if (!env.charging!) {
    // An unproven battery level is not a healthy battery.
    if (level == null) return IosBgHold.environmentUnknown;
    final floor = kind == IosBgTaskKind.processing
        ? iosBgProcessingBatteryFloor
        : iosBgRefreshBatteryFloor;
    if (level < floor) return IosBgHold.lowBattery;
  }
  // Both kinds need a proven usable network path; fetching on an
  // unproven/absent network only burns the window.
  if (env.networkSatisfied == null) return IosBgHold.networkUnknown;
  if (env.networkSatisfied == false) return IosBgHold.networkUnknown;
  if (kind == IosBgTaskKind.processing && gate.wifiOnly) {
    if (env.networkExpensive == null) return IosBgHold.networkUnknown;
    if (!env.onWifi) return IosBgHold.waitingWifi;
  }
  return IosBgHold.none;
}

/// Whether [sub] may be checked on iOS (background refresh and
/// foreground resume alike). FAIL-CLOSED allowlist: only a source
/// the injector can prove non-NSFW — a cached repo manifest entry
/// flagged `nsfw: false`, or an installed Aniyomi/Mihon/Kotatsu/
/// IReader/Tsundoku provider flagged `nsfw: false` — may be
/// checked. Everything else is refused: NSFW-flagged sources in
/// any ecosystem, `cs:` (Android native worker, no iOS engine),
/// ecosystems with no per-source NSFW proof here (Echo, Seanime,
/// Hayase, Shosetsu, Stremio, Nuvio, Mangayomi, LNReader, …),
/// and any source id nobody recognises. An unrecognised source
/// must never be assumed safe: its titles would land on the Lock
/// Screen. Refused subscriptions still check on Android exactly
/// as before; on iOS they simply never alert.
bool iosBgSubscriptionAllowed(
  Subscription sub,
  Set<SourceId> knownSafeSourceIds,
) {
  if (sub.sourceId.startsWith('cs:')) return false;
  return knownSafeSourceIds.contains(sub.sourceId);
}

/// Whether a notification title must be generic on the Lock
/// Screen. Any adult/NSFW switch on redacts, and so does a
/// subscription whose source is not proven safe (defence in
/// depth: even if the allowlist above is bypassed, the title
/// never reaches the Lock Screen).
bool iosBgTitleRedacted({
  required bool anyNsfwSwitchOn,
  required bool sourceProvenSafe,
}) => anyNsfwSwitchOn || !sourceProvenSafe;

/// Bridge sender: (method, arguments) -> native reply. Production
/// is the Apple companion channel; tests wire a fake.
typedef IosBgSender = Future<Object?> Function(String method, Object? args);

/// Cooperative cancellation + deadline handed to a worker. A
/// budget timeout flips [isCancelled]; workers must stop doing
/// side effects (fetching, notifying, enqueueing) once it flips —
/// `Future.timeout` alone never cancels the work underneath.
class IosBgRunContext {
  IosBgRunContext({required this.deadline});

  final DateTime deadline;
  bool _cancelled = false;

  bool get isCancelled => _cancelled || !DateTime.now().isBefore(deadline);

  Duration get remaining {
    final left = deadline.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  void cancel() => _cancelled = true;
}

/// Wait until background downloads go idle, the deadline passes,
/// cancellation lands, or the gates stop allowing the work.
/// Returns true only when idle was actually reached — the
/// processing task must not complete while its downloads have
/// not even run yet, and must not keep downloading after Wi-Fi/
/// battery/profile/incognito gates close mid-window. Every
/// non-idle exit while downloads are still active calls
/// [onHold] (the pause) — deadline/cancel included (fix2 F4):
/// returning without pausing left HLS/chapter downloads running
/// past the window the system granted.
Future<bool> iosBgWaitForDownloads({
  required IosBgRunContext context,
  required bool Function() hasActiveDownloads,
  required Future<IosBgHold> Function() currentHold,
  Future<void> Function()? onHold,
  Duration pollInterval = const Duration(seconds: 2),
  Duration pauseGrace = const Duration(seconds: 5),
}) async {
  Future<bool> stop() async {
    if (hasActiveDownloads()) {
      await onHold?.call();
      // Pause is cooperative (HLS stops between segments,
      // chapters between pages): give it a bounded grace to
      // actually go idle before completing the task, instead
      // of completing while fetches are still in flight.
      final graceEnd = DateTime.now().add(pauseGrace);
      while (hasActiveDownloads() &&
          DateTime.now().isBefore(graceEnd)) {
        await Future<void>.delayed(
          const Duration(milliseconds: 100),
        );
      }
    }
    return false;
  }

  while (true) {
    if (!hasActiveDownloads()) return true;
    if (context.isCancelled) return stop();
    // The hold read (native environment) is capped by the
    // remaining window: an environment reply that hangs must
    // not delay the pause past the deadline while downloads
    // keep fetching (fix3 MEDIUM).
    final hold = await currentHold().timeout(
      context.remaining,
      onTimeout: () => IosBgHold.environmentUnknown,
    );
    if (hold != IosBgHold.none) return stop();
    if (context.isCancelled) return stop();
    final wait = context.remaining < pollInterval
        ? context.remaining
        : pollInterval;
    if (wait <= Duration.zero) return stop();
    await Future<void>.delayed(wait);
  }
}

/// Owns the Dart half: schedule sync, pending-task pickup after a
/// cold background launch, native-invoked runs while the process
/// was merely suspended, gate + budget enforcement, and honest
/// completion reporting back to the scheduler.
class IosBackgroundTaskService {
  IosBackgroundTaskService({
    required IosBgSender sender,
    required IosBgGate Function() gate,
    required Future<void> Function(IosBgRunContext context) onRefresh,
    required Future<void> Function(IosBgRunContext context) onProcessing,
    bool Function()? supported,
    Duration refreshBudget = const Duration(seconds: 20),
    Duration processingBudget = const Duration(seconds: 240),
  }) : _sender = sender,
       _gate = gate,
       _onRefresh = onRefresh,
       _onProcessing = onProcessing,
       _supported = supported ?? (() => iosBackgroundTasksSupported),
       _refreshBudget = refreshBudget,
       _processingBudget = processingBudget;

  final IosBgSender _sender;
  final IosBgGate Function() _gate;
  final Future<void> Function(IosBgRunContext context) _onRefresh;
  final Future<void> Function(IosBgRunContext context) _onProcessing;
  final bool Function() _supported;
  final Duration _refreshBudget;
  final Duration _processingBudget;

  /// Serializes runs: a refresh and a processing window that
  /// overlap must not fetch the same subscriptions twice or race
  /// the smart-download cycle.
  Future<bool> _chain = Future<bool>.value(true);

  /// Last hold reason, for diagnostics/tests.
  IosBgHold lastHold = IosBgHold.none;

  bool _pickingUp = false;

  /// Contexts of runs in flight, with the identity each started
  /// under. A profile/account change, incognito, or an opt-out
  /// cancels them cooperatively (fix2 F5): the worker checks
  /// `isCancelled` between side effects and pauses its
  /// downloads, instead of finishing under the new identity.
  final Map<IosBgRunContext, String> _activeRuns = {};

  void _cancelActiveRuns({bool Function(String identityKey)? where}) {
    for (final entry in _activeRuns.entries) {
      if (where == null || where(entry.value)) entry.key.cancel();
    }
  }

  /// Waiters released when identity may have loaded.
  final List<Completer<void>> _identityWaiters = [];

  /// Context of the processing worker currently executing,
  /// null outside a processing window. This — not the
  /// profile's opt-in — is what proves a BG window is
  /// actually open for smart-download work (fix3 MEDIUM):
  /// an opted-in profile with the process merely alive in
  /// the background is not inside any gated window.
  IosBgRunContext? _processingContext;

  bool get isProcessingWindowActive =>
      _processingContext != null && !_processingContext!.isCancelled;

  Duration _budget(IosBgTaskKind kind) =>
      kind == IosBgTaskKind.refresh ? _refreshBudget : _processingBudget;

  /// Wire-up after registration: sync the schedule with the
  /// current profile's opt-in, then pick up tasks that cold-
  /// launched the app before Dart existed. If identity is not
  /// loaded yet the pickup is deferred, never discarded: taking
  /// the parked task now would run it into the identity hold
  /// and complete it as if the decision had been made.
  Future<void> start() async {
    if (!_supported()) return;
    await syncSchedule();
    await pickupPending();
  }

  Future<void>? _contextChangeFuture;
  bool _contextChangeStarted = false;
  bool _contextChangeQueued = false;

  /// Profile/account context changed (identity may have loaded,
  /// switched, or unloaded): re-sync the schedule under the new
  /// identity, release identity waiters, and retry an owed
  /// cold-launch pickup.
  ///
  /// Coalesced (fix3 LOW): an identity-replacing load bumps
  /// identityRevision AND contextRevision synchronously, and
  /// the injector listens to both — the duplicate call must
  /// not disarm/sync/pick up twice. A change landing while
  /// one is already running queues exactly one more pass.
  Future<void> onContextChanged() {
    final inFlight = _contextChangeFuture;
    if (inFlight != null) {
      if (_contextChangeStarted) _contextChangeQueued = true;
      return inFlight;
    }
    late final Future<void> future;
    future = Future<void>.microtask(() async {
      _contextChangeStarted = true;
      try {
        do {
          _contextChangeQueued = false;
          await _onContextChangedOnce();
        } while (_contextChangeQueued);
      } finally {
        _contextChangeStarted = false;
        if (identical(_contextChangeFuture, future)) {
          _contextChangeFuture = null;
        }
      }
    });
    _contextChangeFuture = future;
    return future;
  }

  Future<void> _onContextChangedOnce() async {
    for (final waiter in _identityWaiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _identityWaiters.clear();
    if (!_supported()) return;
    // A run that started under a different (or now-unloaded)
    // identity stops cooperatively; a same-identity reload
    // (cloud merge, first load landing) does not cancel it.
    final gate = _gate();
    _cancelActiveRuns(
      where: (key) => !gate.identityLoaded || key != gate.identityKey,
    );
    // Disarm native dispatch until pickup re-arms it under the
    // (possibly new) loaded identity: the armed latch must not
    // survive a profile switch / logout and dispatch the next
    // task straight into an unloaded or Kids/incognito identity
    // (fix2 F6). pickupPending below re-arms via takePending
    // only when identity is loaded.
    try {
      await _sender('bgTaskDisarm', null);
    } catch (_) {}
    await syncSchedule();
    await pickupPending();
  }

  /// Take every parked native task (refresh AND processing can
  /// both be pending) and run + complete each with its own
  /// token, so a completion can never land on a different task
  /// instance of the same kind. No-op until identity is loaded.
  Future<void> pickupPending() async {
    if (!_supported() || _pickingUp) return;
    if (!_gate().identityLoaded) return;
    _pickingUp = true;
    try {
      while (true) {
        Object? pending;
        try {
          pending = await _sender('bgTaskTakePending', null);
        } catch (_) {
          return; // Bridge absent (old build): nothing to pick up.
        }
        final parsed = _parsePending(pending);
        if (parsed == null) return;
        final (kind, token) = parsed;
        final success = await run(kind);
        try {
          await _sender('bgTaskComplete', {
            'kind': kind.name,
            'token': token,
            'success': success,
          });
        } catch (_) {
          // The expiration handler already completed it natively;
          // a late completion is discarded there, never an error.
        }
        // Identity may have unloaded while that task ran; leave
        // any further parked task for the next identity.
        if (!_gate().identityLoaded) return;
      }
    } finally {
      _pickingUp = false;
    }
  }

  /// Native pending reply: `{'kind': 'refresh', 'token': '…'}`.
  /// A bare kind string (older native half) still parses, with
  /// a null token.
  (IosBgTaskKind, String?)? _parsePending(Object? raw) {
    if (raw is Map) {
      final kind = IosBgTaskKind.parse(raw['kind']);
      if (kind == null) return null;
      final token = raw['token'];
      return (kind, token is String ? token : null);
    }
    final kind = IosBgTaskKind.parse(raw);
    return kind == null ? null : (kind, null);
  }

  /// Submit or cancel both system tasks to match the active
  /// profile's opt-in. Called on start, on opt-in change, on
  /// incognito change, and on profile/account transition — a
  /// profile that never opted in must not inherit the previous
  /// profile's schedule, and incognito/Kids never keep one.
  ///
  /// Identity not loaded is UNKNOWN, not "off": cancelling then
  /// would tear down the opted-in profile's schedule on every
  /// cold launch (and resubmitting resets the earliest date).
  /// The run-time gate still refuses work until identity loads.
  Future<void> syncSchedule() async {
    if (!_supported()) return;
    final gate = _gate();
    final enabled =
        gate.identityLoaded &&
        gate.optedIn &&
        !gate.isKids &&
        !gate.incognito;
    if (!enabled) {
      // Opt-out / Kids / incognito / identity lost mid-run:
      // the run in flight stops too, not just future windows
      // (fix2 F5). Cancelling is cooperative — the worker
      // pauses its downloads and does no further side effects.
      _cancelActiveRuns();
    }
    if (!gate.identityLoaded) return;
    try {
      await _sender('bgTaskSchedule', {
        'enabled': enabled,
        'wifiOnly': gate.wifiOnly,
      });
    } catch (_) {
      // Optional OS surface; never interrupt the app for it.
    }
  }

  /// Native -> Dart entry while the process was suspended in
  /// memory: the bridge invokes `bgTaskRun` with the kind and
  /// completes the system task with the bool we return.
  Future<Object?> handleNativeCall(MethodCall call) async {
    if (call.method != 'bgTaskRun') return null;
    final args = call.arguments;
    final kind = IosBgTaskKind.parse(args is Map ? args['kind'] : args);
    if (kind == null) return false;
    // Dispatched into an unloaded identity (disarm raced the
    // delivery): tell native to keep the task parked instead
    // of consuming it into the identity hold (fix2 F6).
    if (!_gate().identityLoaded) return 'deferred';
    return run(kind);
  }

  /// Run one task under the gates and its time budget. A gate
  /// hold completes as success (the decision was the work —
  /// reporting failure would teach iOS to schedule us less for
  /// obeying the user's own settings); a timeout or a thrown
  /// worker completes as failure. An unloaded identity is the
  /// one hold that WAITS (bounded by the budget) instead of
  /// discarding the task: the identity may resolve seconds
  /// later, and completing now would throw the window away.
  Future<bool> run(IosBgTaskKind kind) {
    final next = _chain.then((_) => _runOnce(kind));
    // Keep the chain alive even if a run somehow throws.
    _chain = next.then((v) => v, onError: (_) => false);
    return next;
  }

  Future<bool> _runOnce(IosBgTaskKind kind) async {
    if (!_supported()) {
      lastHold = IosBgHold.unsupported;
      return true;
    }
    final context = IosBgRunContext(
      deadline: DateTime.now().add(_budget(kind)),
    );
    _activeRuns[context] = _gate().identityKey;
    try {
      return await _runGated(kind, context);
    } finally {
      _activeRuns.remove(context);
    }
  }

  Future<bool> _runGated(IosBgTaskKind kind, IosBgRunContext context) async {
    // Wait out an identity transition, bounded by the budget.
    while (!_gate().identityLoaded && !context.isCancelled) {
      final waiter = Completer<void>();
      _identityWaiters.add(waiter);
      try {
        await waiter.future.timeout(context.remaining);
      } on TimeoutException {
        break;
      } finally {
        _identityWaiters.remove(waiter);
      }
    }
    if (context.isCancelled) return false;
    var env = const IosBgEnvironment();
    try {
      // Capped by the remaining budget (fix3 MEDIUM): an
      // environment reply that hangs must not park the run
      // (and the serialized chain behind it) past the
      // deadline, nor let work start after it.
      env = IosBgEnvironment.fromMap(
        await _sender(
          'bgTaskEnvironment',
          null,
        ).timeout(context.remaining),
      );
    } on TimeoutException {
      context.cancel();
      return false;
    } catch (_) {
      // Unknown environment: every fact stays null and the gate
      // holds fail-closed for both kinds.
    }
    final gate = _gate();
    // Bind the run to the identity that actually passed the
    // gate (it may have loaded while we waited).
    _activeRuns[context] = gate.identityKey;
    final hold = iosBgHold(kind, gate, env);
    lastHold = hold;
    if (hold != IosBgHold.none) return true;
    if (context.isCancelled) return false;
    // Identity changed while the environment was read: do not
    // start work under the new profile on the old one's window.
    if (_gate().identityKey != gate.identityKey ||
        !_gate().identityLoaded) {
      return true;
    }
    try {
      if (kind == IosBgTaskKind.processing) {
        _processingContext = context;
      }
      final work = kind == IosBgTaskKind.refresh
          ? _onRefresh(context)
          : _onProcessing(context);
      await work.timeout(context.remaining);
      return !context.isCancelled;
    } on TimeoutException {
      // Cancel cooperatively: the worker's context flips so it
      // stops fetching/notifying/enqueueing after we complete.
      context.cancel();
      return false;
    } catch (_) {
      context.cancel();
      return false;
    } finally {
      if (identical(_processingContext, context)) {
        _processingContext = null;
      }
    }
  }

  /// Current hold for [kind] from live gates + environment, for
  /// mid-window revalidation while downloads run. With
  /// [context] the environment read is capped by the
  /// remaining window and a hang reads as
  /// [IosBgHold.environmentUnknown] (hold + pause), never as
  /// permission to keep working past the deadline.
  Future<IosBgHold> currentHold(
    IosBgTaskKind kind, {
    IosBgRunContext? context,
  }) async {
    var env = const IosBgEnvironment();
    try {
      final reply = _sender('bgTaskEnvironment', null);
      env = IosBgEnvironment.fromMap(
        context == null
            ? await reply
            : await reply.timeout(context.remaining),
      );
    } on TimeoutException {
      return IosBgHold.environmentUnknown;
    } catch (_) {}
    return iosBgHold(kind, _gate(), env);
  }
}
