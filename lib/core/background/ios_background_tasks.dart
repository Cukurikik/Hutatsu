import 'dart:async';

import 'package:flutter/services.dart' show MethodCall;

import '../notify/subscription_store.dart';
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
    this.charging = false,
    this.lowPowerMode = false,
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
      charging: raw['charging'] == true,
      lowPowerMode: raw['lowPowerMode'] == true,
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
  final bool charging;
  final bool lowPowerMode;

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
  if (env.lowPowerMode) return IosBgHold.lowPowerMode;
  final level = env.batteryLevel;
  if (!env.charging && level != null) {
    final floor = kind == IosBgTaskKind.processing
        ? iosBgProcessingBatteryFloor
        : iosBgRefreshBatteryFloor;
    if (level < floor) return IosBgHold.lowBattery;
  }
  if (kind == IosBgTaskKind.processing && gate.wifiOnly) {
    if (env.networkSatisfied == null || env.networkExpensive == null) {
      return IosBgHold.networkUnknown;
    }
    if (!env.onWifi) return IosBgHold.waitingWifi;
  }
  return IosBgHold.none;
}

/// Whether [sub] may be checked by the iOS background refresh.
/// NSFW-source subscriptions are never fetched in the background
/// (their titles would land on the Lock Screen and the fetch
/// itself is exactly what incognito/Kids gates exist to avoid);
/// they still check on foreground resume like everything else.
/// `cs:` subscriptions belong to the Android native worker and
/// have no iOS engine behind them.
bool iosBgSubscriptionAllowed(
  Subscription sub,
  Set<SourceId> nsfwSourceIds,
) {
  if (sub.sourceId.startsWith('cs:')) return false;
  if (nsfwSourceIds.contains(sub.sourceId)) return false;
  return true;
}

/// Bridge sender: (method, arguments) -> native reply. Production
/// is the Apple companion channel; tests wire a fake.
typedef IosBgSender = Future<Object?> Function(String method, Object? args);

/// Owns the Dart half: schedule sync, pending-task pickup after a
/// cold background launch, native-invoked runs while the process
/// was merely suspended, gate + budget enforcement, and honest
/// completion reporting back to the scheduler.
class IosBackgroundTaskService {
  IosBackgroundTaskService({
    required IosBgSender sender,
    required IosBgGate Function() gate,
    required Future<void> Function() onRefresh,
    required Future<void> Function() onProcessing,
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
  final Future<void> Function() _onRefresh;
  final Future<void> Function() _onProcessing;
  final bool Function() _supported;
  final Duration _refreshBudget;
  final Duration _processingBudget;

  /// Serializes runs: a refresh and a processing window that
  /// overlap must not fetch the same subscriptions twice or race
  /// the smart-download cycle.
  Future<bool> _chain = Future<bool>.value(true);

  /// Last hold reason, for diagnostics/tests.
  IosBgHold lastHold = IosBgHold.none;

  /// Wire-up after registration: sync the schedule with the
  /// current profile's opt-in, then pick up a task that cold-
  /// launched the app before Dart existed. No-op off iOS.
  Future<void> start() async {
    if (!_supported()) return;
    await syncSchedule();
    Object? pending;
    try {
      pending = await _sender('bgTaskTakePending', null);
    } catch (_) {
      return; // Bridge absent (old build): nothing to pick up.
    }
    final kind = IosBgTaskKind.parse(pending);
    if (kind == null) return;
    final success = await run(kind);
    try {
      await _sender('bgTaskComplete', {
        'kind': kind.name,
        'success': success,
      });
    } catch (_) {
      // The expiration handler already completed it natively;
      // a late completion is discarded there, never an error here.
    }
  }

  /// Submit or cancel both system tasks to match the active
  /// profile's opt-in. Called on start, on opt-in change, and on
  /// profile/account transition — a profile that never opted in
  /// must not inherit the previous profile's schedule.
  Future<void> syncSchedule() async {
    if (!_supported()) return;
    final gate = _gate();
    try {
      await _sender('bgTaskSchedule', {
        'enabled': gate.optedIn && gate.identityLoaded && !gate.isKids,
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
    final kind = IosBgTaskKind.parse(call.arguments);
    if (kind == null) return false;
    return run(kind);
  }

  /// Run one task under the gates and its time budget. A gate
  /// hold completes as success (the decision was the work —
  /// reporting failure would teach iOS to schedule us less for
  /// obeying the user's own settings); a timeout or a thrown
  /// worker completes as failure.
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
    var env = const IosBgEnvironment();
    try {
      env = IosBgEnvironment.fromMap(
        await _sender('bgTaskEnvironment', null),
      );
    } catch (_) {
      // Unknown environment: processing holds fail-closed via
      // the Wi-Fi gate; refresh may still run its small fetch.
    }
    final hold = iosBgHold(kind, _gate(), env);
    lastHold = hold;
    if (hold != IosBgHold.none) return true;
    try {
      final work = kind == IosBgTaskKind.refresh
          ? _onRefresh()
          : _onProcessing();
      await work.timeout(
        kind == IosBgTaskKind.refresh ? _refreshBudget : _processingBudget,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
