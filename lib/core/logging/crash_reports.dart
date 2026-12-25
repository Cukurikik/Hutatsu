import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';

/// Firebase Crashlytics, fail-closed (Firebase F1).
///
/// Crash reports may be collected only for a loaded identity that
/// is signed in and healthy (no reconnect needed), on a non-Kids
/// profile, with incognito off, no device-wide opt-out, and a
/// non-debug build — the same gate as Analytics (F2) and Remote
/// Config (F3). Guest, unknown, Kids, incognito, opted-out, and
/// debug states never record, note, or set keys.
///
/// Native collection defaults OFF (AndroidManifest
/// `firebase_crashlytics_collection_enabled=false`, iOS/tvOS
/// Info.plist `FirebaseCrashlyticsCollectionEnabled=false`), so a
/// fresh install collects nothing before Dart evaluates the gate.
/// The one SDK contact a closed state may make is protective:
/// disabling collection (a previous adult session's enabled flag
/// persists in the SDK and would otherwise outlive a switch to
/// Kids/guest) and deleting unsent reports. While identity is
/// still loading the close is disable-only, so a fatal crash
/// report from the previous adult session survives until the gate
/// can prove who is signed in; a definitively closed state
/// (guest/Kids/incognito/opt-out/debug, logout, profile switch)
/// also deletes unsent reports.
///
/// Nothing identifying is ever attached: no user id, profile id,
/// title, search query, or URL. Custom keys and breadcrumbs pass
/// a static allowlist (see [CrashlyticsService.setKey] /
/// [CrashlyticsService.note]), and a recorded error contributes
/// only its runtime type plus stack trace — never its message,
/// which routinely embeds unquoted titles, ids, source names,
/// UUIDs, bare domains, and slugs no sanitizer can reliably
/// strip. Firebase is not auth here (Supabase is),
/// and there is no Firestore/Storage involvement.

/// Set by boot once `Firebase.initializeApp()` has succeeded.
/// Until then the gate is closed: touching
/// `FirebaseCrashlytics.instance` without an app throws, and a
/// build without Firebase config must simply not report.
final ValueNotifier<bool> crashlyticsFirebaseReady =
    ValueNotifier<bool>(false);

/// Whether this platform can run Crashlytics at all. The plugin
/// supports Android and iOS here; there is no tvOS Crashlytics
/// plugin in this repo and no desktop/web target, so those are
/// honestly unsupported and never touch the SDK.
bool get crashlyticsPlatformSupported =>
    !kIsWeb && PlatformInfo.system().isMobile && !isAppleTv;

/// One snapshot of every input the gate reads. The injector builds
/// this live from auth/profile/incognito/opt-out state; tests
/// build it directly.
class CrashlyticsGate {
  const CrashlyticsGate({
    required this.supported,
    required this.firebaseReady,
    required this.identityLoaded,
    required this.signedInHealthy,
    required this.isKids,
    required this.incognito,
    required this.optedOut,
    this.debugBuild = false,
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

  /// Debug builds never collect: a crash while developing is
  /// already on the console.
  final bool debugBuild;

  bool get open =>
      supported &&
      firebaseReady &&
      identityLoaded &&
      signedInHealthy &&
      !isKids &&
      !incognito &&
      !optedOut &&
      !debugBuild;

  /// Whether this state may turn the device-wide opt-out back
  /// off. Turning the opt-out ON is always allowed; undoing it
  /// needs a loaded, signed-in, non-Kids profile, so a Kids or
  /// guest session can never re-enable reporting an adult turned
  /// off (the F2 rule). Incognito may undo it; collection itself
  /// stays blocked while incognito is on.
  bool get canUndoOptOut => identityLoaded && signedInHealthy && !isKids;
}

enum CrashlyticsStatus {
  /// No Crashlytics plugin on this platform (tvOS/desktop/web).
  unsupported,

  /// Gate closed: guest/unknown/Kids/incognito/opt-out/debug,
  /// Firebase not ready, or suspended in the background.
  closed,

  /// Collection is enabled for the current adult profile.
  active,

  /// The last gate-open enable failed (SDK error). A later sync
  /// retries; nothing is recorded meanwhile.
  failed,
}

/// The SDK seam. Only the production implementation below touches
/// Firebase; tests substitute a recording fake and prove the gate
/// never records while closed. The seam deliberately has no API
/// that identifies a person: no user id setter exists here.
abstract interface class CrashlyticsBackend {
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> deleteUnsentReports();
  Future<void> recordError(
    String errorType,
    StackTrace? stack, {
    required bool fatal,
  });
  Future<void> log(String breadcrumb);
  Future<void> setCustomKey(String key, String value);
}

class FirebaseCrashlyticsBackend implements CrashlyticsBackend {
  FirebaseCrashlytics get _crashlytics => FirebaseCrashlytics.instance;

  @override
  Future<void> setCollectionEnabled(bool enabled) =>
      _crashlytics.setCrashlyticsCollectionEnabled(enabled);

  @override
  Future<void> deleteUnsentReports() => _crashlytics.deleteUnsentReports();

  @override
  Future<void> recordError(
    String errorType,
    StackTrace? stack, {
    required bool fatal,
  }) => _crashlytics.recordError(errorType, stack, fatal: fatal);

  @override
  Future<void> log(String breadcrumb) => _crashlytics.log(breadcrumb);

  @override
  Future<void> setCustomKey(String key, String value) =>
      _crashlytics.setCustomKey(key, value);
}

/// Device-wide opt-out, persisted in the same box as incognito.
/// Device-wide on purpose: switching profile or account cannot
/// walk around an opt-out an adult set on this device. Separate
/// from the Analytics and Remote Config opt-outs.
abstract final class CrashlyticsOptOut {
  static const String boxName = 'privacy_prefs';
  static const String _key = 'crashlytics_opt_out';

  /// Starts opted out: until [init] has read the stored choice,
  /// the honest answer is "do not collect".
  static final ValueNotifier<bool> notifier = ValueNotifier<bool>(true);

  static bool get optedOut => notifier.value;

  /// A persist that failed and is being retried on a timer. While
  /// this is set the in-memory [notifier] is the honest session
  /// state, but it is not yet durable — so [set] with the same
  /// value retries instead of early-returning, and the retry
  /// keeps running (bounded) until the choice lands on disk.
  static bool _persistFailed = false;
  static int _persistAttempts = 0;
  static Timer? _persistRetryTimer;

  /// Serializes persist attempts so a slow older write can never
  /// land after a newer choice and leave disk disagreeing with
  /// the in-memory state.
  static Future<void> _persistQueue = Future<void>.value();

  static const int _maxPersistAttempts = 6;

  @visibleForTesting
  static Duration persistRetryDelay = const Duration(seconds: 5);

  /// Test seam: replaces the Hive write so a failing persist can
  /// be simulated without corrupting a real box.
  @visibleForTesting
  static Future<void> Function(bool value)? persistOverrideForTest;

  @visibleForTesting
  static void resetForTest() {
    _persistRetryTimer?.cancel();
    _persistRetryTimer = null;
    _persistFailed = false;
    _persistAttempts = 0;
    _persistQueue = Future<void>.value();
    persistOverrideForTest = null;
    persistRetryDelay = const Duration(seconds: 5);
    notifier.value = true;
  }


  // The shared privacy_prefs box may already be open typed
  // compatibly with the bool stored here (Box<bool>,
  // Box<Object?> or Box<Object>); plain Hive.box<dynamic> then
  // threw HiveError, init ignored a stored explicit opt-in,
  // and an explicit opt-out never landed on disk so a later
  // dynamic launch resumed crash collection (siklus197,
  // residual196). Whitelist those types for read+write; an
  // incompatible foreign box stays untouched and fail-closed
  // opted out.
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
          // writing into it or burning persist retries.
          notifier.value = true;
          _persistFailed = false;
          return;
        }
        if (quarantinedBoxes.contains(boxName)) {
          notifier.value = true;
          _persistAttempts = 0;
          await _tryPersist(true);
          return;
        }
        final stored = typed.get();
        notifier.value = stored != null && stored != false;
        _persistFailed = false;
        return;
      }
      final box = await openBoxSafely(boxName);
      if (quarantinedBoxes.contains(boxName)) {
        // The box file was unreadable this launch and reopened
        // empty, so a stored opt-out may have been lost with it.
        // Corruption must never silently re-enable reporting:
        // fail closed and persist the opt-out into the fresh box
        // (retried on failure) so the next launch reads it back.
        notifier.value = true;
        _persistAttempts = 0;
        await _tryPersist(true);
        return;
      }
      final stored = box.get(_key);
      // Fail closed: only an explicit stored `false` (or nothing
      // stored yet) means "not opted out". A wrong-typed value is
      // corruption, and corruption must not re-enable reporting.
      notifier.value = stored != null && stored != false;
      _persistFailed = false;
    } catch (_) {
      notifier.value = true;
      // The box could not even be opened; keep trying to make
      // the fail-closed state durable instead of forgetting it.
      _persistAttempts = 0;
      unawaited(_tryPersist(true));
    }
  }

  static Future<void> set(bool value) async {
    if (value == notifier.value && !_persistFailed) return;
    _persistRetryTimer?.cancel();
    _persistRetryTimer = null;
    notifier.value = value;
    _persistAttempts = 0;
    await _tryPersist(value);
  }

  /// One persist attempt. On failure the in-memory choice stands
  /// (turning the opt-out ON must take effect immediately, never
  /// wait for disk) and a bounded scheduled retry keeps trying
  /// to make it durable; a newer [set] supersedes the retry.
  static Future<void> _tryPersist(bool value) {
    final run = _persistQueue.then((_) => _persistOnce(value));
    _persistQueue = run;
    return run;
  }

  static Future<void> _persistOnce(bool value) async {
    if (notifier.value != value) return; // superseded before it ran
    _persistAttempts++;
    try {
      final override = persistOverrideForTest;
      if (override != null) {
        await override(value);
      } else if (Hive.isBoxOpen(boxName)) {
        final typed = _openBoxOrNull();
        if (typed == null) {
          // Incompatible foreign box: the explicit choice
          // applies to this session only and is never written
          // into a box this switch does not own; it becomes
          // durable once the box is reopened compatibly.
          _persistFailed = false;
          _persistAttempts = 0;
          return;
        }
        await typed.put(value);
      } else {
        final box = await openBoxSafely(boxName);
        await box.put(_key, value);
      }
      if (notifier.value == value) {
        _persistFailed = false;
        _persistAttempts = 0;
      }
    } catch (_) {
      if (notifier.value != value) return; // superseded by a newer set
      _persistFailed = true;
      if (_persistAttempts >= _maxPersistAttempts) return;
      _persistRetryTimer?.cancel();
      _persistRetryTimer = Timer(
        persistRetryDelay * _persistAttempts,
        () {
          if (notifier.value == value) unawaited(_tryPersist(value));
        },
      );
    }
  }
}


class CrashlyticsService {
  CrashlyticsService({
    required CrashlyticsGate Function() gate,
    CrashlyticsBackend? backend,
    Duration closeRetryDelay = const Duration(seconds: 30),
  }) : _gate = gate,
       _backend = backend ?? FirebaseCrashlyticsBackend(),
       _closeRetryDelay = closeRetryDelay;

  final CrashlyticsGate Function() _gate;
  final CrashlyticsBackend _backend;
  final Duration _closeRetryDelay;

  final ValueNotifier<CrashlyticsStatus> status =
      ValueNotifier<CrashlyticsStatus>(CrashlyticsStatus.closed);

  /// Serializes every transition so an enable can never interleave
  /// with a close (the F2 queue pattern): a Kids/opt-out sync
  /// queued behind an in-flight enable runs after it and closes
  /// collection, and [record]/[note]/[setKey] re-read the live
  /// gate so recording stops the moment the gate closes, queue
  /// or not.
  Future<void> _queue = Future<void>.value();

  bool _enabled = false;
  bool _suspended = false;

  /// A protective close (disable + delete) has completed for the
  /// current closed stretch, so repeated closed syncs do not
  /// keep touching the SDK. Reset by any enable, unknown state,
  /// or identity-context change.
  bool _closedClean = false;

  /// The disable-only close for the identity-loading state has
  /// completed; reset once identity is known either way.
  bool _unknownDisabled = false;

  /// Scheduled retry of a failed disable+delete close, so a
  /// transient SDK failure does not leave unsent reports sitting
  /// until some unrelated sync happens to run. Bounded; a later
  /// sync/identity change also retries via [_closedClean].
  Timer? _closeRetryTimer;
  int _closeRetryAttempts = 0;
  static const int _maxCloseRetryAttempts = 5;

  /// True only while collection is enabled for a gate-open adult
  /// profile in the foreground.
  bool get enabled {
    try {
      return _enabled && !_suspended && _gate().open;
    } catch (_) {
      // A throwing gate closure closes the gate; reporting a
      // crash must never cause one.
      return false;
    }
  }

  /// Re-evaluates the gate. Call on every identity/profile/
  /// incognito/opt-out/auth change. Cheap and idempotent while
  /// the gate state is unchanged.
  Future<void> sync() => _enqueue(_sync);

  /// Lifecycle suspend: close collection so the SDK's persisted
  /// enabled flag cannot collect under whoever launches next.
  /// Disable-only — unsent reports survive for a gate-open
  /// resume; a gate-closed resume deletes them in [sync].
  Future<void> suspend() {
    _suspended = true;
    _enabled = false;
    return _enqueue(() async {
      final gate = _gate();
      if (!gate.supported) {
        status.value = CrashlyticsStatus.unsupported;
        return;
      }
      status.value = CrashlyticsStatus.closed;
      if (!gate.firebaseReady) return;
      await _disableOnly();
    });
  }

  /// Lifecycle resume: re-evaluate the whole gate.
  Future<void> resume() {
    _suspended = false;
    return sync();
  }

  /// Profile/account context changed (switch, logout landing,
  /// Kids-policy flip): whatever unsent reports exist belong to
  /// the previous context, so close + delete first, then
  /// re-evaluate for the new one. The first boot load does not
  /// call this, so a previous session's fatal report can still
  /// upload once the same adult gate opens.
  Future<void> identityContextChanged() => _enqueue(() async {
    _cancelCloseRetry();
    _enabled = false;
    _closedClean = false;
    _unknownDisabled = false;
    final gate = _gate();
    if (gate.supported && gate.firebaseReady) {
      await _closeAndDelete();
    }
    await _sync();
  });

  Future<void> _enqueue(Future<void> Function() op) {
    // Never throws: callers fire-and-forget this from listeners,
    // and a throwing gate closure must close the gate, not crash
    // a profile switch.
    final run = _queue.then((_) => op()).catchError((Object _) async {
      _enabled = false;
      _closedClean = false;
      _unknownDisabled = false;
      status.value = CrashlyticsStatus.closed;
      // A throwing gate closure must close the gate natively too:
      // a previous enable's persisted SDK flag would otherwise
      // keep collecting under a state we can no longer evaluate.
      // Best-effort — without a Firebase app / on an unsupported
      // platform this throws and is swallowed.
      try {
        await _backend.setCollectionEnabled(false);
      } catch (_) {}
    });
    _queue = run;
    return run;
  }

  Future<void> _sync() async {
    final gate = _gate();
    if (!gate.supported) {
      _enabled = false;
      status.value = CrashlyticsStatus.unsupported;
      return;
    }
    if (_suspended) {
      _enabled = false;
      status.value = CrashlyticsStatus.closed;
      if (gate.firebaseReady) await _disableOnly();
      return;
    }
    if (gate.open) {
      _cancelCloseRetry();
      _closedClean = false;
      _unknownDisabled = false;
      if (_enabled) {
        status.value = CrashlyticsStatus.active;
        return;
      }
      try {
        await _backend.setCollectionEnabled(true);
      } catch (_) {
        _enabled = false;
        status.value = CrashlyticsStatus.failed;
        return;
      }
      // The gate may have closed (or the app suspended) while the
      // enable was in flight. A stale enable must not outlive it:
      // close again, deleting unsent only for a definitively
      // closed state.
      final now = _gate();
      if (_suspended || !now.open) {
        _enabled = false;
        status.value = CrashlyticsStatus.closed;
        if (now.firebaseReady) {
          if (_definitivelyClosed(now)) {
            await _closeAndDelete();
          } else {
            await _disableOnly();
          }
        }
        return;
      }
      _enabled = true;
      status.value = CrashlyticsStatus.active;
      // Coarse profile kind only — collection being on already
      // proves a non-Kids profile, and no id ever leaves here.
      unawaited(
        _backend
            .setCustomKey('profile_kind', 'adult')
            .catchError((Object _) {}),
      );
      return;
    }
    _enabled = false;
    status.value = CrashlyticsStatus.closed;
    if (!gate.firebaseReady) {
      // Cannot touch the SDK without a Firebase app. If a later
      // retry initializes it, the ready listener re-syncs and the
      // protective close runs then.
      _closedClean = false;
      _unknownDisabled = false;
      return;
    }
    if (_definitivelyClosed(gate)) {
      _unknownDisabled = false;
      if (!_closedClean) await _closeAndDelete();
    } else if (!_unknownDisabled) {
      // Identity still loading: counter a persisted enabled flag
      // from a previous session, but keep unsent reports until
      // the gate proves who is signed in.
      await _disableOnly();
      _unknownDisabled = true;
    }
  }

  /// Closed for a known reason (guest/Kids/incognito/opt-out/
  /// debug), as opposed to identity not having loaded yet.
  bool _definitivelyClosed(CrashlyticsGate gate) =>
      gate.debugBuild ||
      (gate.identityLoaded &&
          (!gate.signedInHealthy ||
              gate.isKids ||
              gate.incognito ||
              gate.optedOut)) ||
      // Opt-out and incognito are device-wide facts that need no
      // identity to be definitive.
      gate.optedOut ||
      gate.incognito;

  Future<void> _disableOnly() async {
    try {
      await _backend.setCollectionEnabled(false);
    } catch (_) {
      _unknownDisabled = false;
    }
  }

  /// Disable, then delete unsent reports. Best-effort per step:
  /// a failed delete still leaves collection off, clearing
  /// [_closedClean] makes the next sync retry the pair, and a
  /// bounded scheduled retry runs even if no sync comes.
  Future<void> _closeAndDelete() async {
    var ok = true;
    try {
      await _backend.setCollectionEnabled(false);
    } catch (_) {
      ok = false;
    }
    try {
      await _backend.deleteUnsentReports();
    } catch (_) {
      ok = false;
    }
    _closedClean = ok;
    if (ok) {
      _cancelCloseRetry();
    } else {
      _scheduleCloseRetry();
    }
  }

  void _cancelCloseRetry() {
    _closeRetryTimer?.cancel();
    _closeRetryTimer = null;
    _closeRetryAttempts = 0;
  }

  void _scheduleCloseRetry() {
    if (_closeRetryAttempts >= _maxCloseRetryAttempts) return;
    _closeRetryTimer?.cancel();
    _closeRetryTimer = Timer(_closeRetryDelay, () {
      _closeRetryAttempts++;
      unawaited(
        _enqueue(() async {
          if (_closedClean) return;
          final gate = _gate();
          // Only retry while the state is still definitively
          // closed: if the gate opened meanwhile, the unsent
          // reports belong to the live adult session and must
          // not be deleted under it. An identity-loading state
          // defers to the sync that resolves it.
          if (!gate.supported || !gate.firebaseReady) return;
          if (gate.open || !_definitivelyClosed(gate)) return;
          await _closeAndDelete();
        }),
      );
    });
  }

  /// Records [error] if collection is live for a gate-open adult
  /// profile right now; otherwise drops it. Only the error's
  /// runtime type and the stack trace are sent — never the
  /// message. Exception strings routinely embed unquoted
  /// titles, numeric ids, source names, UUIDs, bare domains, and
  /// slugs, and no sanitizer can reliably tell those from prose,
  /// so the free text simply never leaves the device.
  void record(Object error, StackTrace? stack, {bool fatal = false}) {
    if (!enabled) return;
    try {
      unawaited(
        _backend
            .recordError('${error.runtimeType}', stack, fatal: fatal)
            .catchError((Object _) {}),
      );
    } catch (_) {
      /* reporting a crash must never cause one */
    }
  }

  /// A breadcrumb, only if it matches the static allowlist
  /// shapes the observability module emits (mode/ecosystem/boot-stage/
  /// route transitions and bloc type names). Anything else —
  /// free text, titles, queries — is dropped, never sent.
  void note(String message) {
    if (!enabled) return;
    if (message.startsWith('route=')) {
      // Exact stamped names only: a slug shaped like a route
      // (`route=/one-piece-episode-1000`) is a title, not a route.
      if (!_routeNames.contains(message.substring('route='.length))) return;
    } else if (!_breadcrumbPattern.hasMatch(message)) {
      return;
    }
    try {
      unawaited(_backend.log(message).catchError((Object _) {}));
    } catch (_) {
      /* best effort */
    }
  }

  /// A custom key, only from the static allowlist with an
  /// allowlisted value shape. No account, profile id, title,
  /// query, or URL can pass this, whatever a call site passes.
  void setKey(String key, Object value) {
    if (!enabled) return;
    if (key == 'route') {
      // Same exact set as the route breadcrumb (see [_routeNames]).
      final text = value.toString();
      if (!_routeNames.contains(text)) return;
      try {
        unawaited(_backend.setCustomKey(key, text).catchError((Object _) {}));
      } catch (_) {
        /* best effort */
      }
      return;
    }
    final pattern = _keyPatterns[key];
    if (pattern == null) return;
    final text = value.toString();
    if (!pattern.hasMatch(text)) return;
    try {
      unawaited(_backend.setCustomKey(key, text).catchError((Object _) {}));
    } catch (_) {
      /* best effort */
    }
  }

  static final RegExp _breadcrumbPattern = RegExp(
    r'^(mode=(anime|manga|novel)'
    r'|ecosystem=(CS|Ani|Mihon|LNReader|Mangayomi|Shosetsu|Kotatsu|Stremio|own)'
    r'|boot_stage=(firebase|appleTv|offlineProbe|mediaKit|hiveSplashBox|supabase):(running|completed|failed)'
    r'|bloc_(event|change|error)=[A-Za-z0-9_]+(:[A-Za-z0-9_]+(>[A-Za-z0-9_]+)?)?)$',
  );

  static final Map<String, RegExp> _keyPatterns = {
    'mode': RegExp(r'^(anime|manga|novel)$'),
    'ecosystem': RegExp(
      r'^(CS|Ani|Mihon|LNReader|Mangayomi|Shosetsu|Kotatsu|Stremio|own)$',
    ),
    'boot_stage': RegExp(
      r'^(firebase|appleTv|offlineProbe|mediaKit|hiveSplashBox|supabase)$',
    ),
    'profile_kind': RegExp(r'^adult$'),
  };

  /// The exact 63 stamped route names observability may emit,
  /// duplicated from `Observability._routeNames` (importing it
  /// here would cycle: observability imports this module). A
  /// shape-only pattern would accept title slugs, so route
  /// breadcrumbs and the route key check membership in this set
  /// and nothing else. Drift between the two copies is locked
  /// by a sweep test comparing both sets.
  static const Set<String> _routeNames = {
    '/detail',
    '/detail-plain',
    '/player',
    '/local-video',
    '/search',
    '/see-all',
    '/see-all-tv',
    '/settings',
    '/settings-plain',
    '/settings-leaf',
    '/profile-picker',
    '/pair-tv',
    '/send-trackers',
    '/companion',
    '/person',
    '/login',
    '/login-tv',
    '/signup',
    '/signup-tv',
    '/tv-pair',
    '/backup',
    '/schedule',
    '/browse-sources',
    '/browse-sources-tv',
    '/browse-source',
    '/browse-source-tv',
    '/genres-tv',
    '/my-list',
    '/history',
    '/series',
    '/arrange-tabs',
    '/streaming-services',
    '/streaming-services-tv',
    '/subscriptions',
    '/downloads',
    '/download-location',
    '/downloaded-chapters',
    '/downloaded-show',
    '/reader',
    '/title-search',
    '/mangayomi-source-prefs',
    '/drm-player',
    '/tv-player',
    '/trailer',
    '/onboarding',
    '/host-choosing',
    '/viewer-profiles',
    '/profile-editor',
    '/tv-sources',
    '/meta-filters',
    '/tv-screensaver',
    '/party-player',
    '/manage-source',
    '/hutatsu-sources',
    '/cloudstream-sources',
    '/aniyomi-sources',
    '/mangayomi-sources',
    '/stremio-sources',
    '/mihon-sources',
    '/lnreader-sources',
    '/source-settings',
    '/source-prefs',
    '/providers-hub',
  };
}

/// The facade the boot error handlers and observability call.
/// It delegates to the gate-owning [CrashlyticsService] the
/// injector attaches; before that (early boot) and whenever the
/// gate is closed, every call is a no-op and the SDK is untouched.
class CrashReports {
  CrashReports._();

  static CrashlyticsService? _service;

  static void attach(CrashlyticsService service) => _service = service;

  @visibleForTesting
  static void detachForTest() => _service = null;

  /// True only while collection is live for a gate-open adult
  /// profile. Read by tests and by anything that wants to avoid
  /// building a report nobody will send.
  static bool get enabled => _service?.enabled ?? false;

  static void record(Object error, StackTrace? stack, {bool fatal = false}) =>
      _service?.record(error, stack, fatal: fatal);

  static void note(String message) => _service?.note(message);

  static void setKey(String key, Object value) =>
      _service?.setKey(key, value);
  /// Support-page consent (D12): explicit opt-in only. Maps onto
  /// the device-wide opt-out so profile switches cannot walk
  /// around it; collection still needs the service gate open.
  static bool get consented => !CrashlyticsOptOut.optedOut;

  static Future<void> applyConsent(bool consented) async {
    await CrashlyticsOptOut.set(!consented);
    await _service?.sync();
  }

  static Future<void> disable() => applyConsent(false);
}

