import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../announce/announcement.dart';
import '../logging/error_reporting.dart';
import '../platform/platform_info.dart';
import '../di/injector.dart';
import '../time/calendar_day.dart';
import 'notification_service.dart';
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
/// Every message we can see (foreground, or one the user tapped to open the app)
/// is also recorded into the [AnnouncementStore] so it shows in the in-app
/// Notifications list and bumps the bell badge. A background notification the
/// user never taps stays in the system tray only — we don't write from a
/// background isolate, which would risk the Hive box the main isolate holds
/// open.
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
        final n = m.notification;
        if (n != null) {
          NotificationService.instance.showMessage(
            id: EntityNumericId(m.hashCode & 0x7fffffff),
            title: n.title ?? 'Hutatsu',
            body: n.body ?? '',
            imageUrl: ImageUrl.fromNullable(n.android?.imageUrl),
          );
        }
        _record(m);
      });
      // Tapped from the tray (background), or launched by a tap while killed.
      FirebaseMessaging.onMessageOpenedApp.listen(_record);
    }
    final initial = await fm.getInitialMessage();
    if (initial != null) _record(initial);
  }

  /// Persist a received message to the in-app Notifications list. Idempotent
  /// (keyed by message id) so recording the same message twice is a no-op.
  void _record(RemoteMessage m) {
    final n = m.notification;
    if (n == null || (n.title == null && n.body == null)) return;
    try {
      final store = sl<AnnouncementStore>();
      final id = 'push_${m.messageId ?? m.hashCode}';
      if (store.has(EntityId(id))) return;
      final rawLink = m.data['url'] ?? m.data['link'];
      final link = rawLink is String &&
              (rawLink.startsWith('http://') || rawLink.startsWith('https://'))
          ? rawLink
          : null;
      unawaited(store.saveNew(
        Announcement(
          id: EntityId(id),
          title: n.title ?? 'Hutatsu',
          body: n.body ?? '',
          actionLabel: link != null ? 'Open' : null,
          actionUrl: WebUrl.fromNullable(link),
          date: _today(m.sentTime),
          imageUrl: ImageUrl.fromNullable(n.android?.imageUrl),
        ),
        m.sentTime?.millisecondsSinceEpoch ??
            DateTime.now().millisecondsSinceEpoch,
      ));
    } catch (_) {}
  }

  // FCM sentTime is a UTC instant: its raw y/m/d is the UTC date,
  // which is still yesterday in JST/WIB for the first hours of the
  // local day. Stamp the local calendar day instead.
  static String _today(DateTime? t) => localDateString(t ?? DateTime.now());
}
