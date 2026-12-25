import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

/// Firebase Remote Config, fail-closed (Firebase F3).
///
/// Remote Config is a one-way channel of non-personal feature flags
/// and kill switches from the Firebase Console to the app. It must
/// never become a channel for user data: no account/profile/title/
/// search value is sent, no parameter is targeted at a person, and
/// the only parameters that exist are the allowlisted ones below.
///
/// The privacy gate mirrors the Analytics gate (F2) exactly: a fetch
/// may happen only for a loaded identity that is signed in and
/// healthy (no reconnect needed), on a non-Kids profile, with
/// incognito off and no device-wide opt-out. Guest, unknown, Kids,
/// incognito, and opted-out states never touch the SDK at all — no
/// defaults are set, nothing is fetched or activated, and every
/// getter answers the local default. Nothing fetches natively at
/// boot; the first SDK contact is the first gate-open [sync].
///
/// A failed or offline fetch fails to the local defaults, never to
/// a crash and never to a half-applied value.

/// Set by boot once `Firebase.initializeApp()` has succeeded.
/// Until then the gate is closed: touching
/// `FirebaseRemoteConfig.instance` without an app throws, and a
/// build without Firebase config must simply stay on defaults.
final ValueNotifier<bool> remoteConfigFirebaseReady =
    ValueNotifier<bool>(false);

/// Whether this platform can run Remote Config at all. The plugin
/// supports Android and iOS here; tvOS has no Remote Config plugin,
/// and this repo ships no desktop/web target, so those are honestly
/// unsupported and never touch the SDK.
bool get remoteConfigPlatformSupported =>
    !kIsWeb && PlatformInfo.system().isMobile && !isAppleTv;

/// The allowlisted parameters. This enum is the whole surface:
/// there is no API that reads an arbitrary key, so a Console
/// parameter outside this list can never reach the app, and no
/// value here can carry personal data.
enum RemoteConfigParameter {
  /// Kill switch: when true, the app is in maintenance mode.
  maintenanceMode('hutatsu_maintenance_mode', false),

  /// Kill switch: builds older than this version code are too old.
  /// Zero (the local default) disables the check.
  minSupportedVersionCode('hutatsu_min_supported_version_code', 0);

  const RemoteConfigParameter(this.key, this.localDefault);

  final String key;
  final Object localDefault;
}

/// Local defaults handed to the SDK on the first gate-open sync,
/// identical to what the getters answer while the gate is closed.
Map<String, Object> get remoteConfigLocalDefaults => {
  for (final parameter in RemoteConfigParameter.values)
    parameter.key: parameter.localDefault,
};

/// One snapshot of every input the gate reads. The injector builds
/// this live from auth/profile/incognito/opt-out state; tests build
/// it directly.
class RemoteConfigGate {
  const RemoteConfigGate({
    required this.supported,
    required this.firebaseReady,
    required this.identityLoaded,
    required this.signedInHealthy,
    required this.isKids,
    required this.incognito,
    required this.optedOut,
  });

  final bool supported;
  final bool firebaseReady;

  /// The profile store has loaded for the current user. Before
  /// that, the active profile is a placeholder and its Kids flag
  /// proves nothing, so the gate stays closed.
  final bool identityLoaded;

  /// Signed in with a live session (not guest, not unknown, not
  /// waiting on a reconnect).
  final bool signedInHealthy;
  final bool isKids;
  final bool incognito;
  final bool optedOut;

  bool get open =>
      supported &&
      firebaseReady &&
      identityLoaded &&
      signedInHealthy &&
      !isKids &&
      !incognito &&
      !optedOut;

  /// Whether this state may turn the device-wide opt-out back off.
  /// Turning the opt-out ON is always allowed; undoing it needs a
  /// loaded, signed-in, non-Kids profile, so a Kids or guest
  /// session can never re-enable fetching an adult turned off
  /// (the F2 rule). Incognito may undo it; fetching itself stays
  /// blocked while incognito is on.
  bool get canUndoOptOut => identityLoaded && signedInHealthy && !isKids;
}

enum RemoteConfigStatus {
  /// No Remote Config plugin on this platform (tvOS/desktop/web).
  unsupported,

  /// Gate closed: guest/unknown/Kids/incognito/opt-out, or
  /// Firebase not ready. The SDK has not been touched for this
  /// state and getters answer local defaults.
  closed,

  /// A gate-open fetch is in flight.
  fetching,

  /// The last gate-open fetch finished and values were activated
  /// (or the SDK served its throttled cache). Getters read the SDK.
  active,

  /// The last gate-open fetch failed (offline, throttled hard, no
  /// Console template yet). Getters answer local defaults; a later
  /// sync retries after [RemoteConfigService.failureRetryInterval].
  fetchFailed,
}

/// The SDK seam. Only the production implementation below touches
/// Firebase; tests substitute a recording fake and prove the gate
/// never calls it while closed. The seam deliberately has no API
/// that sends anything: no user properties, no custom signals, no
/// arbitrary keys.
abstract interface class RemoteConfigBackend {
  Future<void> setDefaults(Map<String, Object> defaults);
  Future<void> setMinimumFetchInterval(Duration interval);
  Future<bool> fetchAndActivate();
  bool getBool(String key);
  int getInt(String key);
}

class FirebaseRemoteConfigBackend implements RemoteConfigBackend {
  FirebaseRemoteConfig get _remoteConfig => FirebaseRemoteConfig.instance;

  @override
  Future<void> setDefaults(Map<String, Object> defaults) =>
      _remoteConfig.setDefaults(defaults);

  @override
  Future<void> setMinimumFetchInterval(Duration interval) =>
      _remoteConfig.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: interval,
        ),
      );

  @override
  Future<bool> fetchAndActivate() => _remoteConfig.fetchAndActivate();

  @override
  bool getBool(String key) => _remoteConfig.getBool(key);

  @override
  int getInt(String key) => _remoteConfig.getInt(key);
}

/// Device-wide opt-out, persisted in the same box as incognito.
/// Device-wide on purpose: switching profile or account cannot
/// walk around an opt-out an adult set on this device.
abstract final class RemoteConfigOptOut {
  static const String boxName = 'privacy_prefs';
  static const String _key = 'remote_config_opt_out';

  static final ValueNotifier<bool> notifier = ValueNotifier<bool>(false);

  static bool get optedOut => notifier.value;

  // The shared privacy_prefs box may already be open typed
  // compatibly with the bool stored here (Box<bool>,
  // Box<Object?> or Box<Object>); plain Hive.box<dynamic> then
  // threw HiveError, init ignored a stored explicit opt-in,
  // and an explicit opt-out early-returned without landing on
  // disk so a later dynamic launch resumed fetching
  // (siklus198, residual197). Whitelist those types for
  // read+write; an incompatible foreign box stays untouched
  // and fail-closed opted out.
  static ({Object? Function() get, Future<void> Function(bool) put})?
  _openBoxOrNull() {
    try {
      final box = Hive.box(boxName);
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through to the bool-compatible typed boxes
    }
    try {
      final box = Hive.box<Object?>(boxName);
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through
    }
    try {
      final box = Hive.box<Object>(boxName);
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through
    }
    try {
      final box = Hive.box<bool>(boxName);
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      return null;
    }
  }

  static Future<void> init() async {
    try {
      if (Hive.isBoxOpen(boxName)) {
        final typed = _openBoxOrNull();
        if (typed == null) {
          // Incompatible foreign box: the stored choice is
          // unreadable, so fail closed opted out without
          // writing into a box this switch does not own.
          notifier.value = true;
          return;
        }
        final stored = typed.get();
        // Fail closed: only an explicit stored `false` (or
        // nothing stored yet) means "not opted out".
        notifier.value = stored != null && stored != false;
        return;
      }
      final box = await openBoxSafely(boxName);
      final stored = box.get(_key);
      // Fail closed: only an explicit stored `false` (or nothing
      // stored yet) means "not opted out". A wrong-typed value is
      // corruption, and corruption must not re-enable fetching.
      notifier.value = stored != null && stored != false;
    } catch (e, st) {
      notifier.value = true;
      ErrorReporting.logError(e, st, context: 'remote_config_opt_out');
    }
  }

  static Future<void> set(bool value) async {
    if (value == notifier.value) return;
    notifier.value = value;
    try {
      if (Hive.isBoxOpen(boxName)) {
        final typed = _openBoxOrNull();
        if (typed == null) {
          // Incompatible foreign box: the explicit choice
          // applies to this session only and is never written
          // into a box this switch does not own; it becomes
          // durable once the box is reopened compatibly.
          return;
        }
        await typed.put(value);
        return;
      }
      final box = await openBoxSafely(boxName);
      await box.put(_key, value);
    } catch (e, st) {
      // The in-memory choice still applies for this session; a
      // failed persist must not crash the settings toggle.
      ErrorReporting.logError(e, st, context: 'remote_config_opt_out');
    }
  }
}

class RemoteConfigService {
  RemoteConfigService({
    required RemoteConfigGate Function() gate,
    RemoteConfigBackend? backend,
    DateTime Function()? now,
  }) : _gate = gate,
       _backend = backend ?? FirebaseRemoteConfigBackend(),
       _now = now ?? DateTime.now;

  /// How stale a successful fetch may get before a gate-open sync
  /// fetches again. Matches the SDK minimum fetch interval set on
  /// the backend, so the SDK throttle and this guard agree.
  static const Duration fetchInterval = Duration(hours: 12);

  /// A failed fetch retries sooner than a successful one, but
  /// never in a hot loop: resume/profile churn cannot hammer the
  /// network while offline.
  static const Duration failureRetryInterval = Duration(hours: 1);

  final RemoteConfigGate Function() _gate;
  final RemoteConfigBackend _backend;
  final DateTime Function() _now;

  final ValueNotifier<RemoteConfigStatus> status =
      ValueNotifier<RemoteConfigStatus>(RemoteConfigStatus.closed);

  /// Serializes syncs so a close can never interleave with a fetch
  /// (the F2 queue pattern): a Kids/opt-out sync queued behind an
  /// in-flight fetch runs after it and closes the gate, and the
  /// getters below re-read the live gate so values stop being
  /// served the moment the gate closes, queue or not.
  Future<void> _queue = Future<void>.value();

  bool _defaultsSet = false;
  bool _gateOpen = false;
  DateTime? _lastSuccessAt;
  DateTime? _lastFailureAt;

  /// Re-evaluates the gate. Call on every identity/profile/
  /// incognito/opt-out/auth change and on app resume. Cheap and
  /// idempotent while the gate state is unchanged; fetches only on
  /// a closed-to-open transition or when the last fetch is stale.
  Future<void> sync() {
    // Never throws: callers fire-and-forget this from listeners,
    // and a throwing gate closure must close the gate, not crash
    // a profile switch.
    final run = _queue.then((_) => _sync()).catchError(
      (Object e, StackTrace st) {
        _gateOpen = false;
        status.value = RemoteConfigStatus.closed;
        ErrorReporting.logError(e, st, context: 'remote_config');
      },
    );
    _queue = run;
    return run;
  }

  Future<void> _sync() async {
    final gate = _gate();
    if (!gate.supported) {
      _gateOpen = false;
      status.value = RemoteConfigStatus.unsupported;
      return;
    }
    if (!gate.open) {
      // Never touch the SDK from a closed state — not even to
      // "clean up". There is nothing to clean: no fetch was made
      // for this state, and the getters answer local defaults.
      _gateOpen = false;
      status.value = RemoteConfigStatus.closed;
      return;
    }
    final now = _now();
    final freshSuccess =
        _lastSuccessAt != null &&
        now.difference(_lastSuccessAt!) < fetchInterval;
    final recentFailure =
        _lastFailureAt != null &&
        now.difference(_lastFailureAt!) < failureRetryInterval;
    if (_gateOpen && (freshSuccess || recentFailure)) {
      // Still open and nothing is stale: keep serving the last
      // outcome without another SDK round-trip.
      status.value = freshSuccess
          ? RemoteConfigStatus.active
          : RemoteConfigStatus.fetchFailed;
      return;
    }
    _gateOpen = true;
    status.value = RemoteConfigStatus.fetching;
    try {
      if (!_defaultsSet) {
        await _backend.setDefaults(remoteConfigLocalDefaults);
        await _backend.setMinimumFetchInterval(fetchInterval);
        _defaultsSet = true;
      }
      // The gate may have closed while defaults were being set.
      // Do not fetch for a state that no longer allows it.
      if (!_gate().open) {
        _gateOpen = false;
        status.value = RemoteConfigStatus.closed;
        return;
      }
      await _backend.fetchAndActivate();
      // Closed mid-fetch: activation may already have landed in
      // the SDK cache, but nothing reads it while the gate is
      // closed (the getters re-check the live gate), and the next
      // gate-open sync refreshes it. Report closed, not active.
      if (!_gate().open) {
        _gateOpen = false;
        status.value = RemoteConfigStatus.closed;
        return;
      }
      _lastSuccessAt = _now();
      _lastFailureAt = null;
      status.value = RemoteConfigStatus.active;
    } catch (e, st) {
      // Offline / no Console template / SDK error: fail to the
      // local defaults. Never crash, never serve a partial value.
      _lastFailureAt = _now();
      status.value = _gate().open
          ? RemoteConfigStatus.fetchFailed
          : RemoteConfigStatus.closed;
      if (status.value == RemoteConfigStatus.closed) _gateOpen = false;
      ErrorReporting.logError(e, st, context: 'remote_config');
    }
  }

  /// Whether SDK values may be served right now: the last sync
  /// activated values AND the live gate is still open. The live
  /// re-check is what makes a profile switch to Kids, incognito,
  /// or an opt-out stop serving fetched values immediately, before
  /// the queued close sync runs.
  bool get _serving =>
      status.value == RemoteConfigStatus.active && _gate().open;

  bool get maintenanceMode {
    if (!_serving) return false;
    try {
      return _backend.getBool(RemoteConfigParameter.maintenanceMode.key);
    } catch (_) {
      return false;
    }
  }

  int get minSupportedVersionCode {
    if (!_serving) return 0;
    try {
      final value = _backend.getInt(
        RemoteConfigParameter.minSupportedVersionCode.key,
      );
      // A negative or absurd Console value must not brick the app:
      // only a plausible positive version code counts.
      return value > 0 ? value : 0;
    } catch (_) {
      return 0;
    }
  }
}
