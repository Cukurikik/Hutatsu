import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../announce/announcement.dart';
import '../di/injector.dart';
import '../hive/safe_box.dart';
import '../logging/error_reporting.dart';
import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';
import 'notification_router.dart';
import 'notification_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Firebase Cloud Messaging, fail-closed (Firebase F4).
///
/// Broadcast push is a one-way channel from the Firebase Console
/// to every subscribed device (topic `all`, no per-device token
/// bookkeeping, no server). It may only run for a loaded identity
/// that is signed in and healthy (no reconnect needed), on a
/// non-Kids profile, with incognito off and no device-wide
/// opt-out — the same gate as Analytics (F2), Remote Config (F3),
/// and Crashlytics (F1). Guest, unknown, Kids, incognito, and
/// opted-out states never request permission, never subscribe,
/// and never record or display a message.
///
/// Native auto-init defaults OFF (AndroidManifest
/// `firebase_messaging_auto_init_enabled=false`, iOS/tvOS
/// Info.plist `FirebaseMessagingAutoInitEnabled=false`), so a
/// fresh install creates no FCM token before Dart evaluates the
/// gate. The one SDK contact a closed state may make is
/// protective: unsubscribing from the topic a previous adult
/// session (or a pre-F4 build, which subscribed every device)
/// left behind, turning foreground presentation and auto-init
/// off, and — for a definitively closed state — deleting the
/// token and consuming any tap-to-launch message so it is
/// dropped instead of recorded later under another profile.
/// While identity is still loading the close is unsubscribe-only:
/// the token and a tap-to-launch message survive until the gate
/// can prove who is signed in, and a resolution to guest/Kids
/// deletes/drops them then.
///
/// Incoming payloads are validated against an allowlist before
/// anything is shown or stored: title/body (sanitized, capped),
/// an https image, and a `route` data field that must name one
/// of [pushRouteAllowlist]. Free-form URLs (`url`/`link` data,
/// which pre-F4 builds stored as a tappable action) are dropped,
/// never stored and never opened. Firebase is not auth here
/// (Supabase is), and there is no Firestore/Storage involvement.

/// Set by boot once `Firebase.initializeApp()` has succeeded.
/// Until then the gate is closed: touching
/// `FirebaseMessaging.instance` without an app throws, and a
/// build without Firebase config must simply not push.
final ValueNotifier<bool> pushFirebaseReady = ValueNotifier<bool>(false);

/// Whether this platform can run push at all. The plugin
/// supports Android and iOS here; tvOS has a messaging plugin
/// registrant but no user-notification surface (and no
/// `GoogleService-Info.plist`), and this repo ships no
/// desktop/web target, so those are honestly unsupported and
/// never touch the SDK.
bool get pushPlatformSupported =>
    !kIsWeb && PlatformInfo.system().isMobile && !isAppleTv;

/// The broadcast topic every gate-open device subscribes to.
/// Sending to this topic from Firebase Console → Messaging
/// reaches gate-open devices; there is no per-device targeting.
const String pushBroadcastTopic = 'all';

/// The only routes a push payload may ask to open, by exact
/// name. Every entry resolves in the route table with no
/// arguments, so a payload can never smuggle a destination that
/// needs (or could be fed) caller data. Anything else — a free
/// URL, a detail/player route, a title slug — is dropped.
const Set<String> pushRouteAllowlist = {
  '/search',
  '/settings',
  '/my-list',
  '/history',
  '/subscriptions',
  '/downloads',
  '/schedule',
  '/browse-sources',
};

/// One snapshot of every input the gate reads. The injector
/// builds this live from auth/profile/incognito/opt-out state;
/// tests build it directly.
class PushGate {
  const PushGate({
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

  /// Whether this state may turn the device-wide opt-out back
  /// off. Turning the opt-out ON is always allowed; undoing it
  /// needs a loaded, signed-in, non-Kids profile, so a Kids or
  /// guest session can never re-enable notifications an adult
  /// turned off (the F2 rule). Incognito may undo it; push
  /// itself stays blocked while incognito is on.
  bool get canUndoOptOut => identityLoaded && signedInHealthy && !isKids;
}

enum PushStatus {
  /// No push surface on this platform (tvOS/desktop/web).
  unsupported,

  /// Gate closed: guest/unknown/Kids/incognito/opt-out, or
  /// Firebase not ready. Nothing is subscribed or displayed.
  closed,

  /// Subscribed to the broadcast topic for this profile.
  active,

  /// The gate is open but the OS notification permission is
  /// denied, so nothing is subscribed or displayed. Re-checked
  /// on resume in case the user grants it in system settings.
  permissionDenied,

  /// The last gate-open start failed (SDK/APNs error). A later
  /// sync retries after a backoff; nothing is subscribed
  /// meanwhile.
  failed,
}

/// A payload that passed [validatePushMessage]: allowlisted
/// fields only, sanitized and capped. This — never the raw
/// [RemoteMessage] — is what gets displayed or stored, so no
/// sender id, token, free URL, or arbitrary data key can ride
/// along into the notifications list.
class ValidatedPushMessage {
  const ValidatedPushMessage({
    required this.id,
    required this.title,
    required this.body,
    this.imageUrl,
    this.route,
    this.sentTime,
  });

  /// Sanitized message id (or a content hash when the sender's
  /// id is missing or malformed), used to record idempotently.
  final String id;
  final String title;
  final String body;

  /// https image URL, or null. Plain http, credentialed, and
  /// hostless URLs are dropped.
  final String? imageUrl;

  /// Allowlisted route name from the `route` data field, or
  /// null. Acted on only when the user taps the notification.
  final String? route;
  final DateTime? sentTime;
}

final RegExp _messageIdPattern = RegExp(r'^[A-Za-z0-9._:\-]{1,128}$');
final RegExp _controlChars = RegExp(r'[\u0000-\u001F\u007F]');

String _sanitizeText(String? raw, int cap) {
  if (raw == null) return '';
  final cleaned = raw.replaceAll(_controlChars, ' ').trim();
  // Cap by rune, not UTF-16 unit, so an emoji at the boundary
  // is dropped whole instead of split into a lone surrogate.
  return cleaned.runes.length <= cap
      ? cleaned
      : String.fromCharCodes(cleaned.runes.take(cap)).trim();
}

String? _validateImageUrl(String? raw) {
  if (raw == null || raw.isEmpty || raw.length > 2048) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return raw;
}

/// Validate one incoming message against the allowlist.
/// Returns null for anything that must not be shown or stored:
/// data-only messages (no notification payload), empty
/// title+body, and payloads whose only content was dropped
/// fields. Unknown data keys are ignored, never carried.
ValidatedPushMessage? validatePushMessage(RemoteMessage message) {
  final notification = message.notification;
  if (notification == null) return null;
  final title = _sanitizeText(notification.title, 120);
  final body = _sanitizeText(notification.body, 1000);
  if (title.isEmpty && body.isEmpty) return null;
  final rawRoute = message.data['route'];
  final route = rawRoute is String && pushRouteAllowlist.contains(rawRoute)
      ? rawRoute
      : null;
  final rawId = message.messageId;
  final id = rawId != null && _messageIdPattern.hasMatch(rawId)
      ? rawId
      : 'h${(title + body).hashCode & 0x7fffffff}';
  var sentTime = message.sentTime;
  if (sentTime != null &&
      sentTime.isAfter(DateTime.now().add(const Duration(days: 1)))) {
    sentTime = null;
  }
  return ValidatedPushMessage(
    id: id,
    title: title.isEmpty ? 'Hutatsu' : title,
    body: body,
    imageUrl: _validateImageUrl(
      notification.android?.imageUrl ?? notification.apple?.imageUrl,
    ),
    route: route,
    sentTime: sentTime,
  );
}

/// Background/terminated data-message handler, registered with
/// the plugin only once the gate has opened at least once.
///
/// Fail-closed by construction: a background isolate has no
/// loaded identity, profile, or incognito state to evaluate,
/// and writing the Hive notifications box from here would race
/// the main isolate that holds it open. So nothing is recorded,
/// displayed, or stored — not even a generic placeholder, and
/// never the payload's title, body, URL, or data. A notification
/// payload is drawn by the system tray before Dart runs (that
/// part is outside Dart's control, which is why the gate
/// unsubscribes closed states); a data-only message is simply
/// dropped here.
@pragma('vm:entry-point')
Future<void> hutatsuPushBackgroundHandler(RemoteMessage message) async {
  // Deliberately empty: see the doc comment above.
}

/// The SDK seam. Only the production implementation below
/// touches Firebase; tests substitute a recording fake and
/// prove the gate never subscribes or asks permission while
/// closed. The seam deliberately has no token getter: the
/// design is topic-only and the token never leaves the SDK.
abstract interface class PushBackend {
  /// Ask for the OS notification permission. True when
  /// authorized (or provisional on Apple platforms).
  Future<bool> requestPermission();

  /// Whether the OS permission is currently granted, without
  /// prompting (resume re-check after a denial).
  Future<bool> hasPermission();

  Future<void> setAutoInitEnabled(bool enabled);

  /// Apple foreground presentation (alert/badge/sound). A no-op
  /// off iPhone/iPad in the production implementation.
  Future<void> setForegroundPresentation(bool enabled);

  Future<void> subscribeToTopic(String topic);
  Future<void> unsubscribeFromTopic(String topic);

  /// Invalidate the FCM token so a definitively closed state
  /// leaves no live registration behind.
  Future<void> deleteToken();

  void registerBackgroundHandler();

  Stream<RemoteMessage> get onMessage;
  Stream<RemoteMessage> get onMessageOpenedApp;
  Future<RemoteMessage?> getInitialMessage();
}

class FirebasePushBackend implements PushBackend {
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  bool _authorized(NotificationSettings settings) =>
      settings.authorizationStatus == AuthorizationStatus.authorized ||
      settings.authorizationStatus == AuthorizationStatus.provisional;

  @override
  Future<bool> requestPermission() async =>
      _authorized(await _messaging.requestPermission());

  @override
  Future<bool> hasPermission() async =>
      _authorized(await _messaging.getNotificationSettings());

  @override
  Future<void> setAutoInitEnabled(bool enabled) =>
      _messaging.setAutoInitEnabled(enabled);

  @override
  Future<void> setForegroundPresentation(bool enabled) async {
    // iOS keeps foreground pushes silent unless told otherwise.
    // Letting the system draw them is why
    // NotificationService.showMessage stays Android-only —
    // otherwise every broadcast would appear twice. Turning it
    // off on gate close stops a leftover subscription from
    // presenting under Kids/guest/incognito.
    if (!PlatformInfo.system().isIos || isAppleTv) return;
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: enabled,
      badge: enabled,
      sound: enabled,
    );
  }

  @override
  Future<void> subscribeToTopic(String topic) =>
      _messaging.subscribeToTopic(topic);

  @override
  Future<void> unsubscribeFromTopic(String topic) =>
      _messaging.unsubscribeFromTopic(topic);

  @override
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  void registerBackgroundHandler() {
    FirebaseMessaging.onBackgroundMessage(hutatsuPushBackgroundHandler);
  }

  @override
  Stream<RemoteMessage> get onMessage => FirebaseMessaging.onMessage;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp;

  @override
  Future<RemoteMessage?> getInitialMessage() =>
      _messaging.getInitialMessage();
}

/// Device-wide opt-out, persisted in the same box as incognito.
/// Device-wide on purpose: switching profile or account cannot
/// walk around an opt-out an adult set on this device. Separate
/// from the Analytics, Remote Config, and Crashlytics opt-outs.
/// This switch controls only FCM broadcast notifications, not
/// local episode alerts.
abstract final class PushOptOut {
  static const String boxName = 'privacy_prefs';
  static const String _key = 'push_notifications_opt_out';

  /// Starts opted out: until [init] has read the stored choice,
  /// the honest answer is "do not subscribe".
  static final ValueNotifier<bool> notifier = ValueNotifier<bool>(true);

  static bool get optedOut => notifier.value;

  /// A persist that failed and is being retried on a timer.
  /// While this is set the in-memory [notifier] is the honest
  /// session state, but it is not yet durable — so [set] with
  /// the same value retries instead of early-returning, and the
  /// retry keeps running (bounded) until the choice lands on
  /// disk. (The F1 pattern.)
  static bool _persistFailed = false;
  static int _persistAttempts = 0;
  static Timer? _persistRetryTimer;

  /// Serializes persist attempts so a slow older write can
  /// never land after a newer choice and leave disk disagreeing
  /// with the in-memory state.
  static Future<void> _persistQueue = Future<void>.value();

  static const int _maxPersistAttempts = 6;

  @visibleForTesting
  static Duration persistRetryDelay = const Duration(seconds: 5);

  /// Test seam: replaces the Hive write so a failing persist
  /// can be simulated without corrupting a real box.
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

  static Future<void> init() async {
    try {
      final box = Hive.isBoxOpen(boxName)
          ? Hive.box(boxName)
          : await openBoxSafely(boxName);
      if (quarantinedBoxes.contains(boxName)) {
        // The box file was unreadable this launch and reopened
        // empty, so a stored opt-out may have been lost with it.
        // Corruption must never silently re-enable push: fail
        // closed and persist the opt-out into the fresh box
        // (retried on failure) so the next launch reads it back.
        notifier.value = true;
        _persistAttempts = 0;
        await _tryPersist(true);
        return;
      }
      final stored = box.get(_key);
      // Fail closed: only an explicit stored `false` (or
      // nothing stored yet) means "not opted out". A
      // wrong-typed value is corruption, and corruption must
      // not re-enable push.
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
      } else {
        final box = Hive.isBoxOpen(boxName)
            ? Hive.box(boxName)
            : await openBoxSafely(boxName);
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

class PushService {
  PushService({
    required PushGate Function() gate,
    PushBackend? backend,
    void Function(ValidatedPushMessage message)? recorder,
    void Function(ValidatedPushMessage message)? foregroundShower,
    void Function(String route)? routeOpener,
    DateTime Function()? now,
    Duration closeRetryDelay = const Duration(seconds: 30),
  }) : _gate = gate,
       _backend = backend ?? FirebasePushBackend(),
       _recorder = recorder ?? _recordToAnnouncementStore,
       _foregroundShower = foregroundShower ?? _showForeground,
       _routeOpener = routeOpener ?? openPushRoute,
       _now = now ?? DateTime.now,
       _closeRetryDelay = closeRetryDelay;

  /// How long a failed gate-open start backs off before a
  /// plain sync retries it. Resume always retries: it is the
  /// user coming back, possibly after fixing APNs/permission
  /// in system settings.
  static const Duration failureRetryInterval = Duration(minutes: 5);

  final PushGate Function() _gate;
  final PushBackend _backend;
  final void Function(ValidatedPushMessage message) _recorder;
  final void Function(ValidatedPushMessage message) _foregroundShower;
  final void Function(String route) _routeOpener;
  final DateTime Function() _now;
  final Duration _closeRetryDelay;

  final ValueNotifier<PushStatus> status = ValueNotifier<PushStatus>(
    PushStatus.closed,
  );

  Object? _lastError;

  /// The failure behind [PushStatus.failed], for diagnostics.
  Object? get lastError => _lastError;

  /// Serializes every transition so a subscribe can never
  /// interleave with a close (the F1/F2 queue pattern): a
  /// Kids/opt-out sync queued behind an in-flight subscribe
  /// runs after it and unsubscribes, and the message handlers
  /// re-read the live gate so recording/display stops the
  /// moment the gate closes, queue or not.
  Future<void> _queue = Future<void>.value();

  bool _subscribed = false;
  bool _permissionDenied = false;
  bool _listenersAttached = false;
  bool _warnedNoFirebase = false;
  DateTime? _lastFailureAt;

  /// A protective definitive close has completed for the
  /// current closed stretch, so repeated closed syncs do not
  /// keep touching the SDK. Reset by any open, unknown state,
  /// or identity-context change.
  bool _closedClean = false;

  /// The unsubscribe-only close for the identity-loading state
  /// has completed; reset once identity is known either way.
  bool _unknownClosed = false;

  /// Scheduled retry of a failed definitive close, so a
  /// transient SDK failure does not leave a live subscription
  /// under Kids/guest until some unrelated sync happens to
  /// run. Bounded; a later sync also retries via [_closedClean].
  Timer? _closeRetryTimer;
  int _closeRetryAttempts = 0;
  static const int _maxCloseRetryAttempts = 5;

  /// True only while subscribed for a gate-open adult profile
  /// right now.
  bool get subscribed {
    try {
      return _subscribed && _gate().open;
    } catch (_) {
      return false;
    }
  }

  /// Re-evaluates the gate. Call on every identity/profile/
  /// incognito/opt-out/auth change. Never throws and never
  /// gates boot: callers fire-and-forget this from listeners.
  Future<void> sync() => _enqueue(() => _sync(recheckPermission: false));

  /// Lifecycle resume: re-evaluate the whole gate, re-check a
  /// denied OS permission without prompting, and retry a
  /// failed start without waiting out the backoff.
  Future<void> resume() => _enqueue(() => _sync(recheckPermission: true));

  /// Profile/account context changed (switch, logout landing,
  /// Kids-policy flip): whatever subscription exists belongs
  /// to the previous context, so close definitively first
  /// (unsubscribe + delete token + drop any tap-to-launch
  /// message), then re-evaluate for the new one. The first
  /// boot load does not call this, so a tap-to-launch message
  /// can still be recorded once the same adult gate opens.
  Future<void> identityContextChanged() => _enqueue(() async {
    _cancelCloseRetry();
    _subscribed = false;
    _permissionDenied = false;
    _closedClean = false;
    _unknownClosed = false;
    final gate = _gate();
    if (gate.supported && gate.firebaseReady) {
      await _closeProtective(definitive: true);
    }
    await _sync(recheckPermission: false);
  });

  Future<void> _enqueue(Future<void> Function() op) {
    // Never throws: a throwing gate closure must close the
    // gate, not crash a profile switch or escape to the zone
    // from a fire-and-forget listener.
    final run = _queue.then((_) => op()).catchError((Object e) async {
      _lastError = e;
      _subscribed = false;
      _closedClean = false;
      _unknownClosed = false;
      status.value = PushStatus.closed;
      // A throwing gate closure must close natively too: a
      // previous subscribe would otherwise keep delivering
      // under a state we can no longer evaluate. Best-effort —
      // without a Firebase app / on an unsupported platform
      // this throws and is swallowed.
      try {
        await _backend.unsubscribeFromTopic(pushBroadcastTopic);
      } catch (_) {}
      try {
        await _backend.setAutoInitEnabled(false);
      } catch (_) {}
    });
    _queue = run;
    return run;
  }

  Future<void> _sync({required bool recheckPermission}) async {
    final gate = _gate();
    if (!gate.supported) {
      _subscribed = false;
      status.value = PushStatus.unsupported;
      return;
    }
    if (!gate.firebaseReady) {
      // Cannot touch the SDK without a Firebase app. If a
      // later retry initializes it, the ready listener
      // re-syncs and the protective close (or subscribe) runs
      // then. Warn once per stretch only when push would
      // otherwise run, so a no-config build is honest in the
      // log without spamming every sync.
      _subscribed = false;
      _closedClean = false;
      _unknownClosed = false;
      status.value = PushStatus.closed;
      if (!_warnedNoFirebase &&
          gate.identityLoaded &&
          gate.signedInHealthy &&
          !gate.isKids &&
          !gate.incognito &&
          !gate.optedOut) {
        _warnedNoFirebase = true;
        ErrorReporting.warning(
          'Firebase not initialized (missing google-services.json / '
          'GoogleService-Info.plist, or unregistered flavor package); '
          'push unavailable until Firebase is ready',
          context: 'push',
        );
      }
      return;
    }
    _warnedNoFirebase = false;
    if (gate.open) {
      await _syncOpen(recheckPermission: recheckPermission);
      return;
    }
    _subscribed = false;
    _permissionDenied = false;
    status.value = PushStatus.closed;
    if (_definitivelyClosed(gate)) {
      _unknownClosed = false;
      if (!_closedClean) await _closeProtective(definitive: true);
    } else if (!_unknownClosed) {
      // Identity still loading: counter a subscription a
      // previous session left behind, but keep the token and
      // any tap-to-launch message until the gate proves who
      // is signed in.
      _unknownClosed = await _closeProtective(definitive: false);
    }
  }

  Future<void> _syncOpen({required bool recheckPermission}) async {
    _cancelCloseRetry();
    _closedClean = false;
    _unknownClosed = false;
    if (_subscribed) {
      if (recheckPermission) {
        // The user may have revoked the OS permission in
        // system settings while backgrounded. A revoked
        // permission closes definitively; a check that itself
        // fails keeps the live subscription (the gate is still
        // open) and the next resume re-checks.
        bool? granted;
        try {
          granted = await _backend.hasPermission();
        } catch (_) {
          granted = null;
        }
        if (granted == false) {
          _subscribed = false;
          _permissionDenied = true;
          await _closeProtective(definitive: true);
          status.value = _gate().open
              ? PushStatus.permissionDenied
              : PushStatus.closed;
          return;
        }
      }
      status.value = PushStatus.active;
      return;
    }
    if (_permissionDenied && !recheckPermission) {
      // Do not re-prompt on every auth/profile emission; the
      // denial is re-checked (without prompting) on resume,
      // and a gate close resets it so a later open may ask
      // again where the OS allows.
      status.value = PushStatus.permissionDenied;
      return;
    }
    final lastFailure = _lastFailureAt;
    if (!recheckPermission &&
        lastFailure != null &&
        _now().difference(lastFailure) < failureRetryInterval) {
      status.value = PushStatus.failed;
      return;
    }
    try {
      await _backend.setAutoInitEnabled(true);
      if (!await _stillOpenOrClose()) return;
      // After a denial, resume only re-checks; it never
      // re-prompts. A first open asks.
      final permitted = _permissionDenied
          ? await _backend.hasPermission()
          : await _backend.requestPermission();
      if (!permitted) {
        _permissionDenied = true;
        // A subscription from a previous session may still be
        // live; a denied permission closes it definitively.
        await _closeProtective(definitive: true);
        status.value = _gate().open
            ? PushStatus.permissionDenied
            : PushStatus.closed;
        return;
      }
      _permissionDenied = false;
      if (!await _stillOpenOrClose()) return;
      _attachListeners();
      await _backend.setForegroundPresentation(true);
      if (!await _stillOpenOrClose()) return;
      // Subscribing needs a token, and on iOS a token needs
      // APNs configured for the Firebase project. Without it
      // this throws and lands in the failed state below —
      // recorded and retryable, never an uncaught zone error
      // and never a half-open gate.
      await _backend.subscribeToTopic(pushBroadcastTopic);
      if (!await _stillOpenOrClose()) return;
      _subscribed = true;
      _lastFailureAt = null;
      _lastError = null;
      status.value = PushStatus.active;
      // A tap-to-launch read failure must not fail the whole
      // start: the subscription is live, and the message (if
      // any) is still consumed by the next definitive close or
      // re-open. Swallow it here instead of landing in the
      // failed state with a live subscription.
      try {
        final initial = await _backend.getInitialMessage();
        if (initial != null) _handleOpened(initial);
      } catch (_) {}
    } catch (e, st) {
      _subscribed = false;
      _lastFailureAt = _now();
      _lastError = e;
      status.value = _gate().open ? PushStatus.failed : PushStatus.closed;
      ErrorReporting.logError(e, st, context: 'push');
    }
  }

  /// After each awaited SDK step of an open transition, the
  /// gate may have closed (Kids switch, opt-out, incognito)
  /// while the step was in flight. A stale open must not
  /// outlive it: close again, definitively or
  /// unsubscribe-only, matching the state that replaced it.
  Future<bool> _stillOpenOrClose() async {
    final now = _gate();
    if (now.open) return true;
    _subscribed = false;
    status.value = PushStatus.closed;
    if (now.supported && now.firebaseReady) {
      if (_definitivelyClosed(now)) {
        _unknownClosed = false;
        await _closeProtective(definitive: true);
      } else {
        _unknownClosed = await _closeProtective(definitive: false);
      }
    }
    return false;
  }

  /// Closed for a known reason (guest/Kids/incognito/opt-out),
  /// as opposed to identity not having loaded yet.
  bool _definitivelyClosed(PushGate gate) =>
      (gate.identityLoaded &&
          (!gate.signedInHealthy ||
              gate.isKids ||
              gate.incognito ||
              gate.optedOut)) ||
      // Opt-out and incognito are device-wide facts that need
      // no identity to be definitive.
      gate.optedOut ||
      gate.incognito;

  /// Protective close, best-effort per step. Definitive:
  /// unsubscribe, foreground presentation off, auto-init off,
  /// delete the token, and consume any tap-to-launch message
  /// so it is dropped rather than recorded under whoever
  /// signs in next. Unknown-identity: unsubscribe,
  /// presentation off, auto-init off only. Returns whether
  /// every step succeeded; a failed definitive close clears
  /// [_closedClean] (next sync retries) and schedules a
  /// bounded retry of its own.
  Future<bool> _closeProtective({required bool definitive}) async {
    var ok = true;
    Future<void> step(Future<void> Function() run) async {
      try {
        await run();
      } catch (e) {
        ok = false;
        _lastError = e;
      }
    }

    await step(() => _backend.unsubscribeFromTopic(pushBroadcastTopic));
    await step(() => _backend.setForegroundPresentation(false));
    await step(() => _backend.setAutoInitEnabled(false));
    if (definitive) {
      await step(() => _backend.deleteToken());
      await step(() async {
        await _backend.getInitialMessage();
      });
      _closedClean = ok;
      if (ok) {
        _cancelCloseRetry();
      } else {
        _scheduleCloseRetry();
      }
    }
    return ok;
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
          // closed: if the gate opened meanwhile, the
          // subscription belongs to the live adult session and
          // must not be torn down under it. An
          // identity-loading state defers to the sync that
          // resolves it.
          if (!gate.supported || !gate.firebaseReady) return;
          if (gate.open || !_definitivelyClosed(gate)) return;
          await _closeProtective(definitive: true);
        }),
      );
    });
  }

  /// Attached once, on the first gate-open start: a retry or
  /// re-open must not stack a second listener and
  /// double-record every message. The handlers themselves
  /// re-check the live gate, so a listener attached under an
  /// adult profile drops everything the moment the gate
  /// closes. The background handler is registered at the same
  /// moment — before any gate-open, data messages are simply
  /// not delivered to Dart, which is the fail-closed default.
  void _attachListeners() {
    if (_listenersAttached) return;
    _listenersAttached = true;
    _backend.registerBackgroundHandler();
    _backend.onMessage.listen(
      _handleForeground,
      onError: (Object _) {},
    );
    _backend.onMessageOpenedApp.listen(
      _handleOpened,
      onError: (Object _) {},
    );
  }

  bool _mayHandle() {
    try {
      return _subscribed && _gate().open;
    } catch (_) {
      return false;
    }
  }

  void _handleForeground(RemoteMessage message) {
    if (!_mayHandle()) return;
    final validated = validatePushMessage(message);
    if (validated == null) return;
    // Foreground: FCM stays silent up front, so redraw it
    // (Android; iOS presents via the system options set on
    // gate open) and record it in the notifications list.
    _foregroundShower(validated);
    _recorder(validated);
  }

  void _handleOpened(RemoteMessage message) {
    if (!_mayHandle()) return;
    final validated = validatePushMessage(message);
    if (validated == null) return;
    _recorder(validated);
    final route = validated.route;
    if (route != null) _routeOpener(route);
  }

  /// Persist a validated message to the in-app Notifications
  /// list. Idempotent (keyed by message id) so recording the
  /// same message twice is a no-op. No action URL is stored:
  /// free-form links from a payload are dropped by validation.
  static void _recordToAnnouncementStore(ValidatedPushMessage message) {
    try {
      if (!sl.isRegistered<AnnouncementStore>()) return;
      final store = sl<AnnouncementStore>();
      final id = EntityId('push_${message.id}');
      if (store.has(id)) return;
      unawaited(
        store
            .saveNew(
              Announcement(
                id: id,
                title: message.title,
                body: message.body,
                date: _today(message.sentTime),
                imageUrl: ImageUrl.fromNullable(message.imageUrl),
              ),
              message.sentTime?.millisecondsSinceEpoch ??
                  DateTime.now().millisecondsSinceEpoch,
            )
            .catchError((Object _) {}),
      );
    } catch (_) {}
  }

  static void _showForeground(ValidatedPushMessage message) {
    unawaited(
      NotificationService.instance
          .showMessage(
            id: EntityNumericId(message.id.hashCode & 0x7fffffff),
            title: message.title,
            body: message.body,
            imageUrl: ImageUrl.fromNullable(message.imageUrl),
          )
          .catchError((Object _) {}),
    );
  }

  static String _today(DateTime? t) {
    final d = t ?? DateTime.now();
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }
}
