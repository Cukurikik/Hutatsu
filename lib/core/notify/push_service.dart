import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../analytics/analytics.dart';
import '../announce/announcement.dart';
import '../logging/error_reporting.dart';
import '../platform/platform_info.dart';
import '../di/injector.dart';
import 'notification_service.dart';
import 'push_background.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Firebase Cloud Messaging — broadcast a custom notification to every user for
/// free (FCM is $0 on all Firebase plans, unmetered).
///
/// Every device subscribes to the `all` topic; to reach everyone, send a
/// notification to the topic `all` from Firebase Console → Messaging. No server
/// or per-device token bookkeeping needed.
///
/// Delivery:
///   • Background / killed — the system shows the notification (image included).
///   • Foreground — FCM stays silent, so we redraw it via [NotificationService].
///
/// Every message we can see (foreground, tapped to open the app, or received
/// by the background handler) is also recorded into the [AnnouncementStore]
/// so it shows in the in-app Notifications list and bumps the bell badge.
/// BE7: the background handler (`push_background.dart`) cannot touch the
/// Hive box the main isolate holds open, so it queues the payload in
/// SharedPreferences and this service drains that queue on init. Data-only
/// messages carrying `title`/`body` in their data map are handled the same
/// way instead of being dropped.
///
/// Receipt/open are also logged as allowlisted Analytics custom events
/// (`push_received` / `push_opened`, source bucket + has-link only) through
/// the fail-closed Analytics gate: incognito, Kids, guest/unknown identity
/// and opt-out all drop them, and no title, link or message id is ever a
/// parameter.
///
/// Runs on Android AND iOS. Unlike the episode alerts this does not depend on
/// the app waking itself — APNs and FCM do the delivering — so the reason
/// [NotificationService]'s scheduled alerts stay Android-only does not apply.

/// Where [PushService.init] stands. [unavailable] is an honest, recorded
/// failure — no Firebase app (build without `google-services.json` /
/// `GoogleService-Info.plist`, an unregistered flavor package, or a
/// platform error while starting) — and it is retryable: the next
/// [PushService.init] tries again instead of the old behaviour, where a
/// throw escaped the `unawaited` call and `_inited` stayed true forever.
enum PushInitState { notStarted, active, unavailable }

class PushService {
  PushService._({
    PlatformInfo? platform,
    bool Function()? firebaseReady,
    Future<void> Function()? starter,
  }) : _platform = platform ?? PlatformInfo.system(),
       _firebaseReady = firebaseReady ?? _defaultFirebaseReady,
       _starter = starter;

  @visibleForTesting
  PushService.withPlatform(
    PlatformInfo platform, {
    bool Function()? firebaseReady,
    Future<void> Function()? starter,
  }) : _platform = platform,
       _firebaseReady = firebaseReady ?? _defaultFirebaseReady,
       _starter = starter;

  static final PushService instance = PushService._();

  final PlatformInfo _platform;
  final bool Function() _firebaseReady;
  final Future<void> Function()? _starter;

  PushInitState _state = PushInitState.notStarted;
  Object? _lastError;
  Future<void>? _inFlight;
  bool _listenersAttached = false;

  PushInitState get state => _state;

  /// The failure behind [PushInitState.unavailable], for diagnostics.
  Object? get lastError => _lastError;

  bool get isActive => _state == PushInitState.active;

  static bool _defaultFirebaseReady() {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Start push, or honestly record why it cannot start yet.
  ///
  /// Never throws and never gates boot: without a Firebase app this is a
  /// logged no-op in [PushInitState.unavailable], and a later call (boot
  /// retry, next launch path) tries again. Concurrent calls share one
  /// attempt; once [PushInitState.active], further calls are no-ops.
  Future<void> init() {
    if (!_platform.isMobile || _state == PushInitState.active) {
      return Future<void>.value();
    }
    return _inFlight ??= _initOnce().whenComplete(() => _inFlight = null);
  }

  Future<void> _initOnce() async {
    if (!_firebaseReady()) {
      _state = PushInitState.unavailable;
      _lastError = StateError('Firebase is not initialized');
      ErrorReporting.warning(
        'Firebase not initialized (missing google-services.json / '
        'GoogleService-Info.plist, or unregistered flavor package); push '
        'unavailable, will retry on next init',
        context: 'push',
      );
      return;
    }
    try {
      await (_starter?.call() ?? _startMessaging());
      _state = PushInitState.active;
      _lastError = null;
    } catch (e, st) {
      _state = PushInitState.unavailable;
      _lastError = e;
      ErrorReporting.logError(e, st, context: 'push');
    }
  }

  Future<void> _startMessaging() async {
    final fm = FirebaseMessaging.instance;
    // BE7: register the background handler first, before anything that
    // can throw, so a later failure cannot leave data-only/background
    // messages unhandled. The plugin persists the callback handle, so
    // after this first registration the handler also runs when a
    // message wakes a killed app. Re-registering on a retry is a no-op
    // replacement of the same top-level function.
    FirebaseMessaging.onBackgroundMessage(hutatsuPushBackgroundHandler);
    // Android 13+ POST_NOTIFICATIONS; on iOS this is the system prompt.
    await fm.requestPermission();
    if (_platform.isIos) {
      // iOS keeps foreground pushes silent unless told otherwise. Letting the
      // system draw them is why NotificationService.showMessage stays
      // Android-only — otherwise every broadcast would appear twice.
      await fm.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    }
    // Subscribing needs a token, and on iOS a token needs APNs to be
    // configured for the Firebase project. Without it this throws, and an
    // un-caught throw here would take the rest of init (the listeners, and
    // the in-app Notifications list) with it.
    try {
      await fm.subscribeToTopic('all');
    } catch (_) {}
    // Foreground: draw it (FCM stays silent up front) + record it.
    // Attached once: a retry after a partial failure below must not stack
    // a second listener (and double-record every message).
    if (!_listenersAttached) {
      _listenersAttached = true;
      FirebaseMessaging.onMessage.listen((m) {
        final payload = PushPayload.fromRemoteMessage(m);
        if (payload == null) return;
        NotificationService.instance.showMessage(
          id: EntityNumericId(payload.id.hashCode & 0x7fffffff),
          title: payload.title,
          body: payload.body,
          imageUrl: ImageUrl.fromNullable(payload.imageUrl),
        );
        _record(payload, PushEventSource.foreground);
      });
      // Tapped from the tray (background), or launched by a tap while killed.
      FirebaseMessaging.onMessageOpenedApp.listen((m) {
        final payload = PushPayload.fromRemoteMessage(m);
        if (payload != null) _recordOpened(payload, PushEventSource.opened);
      });
    }
    final initial = await fm.getInitialMessage();
    if (initial != null) {
      final payload = PushPayload.fromRemoteMessage(initial);
      if (payload != null) _recordOpened(payload, PushEventSource.initial);
    }
    // BE7: record whatever the background handler queued while the app
    // was backgrounded/killed. Idempotent by payload id, so a message
    // that was also tapped open above is not recorded twice.
    await _drainBackgroundQueue();
  }

  Future<void> _drainBackgroundQueue() async {
    try {
      final queued = await const PushBackgroundQueue().drain();
      for (final payload in queued) {
        _record(payload, PushEventSource.background);
      }
    } catch (e, st) {
      // A queue failure must not take push init down with it; entries
      // stay queued for the next init when removal did not happen.
      ErrorReporting.logError(e, st, context: 'push');
    }
  }

  void _recordOpened(PushPayload payload, PushEventSource source) {
    _record(payload, source, opened: true);
  }

  /// Persist a received message to the in-app Notifications list. Idempotent
  /// (keyed by message id) so recording the same message twice is a no-op.
  void _record(
    PushPayload payload,
    PushEventSource source, {
    bool opened = false,
  }) {
    // Analytics first, independent of whether the store is ready: the
    // gate inside Analytics.logEvent decides if this may be collected.
    Analytics.logEvent(
      opened
          ? PushOpenedEvent(source: source, hasLink: payload.link != null)
          : PushReceivedEvent(source: source, hasLink: payload.link != null),
    );
    try {
      final store = sl<AnnouncementStore>();
      if (store.has(EntityId(payload.id))) return;
      unawaited(store.saveNew(
        Announcement(
          id: EntityId(payload.id),
          title: payload.title,
          body: payload.body,
          actionLabel: payload.link != null ? 'Open' : null,
          actionUrl: WebUrl.fromNullable(payload.link),
          date: _today(payload.sentAtMs),
          imageUrl: ImageUrl.fromNullable(payload.imageUrl),
        ),
        payload.sentAtMs,
      ));
    } catch (_) {}
  }

  static String _today(int sentAtMs) {
    final d = sentAtMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(sentAtMs)
        : DateTime.now();
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }
}
