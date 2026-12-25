import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../analytics/push_funnel.dart';
import '../announce/announcement.dart';
import '../locator/service_locator.dart';
import '../hive/safe_box.dart';
import '../logging/error_reporting.dart';
import '../network/public_https_url.dart';
import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';
import '../profiles/profile_scope.dart';
import 'notification_router.dart';
import 'push_background_inbox.dart';
import '../time/calendar_day.dart';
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
/// a public-https image (no private/loopback/metadata host, no
/// non-standard port — see [isPublicHttpsUrl]), and a `route`
/// data field that must name one of [pushRouteAllowlist].
/// Free-form URLs (`url`/`link` data, which pre-F4 builds
/// stored as a tappable action) are dropped,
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

  /// Public-https image URL, or null. Plain http, credentialed,
  /// hostless, private/loopback/link-local/metadata hosts,
  /// ambiguous numeric hosts, and non-standard ports are
  /// dropped (see [isPublicHttpsUrl]).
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
  // C0/DEL controls become spaces (words must not join), then
  // the profile-text stripper removes the rest of the unsafe
  // set exactly: C1 controls, U+061C, U+200E/F, the bidi
  // overrides U+202A–202E and isolates U+2066–2069, and U+FEFF.
  // A broadcast title must not be able to spoof its own layout
  // with an RTL override any more than a profile name may.
  final cleaned = stripUnsafeProfileChars(
    raw.replaceAll(_controlChars, ' '),
  ).trim();
  // Cap by rune, not UTF-16 unit, so an emoji at the boundary
  // is dropped whole instead of split into a lone surrogate.
  return cleaned.runes.length <= cap
      ? cleaned
      : String.fromCharCodes(cleaned.runes.take(cap)).trim();
}

String? _validateImageUrl(String? raw) {
  if (raw == null || raw.isEmpty || raw.length > 2048) return null;
  final uri = Uri.tryParse(raw);
  // The shared public-https boundary, not a scheme check: a
  // payload-chosen image URL is fetched by this device (big
  // picture download, notifications list, announcement sheet),
  // so 127.0.0.1, 192.168.1.1:8443, localhost, [::1],
  // 169.254.169.254, metadata.google.internal, and the
  // ambiguous numeric spellings 2130706433 / 0x7f000001 must
  // all be refused here, before anything stores the URL.
  if (uri == null || !isPublicHttpsUrl(uri)) return null;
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
  final imageUrl = _validateImageUrl(
    notification.android?.imageUrl ?? notification.apple?.imageUrl,
  );
  // Plausible sentTime only: a day of clock skew into the
  // future, and no further into the past than FCM's maximum
  // 28-day message TTL — anything older is a forged or broken
  // stamp and must not backdate the notifications list.
  var sentTime = message.sentTime;
  if (sentTime != null) {
    final now = DateTime.now();
    if (sentTime.isAfter(now.add(const Duration(days: 1))) ||
        sentTime.isBefore(now.subtract(const Duration(days: 28)))) {
      sentTime = null;
    }
  }
  final rawId = message.messageId;
  // The fallback id hashes the sent stamp in as well as the
  // content: two identical broadcasts sent at different times
  // are two announcements, and a content-only hash would let
  // the store's idempotency swallow the second one. (With no
  // usable stamp at all, identical content still dedupes —
  // nothing distinguishes the two deliveries then.)
  final fallbackSeed = [
    title,
    body,
    imageUrl ?? '',
    route ?? '',
    '${sentTime?.millisecondsSinceEpoch ?? 0}',
  ].join('\u0000');
  final id = rawId != null && _messageIdPattern.hasMatch(rawId)
      ? rawId
      : 'h${_fnv1a(fallbackSeed)}';
  return ValidatedPushMessage(
    id: id,
    title: title.isEmpty ? 'Hutatsu' : title,
    body: body,
    imageUrl: imageUrl,
    route: route,
    sentTime: sentTime,
  );
}

/// FNV-1a 32-bit, hex. Deterministic across restarts, unlike
/// [String.hashCode], so the fallback id dedupes a re-delivered
/// broadcast even after the app relaunches.
String _fnv1a(String seed) {
  var hash = 0x811c9dc5;
  for (final unit in seed.codeUnits) {
    hash ^= unit & 0xff;
    hash = (hash * 0x01000193) & 0xffffffff;
    hash ^= (unit >> 8) & 0xff;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Background/terminated data-message handler, registered with
/// the plugin only once the gate has opened at least once.
///
/// Fail-closed by construction: a background isolate has no
/// loaded identity, profile, or incognito state to evaluate,
/// and writing the Hive notifications box from here would race
/// the main isolate that holds it open. So the payload is
/// never recorded, displayed, or stored — not even a generic
/// placeholder, and never the payload's title, body, URL, or
/// data. A notification payload is drawn by the system tray
/// before Dart runs (that part is outside Dart's control, which
/// is why the gate unsubscribes closed states); recording to
/// the notifications list still happens only on tap/open under
/// a proven-open gate.
///
/// The one thing stored (BE7) is a content-free receipt
/// marker for a payload that passes the same allowlist
/// validation as foreground messages: an empty file named by
/// a hash of the message id (see [PushBackgroundInbox]). The
/// main isolate drains markers on the next sync and reports
/// only a bucketed count to the push funnel under an open
/// gate, or discards them silently under a definitively
/// closed one. Invalid/data-only payloads leave no marker.
@pragma('vm:entry-point')
Future<void> hutatsuPushBackgroundHandler(RemoteMessage message) async {
  try {
    final validated = validatePushMessage(message);
    if (validated == null) return;
    final inbox = await defaultPushBackgroundInbox();
    await inbox.mark(_fnv1a(validated.id));
  } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in defaultPushBackgroundInbox', context: 'push'); }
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

  // The shared privacy_prefs box may already be open typed
  // compatibly with the bool stored here (Box<bool>, Box<Object?>
  // or Box<Object>); plain Hive.box<dynamic> then throws
  // HiveError, init ignored a stored opt-in, and an explicit
  // opt-out never became durable, so a later launch reading the
  // box dynamically saw the old stored false and push came back
  // (siklus194). Whitelist those types for read+write; an
  // incompatible foreign box stays untouched and fail-closed.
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
        final box = _openBoxOrNull();
        if (box == null) {
          // Incompatible foreign box: the stored choice is
          // unreadable, so fail closed without writing into it
          // or burning persist retries. Marking the persist as
          // failed lets an explicit set() retry if the box is
          // ever reopened compatibly.
          notifier.value = true;
          _persistFailed = true;
          _persistAttempts = 0;
          return;
        }
        final stored = box.get();
        // Fail closed: only an explicit stored `false` (or
        // nothing stored yet) means "not opted out".
        notifier.value = stored != null && stored != false;
        _persistFailed = false;
        return;
      }
      final box = await openBoxSafely(boxName);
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
      } else if (Hive.isBoxOpen(boxName)) {
        final box = _openBoxOrNull();
        if (box == null) {
          // Incompatible foreign box: fail the persist (the
          // bounded retry below may land if it is reopened
          // compatibly) instead of writing into it.
          throw StateError('privacy_prefs box has an incompatible type');
        }
        await box.put(value);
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

/// Records or displays one validated message. [mayHandle] is
/// the live gate re-check: the production recorder/shower
/// consult it again immediately before the store write / the
/// plugin show completes, so a Kids/opt-out switch that lands
/// while an image download or a Hive write is in flight drops
/// the message instead of surfacing it under the new profile.
typedef PushMessageHandler =
    FutureOr<void> Function(
      ValidatedPushMessage message,
      bool Function() mayHandle,
    );

class PushService {
  PushService({
    required PushGate Function() gate,
    PushBackend? backend,
    PushMessageHandler? recorder,
    PushMessageHandler? foregroundShower,
    Future<PushBackgroundInbox> Function()? backgroundInboxResolver,
    void Function(PushFunnelEvent)? pushFunnelRecorder,
    void Function(String route)? routeOpener,
    DateTime Function()? now,
    Duration closeRetryDelay = const Duration(seconds: 30),
    Duration sdkStepTimeout = const Duration(seconds: 20),
    Duration permissionTimeout = const Duration(minutes: 2),
    bool Function()? supportedProbe,
    bool Function()? firebaseReadyProbe,
  }) : _gate = gate,
       _backend = backend ?? FirebasePushBackend(),
       _recorder = recorder,
       _foregroundShower = foregroundShower,
       _backgroundInboxResolver = backgroundInboxResolver,
       _pushFunnelRecorder = pushFunnelRecorder,
       _routeOpener = routeOpener ?? openPushRoute,
       _now = now ?? DateTime.now,
       _closeRetryDelay = closeRetryDelay,
       _sdkStepTimeout = sdkStepTimeout,
       _permissionTimeout = permissionTimeout,
       // The platform/Firebase facts, readable even when the
       // full gate closure throws (identity store gone, auth
       // cubit unregistered): the protective close after a
       // gate throw must know whether the SDK may be touched
       // at all. The injector passes the exact probes; the
       // defaults derive them from the gate and, if even that
       // throws, answer "unknown, try protectively" — every
       // protective step is best-effort and swallows the SDK
       // throw a missing Firebase app produces.
       _supportedProbe =
           supportedProbe ??
           (() {
             try {
               return gate().supported;
             } catch (_) {
               return true;
             }
           }),
       _firebaseReadyProbe =
           firebaseReadyProbe ??
           (() {
             try {
               return gate().firebaseReady;
             } catch (_) {
               return true;
             }
           });

  /// How long a failed gate-open start backs off before a
  /// plain sync retries it. Resume always retries: it is the
  /// user coming back, possibly after fixing APNs/permission
  /// in system settings.
  static const Duration failureRetryInterval = Duration(minutes: 5);

  final PushGate Function() _gate;
  final PushBackend _backend;
  final PushMessageHandler? _recorder;
  final PushMessageHandler? _foregroundShower;
  final Future<PushBackgroundInbox> Function()? _backgroundInboxResolver;
  final void Function(PushFunnelEvent)? _pushFunnelRecorder;
  final void Function(String route) _routeOpener;
  final DateTime Function() _now;
  final Duration _closeRetryDelay;

  /// Bound on every awaited SDK step of an open (and of a
  /// protective close), so a hung subscribe/auto-init/
  /// foreground/initial read cannot queue a Kids/opt-out close
  /// behind it without limit. A step that lands after its
  /// timeout is reconciled by a late-landing handler (re-close
  /// or repair), never silently trusted.
  final Duration _sdkStepTimeout;

  /// Bound on the OS permission prompt wait. Deliberately
  /// long and deliberately only a Dart-side wait bound: a
  /// timeout does not (and cannot) cancel the system prompt,
  /// which stays on screen for the human. Timing out fails
  /// the open protectively; when the human finally answers,
  /// the late answer re-syncs — subscribing if the adult gate
  /// is still open, closing definitively if it is not.
  final Duration _permissionTimeout;
  final bool Function() _supportedProbe;
  final bool Function() _firebaseReadyProbe;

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

  /// Scheduled retry of a failed protective close — definitive
  /// or unknown-identity alike — so a transient SDK failure
  /// does not leave a live subscription under Kids/guest (or
  /// while identity is still loading) until some unrelated
  /// sync happens to run. Bounded; a later sync also retries
  /// via [_closedClean] / [_unknownClosed].
  Timer? _closeRetryTimer;
  int _closeRetryAttempts = 0;
  bool _closeRetryDefinitive = false;
  static const int _maxCloseRetryAttempts = 5;

  /// A tap-to-launch message from a previous identity context
  /// still has to be consumed and dropped: the context changed
  /// while Firebase was not ready (or the definitive close
  /// could not consume it), so the next sync that can touch
  /// the SDK drops it before any open may record it under the
  /// new profile.
  bool _dropStaleInitial = false;

  /// The one protective close an unsupported platform (tvOS)
  /// with a Firebase config gets: a leftover subscription or
  /// token from a build that could subscribe is torn down
  /// once per unsupported stretch instead of never — and
  /// instead of on every sync.
  bool _unsupportedCloseAttempted = false;

  /// Serializes message handling so a foreground arrival and a
  /// tap cannot interleave their record/show steps.
  Future<void> _messageQueue = Future<void>.value();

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
    _unsupportedCloseAttempted = false;
    // Whatever tap-to-launch message is pending belongs to the
    // previous context. It is dropped by the definitive close
    // below when the SDK can be touched; when Firebase is not
    // ready yet (or the close cannot consume it), the flag
    // makes the first sync that can touch the SDK consume-drop
    // it before an open under the new context records it.
    _dropStaleInitial = true;
    final gate = _gate();
    if (gate.firebaseReady && _protectiveGuardAllows()) {
      if (await _closeProtective(definitive: true)) {
        _dropStaleInitial = false;
      }
    }
    await _sync(recheckPermission: false);
  });

  /// Whether a protective close may touch the SDK right now:
  /// Firebase must be ready, and an unsupported platform gets
  /// exactly one protective attempt per stretch (tvOS with a
  /// config may hold a leftover subscription; a platform with
  /// no plugin at all must not be poked on every sync — its
  /// steps throw and are swallowed, bounded, once).
  bool _protectiveGuardAllows() {
    bool ready;
    bool supported;
    try {
      ready = _firebaseReadyProbe();
    } catch (_) {
      ready = false;
    }
    if (!ready) return false;
    try {
      supported = _supportedProbe();
    } catch (_) {
      supported = false;
    }
    if (supported) return true;
    if (_unsupportedCloseAttempted) return false;
    _unsupportedCloseAttempted = true;
    return true;
  }

  Future<void> _enqueue(Future<void> Function() op) {
    // Never throws: a throwing gate closure must close the
    // gate, not crash a profile switch or escape to the zone
    // from a fire-and-forget listener.
    final run = _queue.then((_) => op()).catchError((Object e) async {
      _subscribed = false;
      _closedClean = false;
      _unknownClosed = false;
      status.value = PushStatus.closed;
      // A throwing gate closure must close natively too, with
      // the full definitive protective close: a previous
      // subscribe would otherwise keep delivering (and a token
      // and tap-to-launch message would survive) under a state
      // we can no longer evaluate. The supported/Firebase-ready
      // probes still guard the SDK contact; when they say the
      // SDK cannot be touched yet, the stale initial message
      // is consume-dropped by the first sync that can.
      _dropStaleInitial = true;
      if (_protectiveGuardAllows()) {
        if (await _closeProtective(definitive: true)) {
          _dropStaleInitial = false;
        }
      }
      // The gate failure is the diagnostic, even if a
      // protective step also failed on the way.
      _lastError = e;
    });
    _queue = run;
    return run;
  }

  Future<void> _sync({required bool recheckPermission}) async {
    final gate = _gate();
    if (!gate.supported) {
      _subscribed = false;
      status.value = PushStatus.unsupported;
      // Unsupported is not automatically clean: tvOS ships a
      // messaging registrant, so with a Firebase config present
      // a leftover subscription/token (pre-F4 build, another
      // flavor) could still deliver to a surface that must
      // never push. One definitive protective close per
      // unsupported stretch tears it down; without Firebase
      // ready the SDK is not touched at all.
      if (gate.firebaseReady && _protectiveGuardAllows()) {
        if (await _closeProtective(definitive: true)) {
          _dropStaleInitial = false;
        }
        status.value = PushStatus.unsupported;
      }
      // No push surface here: background receipts from another
      // flavor/build are discarded, never counted.
      await _drainBackgroundInbox(log: false);
      return;
    }
    _unsupportedCloseAttempted = false;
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
    if (_dropStaleInitial) {
      // A previous context's tap-to-launch message is still
      // pending (the context changed before Firebase was
      // ready, or a definitive close could not consume it).
      // Consume and drop it now, before any open under the
      // current context can record it. On failure the flag
      // stays and _syncOpen skips its initial read, so the
      // stale message is never recorded by the back door.
      try {
        await _bounded(_backend.getInitialMessage());
        _dropStaleInitial = false;
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _bounded', context: 'push'); }
    }
    if (gate.open) {
      await _syncOpen(recheckPermission: recheckPermission);
      return;
    }
    _subscribed = false;
    _permissionDenied = false;
    status.value = PushStatus.closed;
    if (_definitivelyClosed(gate)) {
      _unknownClosed = false;
      // Definitively closed: background receipts are discarded
      // silently, never counted under this identity.
      await _drainBackgroundInbox(log: false);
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
    _closedClean = false;
    _unknownClosed = false;
    if (_subscribed) {
      if (recheckPermission) {
        // The user may have revoked the OS permission in
        // system settings while backgrounded. A revoked
        // permission closes definitively; a check that itself
        // fails (or times out) keeps the live subscription
        // (the gate is still open) and the next resume
        // re-checks.
        bool? granted;
        try {
          granted = await _bounded(_backend.hasPermission());
        } catch (_) {
          granted = null;
        }
        if (granted == false) {
          _subscribed = false;
          _permissionDenied = true;
          await _closeProtective(definitive: true);
          status.value = _gateOpenSafe()
              ? PushStatus.permissionDenied
              : PushStatus.closed;
          return;
        }
      }
      _cancelCloseRetry();
      status.value = PushStatus.active;
      await _drainBackgroundInbox(log: true);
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
    // A real open attempt supersedes any pending protective
    // retry; the early returns above must not cancel one.
    _cancelCloseRetry();
    try {
      await _openStep(_backend.setAutoInitEnabled(true));
      if (!await _stillOpenOrClose()) return;
      // After a denial, resume only re-checks; it never
      // re-prompts. A first open asks. The prompt wait is
      // bounded by [_permissionTimeout] — a Dart-side bound
      // only; the system prompt itself is never cancelled,
      // and a late answer is reconciled by
      // [_permissionAnsweredLate].
      final permitted = _permissionDenied
          ? await _bounded(_backend.hasPermission())
          : await _bounded(
              _backend.requestPermission(),
              timeout: _permissionTimeout,
              onLateValue: _permissionAnsweredLate,
            );
      if (!permitted) {
        _permissionDenied = true;
        // A subscription from a previous session may still be
        // live; a denied permission closes it definitively.
        await _closeProtective(definitive: true);
        status.value = _gateOpenSafe()
            ? PushStatus.permissionDenied
            : PushStatus.closed;
        return;
      }
      _permissionDenied = false;
      if (!await _stillOpenOrClose()) return;
      _attachListeners();
      await _openStep(_backend.setForegroundPresentation(true));
      if (!await _stillOpenOrClose()) return;
      // Subscribing needs a token, and on iOS a token needs
      // APNs configured for the Firebase project. Without it
      // this throws and lands in the failed state below —
      // recorded and retryable, never an uncaught zone error
      // and never a half-open gate.
      await _openStep(_backend.subscribeToTopic(pushBroadcastTopic));
      if (!await _stillOpenOrClose()) return;
      _subscribed = true;
      _lastFailureAt = null;
      _lastError = null;
      status.value = PushStatus.active;
      // A tap-to-launch read failure (or timeout) must not
      // fail the whole start: the subscription is live, and
      // the message (if any) is still consumed by the next
      // definitive close or re-open — or, if the read lands
      // late, handled then while the gate is still open.
      // Skipped entirely while a stale initial from a previous
      // context is still waiting to be consume-dropped.
      if (!_dropStaleInitial) {
        try {
          final initial = await _bounded(
            _backend.getInitialMessage(),
            onLateValue: (message) {
              if (message != null && _mayHandle()) {
                _enqueueMessage(() => _handleOpened(message));
              }
            },
          );
          if (initial != null) {
            await _enqueueMessage(() => _handleOpened(initial));
          }
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _bounded', context: 'push'); }
      }
      // Gate proven open and subscribed: report any background
      // receipts that arrived while away (bucketed count only).
      await _drainBackgroundInbox(log: true);
    } catch (e, st) {
      // A gate closure that throws mid-open is not an open
      // failure: let the queue's catch run the full
      // definitive protective close for an unevaluable state.
      final gateNow = _gate();
      _subscribed = false;
      // Failure must not leave a half-open device behind: a
      // previous session's subscription (or one this attempt
      // landed before failing) is unsubscribed, foreground
      // presentation and auto-init go back off, and only then
      // does the status claim failed/not-subscribed. The
      // token and any tap-to-launch message are kept — this
      // is still a legitimate adult context, and deleting the
      // token would only force re-registration churn on the
      // retry that may record that message. (If the gate has
      // meanwhile closed definitively, the close is definitive
      // instead — token and initial message go too.)
      await _closeProtective(definitive: _definitivelyClosed(gateNow));
      _lastFailureAt = _now();
      _lastError = e;
      status.value = _gateOpenSafe()
          ? PushStatus.failed
          : PushStatus.closed;
      ErrorReporting.logError(e, st, context: 'push');
    }
  }

  bool _gateOpenSafe() {
    try {
      return _gate().open;
    } catch (_) {
      return false;
    }
  }

  /// One bounded SDK step of an open transition. If the step
  /// lands after its timeout, the device state it just changed
  /// (auto-init on, foreground on, subscribed) no longer
  /// matches a failed/closed gate, so it is re-closed then.
  Future<T> _openStep<T>(Future<T> future) => _bounded(
    future,
    onLateValue: (_) => _recloseAfterLateOpenStep(),
  );

  /// Await [future] for at most [timeout] (default
  /// [_sdkStepTimeout]). The underlying SDK operation is not
  /// cancelled — Dart cannot cancel it — so a late completion
  /// is handed to [onLateValue] for reconciliation instead of
  /// being trusted or dropped on the floor. Late errors are
  /// consumed here so they never reach the zone.
  Future<T> _bounded<T>(
    Future<T> future, {
    Duration? timeout,
    void Function(T value)? onLateValue,
  }) {
    final completer = Completer<T>();
    var timedOut = false;
    final timer = Timer(timeout ?? _sdkStepTimeout, () {
      timedOut = true;
      if (!completer.isCompleted) {
        completer.completeError(
          TimeoutException('push SDK step timed out'),
        );
      }
    });
    future.then(
      (value) {
        if (timedOut) {
          onLateValue?.call(value);
        } else {
          timer.cancel();
          if (!completer.isCompleted) completer.complete(value);
        }
      },
      onError: (Object e, StackTrace st) {
        if (!timedOut) {
          timer.cancel();
          if (!completer.isCompleted) completer.completeError(e, st);
        }
      },
    );
    return completer.future;
  }

  /// An open step (auto-init/foreground/subscribe) landed
  /// after its timeout had already failed the open. Unless a
  /// later open has since subscribed for the live adult gate,
  /// close again matching the current state, so the late
  /// landing cannot resurrect delivery under Kids/opt-out or
  /// behind a failed status.
  void _recloseAfterLateOpenStep() {
    unawaited(
      _enqueue(() async {
        if (_subscribed && _gateOpenSafe()) return;
        final gate = _gate();
        if (!gate.firebaseReady) return;
        if (!gate.supported) {
          if (_protectiveGuardAllows()) {
            await _closeProtective(definitive: true);
          }
        } else if (gate.open) {
          if (status.value == PushStatus.failed ||
              status.value == PushStatus.permissionDenied) {
            await _closeProtective(
              definitive: status.value == PushStatus.permissionDenied,
            );
          }
        } else if (_definitivelyClosed(gate)) {
          _unknownClosed = false;
          await _closeProtective(definitive: true);
        } else {
          _unknownClosed = await _closeProtective(definitive: false);
        }
      }),
    );
  }

  /// A protective-close step landed after its timeout (and
  /// after a later open may have subscribed again): an
  /// unsubscribe/deleteToken/auto-init-off landing under a
  /// live adult subscription would silently break it, so the
  /// open is redone. No-op when nothing is subscribed.
  void _repairAfterLateCloseStep() {
    unawaited(
      _enqueue(() async {
        if (!_subscribed || !_gateOpenSafe()) return;
        _subscribed = false;
        await _sync(recheckPermission: true);
      }),
    );
  }

  /// The human answered the permission prompt after
  /// [_permissionTimeout] had already failed the open. The
  /// prompt was never cancelled, so the answer is real:
  /// re-sync from it — subscribe if the adult gate is still
  /// open and permission was granted, close definitively if
  /// the gate has since closed.
  void _permissionAnsweredLate(bool granted) {
    unawaited(
      _enqueue(() async {
        if (_subscribed && _gateOpenSafe()) return;
        final gate = _gate();
        if (!gate.firebaseReady) return;
        if (!gate.supported) {
          if (_protectiveGuardAllows()) {
            await _closeProtective(definitive: true);
          }
          return;
        }
        if (gate.open) {
          _permissionDenied = !granted;
          // Resume semantics: the human just answered, so the
          // failure backoff must not swallow the grant.
          await _sync(recheckPermission: true);
        } else if (_definitivelyClosed(gate)) {
          _subscribed = false;
          status.value = PushStatus.closed;
          await _closeProtective(definitive: true);
        } else {
          _unknownClosed = await _closeProtective(definitive: false);
        }
      }),
    );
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
    if (now.firebaseReady && _protectiveGuardAllows()) {
      if (!now.supported || _definitivelyClosed(now)) {
        _unknownClosed = false;
        await _closeProtective(definitive: true);
      } else {
        _unknownClosed = await _closeProtective(definitive: false);
      }
    }
    if (!now.supported) status.value = PushStatus.unsupported;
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

  /// Protective close, best-effort per step, each step
  /// bounded by [_sdkStepTimeout] so a hung close cannot queue
  /// everything behind it forever either. Definitive:
  /// unsubscribe, foreground presentation off, auto-init off,
  /// delete the token, and consume any tap-to-launch message
  /// so it is dropped rather than recorded under whoever
  /// signs in next. Non-definitive (identity still loading,
  /// or a failed open in a legitimate adult context):
  /// unsubscribe, presentation off, auto-init off only — the
  /// token and any tap-to-launch message survive. Returns
  /// whether every step succeeded; a failed close of either
  /// kind schedules a bounded retry of its own (and a later
  /// sync retries via [_closedClean] / [_unknownClosed]).
  Future<bool> _closeProtective({required bool definitive}) async {
    var ok = true;
    Future<void> step(
      Future<void> Function() run, {
      bool repairLate = true,
    }) async {
      try {
        await _bounded(
          run(),
          onLateValue: repairLate
              ? (_) => _repairAfterLateCloseStep()
              : null,
        );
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
      // Consuming the initial message is the point of this
      // step; a late landing still consumes it, and must not
      // trigger a repair re-open.
      await step(
        () async {
          await _backend.getInitialMessage();
        },
        repairLate: false,
      );
      _closedClean = ok;
      if (ok) _dropStaleInitial = false;
    }
    if (ok) {
      _cancelCloseRetry();
    } else {
      _scheduleCloseRetry(definitive: definitive);
    }
    return ok;
  }

  void _cancelCloseRetry() {
    _closeRetryTimer?.cancel();
    _closeRetryTimer = null;
    _closeRetryAttempts = 0;
    _closeRetryDefinitive = false;
  }

  void _scheduleCloseRetry({required bool definitive}) {
    if (_closeRetryAttempts >= _maxCloseRetryAttempts) return;
    // A definitive failure upgrades a pending unknown retry;
    // never the other way round.
    _closeRetryDefinitive = _closeRetryDefinitive || definitive;
    _closeRetryTimer?.cancel();
    _closeRetryTimer = Timer(_closeRetryDelay, () {
      _closeRetryAttempts++;
      final retryDefinitive = _closeRetryDefinitive;
      unawaited(
        _enqueue(() async {
          if (_closedClean && retryDefinitive) return;
          // A live adult subscription is never torn down by a
          // stale retry.
          if (_subscribed && _gateOpenSafe()) return;
          final gate = _gate();
          if (!gate.firebaseReady) return;
          if (!gate.supported) {
            // The unsupported protective close gets its
            // bounded retries too (the one-attempt guard is
            // for syncs, not for this timer).
            await _closeProtective(definitive: true);
            return;
          }
          if (gate.open) {
            // Only a failed/denied open still owes a
            // protective close; an active one does not.
            if (status.value == PushStatus.failed ||
                status.value == PushStatus.permissionDenied) {
              await _closeProtective(definitive: retryDefinitive);
            }
            return;
          }
          if (_definitivelyClosed(gate)) {
            _unknownClosed = false;
            await _closeProtective(definitive: true);
          } else {
            // Identity still loading: retry the close that
            // failed, at the strength it failed at — an
            // unknown close stays unsubscribe-only, a
            // definitive one (identity-context change) stays
            // definitive.
            _unknownClosed = await _closeProtective(
              definitive: retryDefinitive,
            );
          }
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
      (message) => _enqueueMessage(() => _handleForeground(message)),
      onError: (Object _) {},
    );
    _backend.onMessageOpenedApp.listen(
      (message) => _enqueueMessage(() => _handleOpened(message)),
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

  Future<void> _enqueueMessage(Future<void> Function() op) {
    final run = _messageQueue.then((_) => op()).catchError((
      Object e,
      StackTrace st,
    ) {
      ErrorReporting.logError(e, st, context: 'push');
    });
    _messageQueue = run;
    return run;
  }

  /// Push funnel send, best-effort: metrics must never break
  /// message handling. The recorder itself is fail-closed
  /// behind both Firebase gates (see PushFunnel).
  void _recordPushFunnel(PushFunnelEvent event) {
    try {
      (_pushFunnelRecorder ?? PushFunnel.record)(event);
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in PushFunnel.record', context: 'push'); }
  }

  /// Drain background receipt markers (BE7). With [log] the
  /// bucketed count goes to the push funnel, but only while
  /// the gate is still proven open at drain time; without it
  /// the markers are discarded silently (definitively closed
  /// or unsupported stretch). While identity is still loading
  /// neither happens: markers survive until the gate can
  /// prove who is signed in, mirroring the tap-to-launch rule.
  Future<void> _drainBackgroundInbox({required bool log}) async {
    try {
      final inbox =
          await (_backgroundInboxResolver ?? defaultPushBackgroundInbox)();
      final count = await inbox.drain(now: _now());
      if (log && count > 0 && _mayHandle()) {
        _recordPushFunnel(
          PushFunnelEvent(
            stage: PushFunnelStage.background,
            outcome: PushFunnelOutcome.received,
            countBucket: PushFunnelCountBucket.fromCount(count),
          ),
        );
      }
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in inbox.drain', context: 'push'); }
  }

  Future<void> _handleForeground(RemoteMessage message) async {
    if (!_mayHandle()) return;
    final validated = validatePushMessage(message);
    if (validated == null) {
      _recordPushFunnel(
        const PushFunnelEvent(
          stage: PushFunnelStage.foreground,
          outcome: PushFunnelOutcome.invalid,
        ),
      );
      return;
    }
    // Record first (a quick store write that re-checks the
    // live gate before and after writing), then redraw —
    // FCM stays silent in the foreground on Android; iOS
    // presents via the system options set on gate open. The
    // gate is re-checked between the two and again inside
    // the shower immediately before the plugin show, so a
    // Kids/opt-out switch landing during the record or the
    // image download drops the display.
    await (_recorder ?? _recordToAnnouncementStore)(
      validated,
      _mayHandle,
    );
    if (!_mayHandle()) return;
    _recordPushFunnel(
      PushFunnelEvent(
        stage: PushFunnelStage.foreground,
        outcome: PushFunnelOutcome.recorded,
        hasRoute: validated.route != null,
        hasImage: validated.imageUrl != null,
      ),
    );
    await (_foregroundShower ?? _showForeground)(validated, _mayHandle);
  }

  Future<void> _handleOpened(RemoteMessage message) async {
    if (!_mayHandle()) return;
    final validated = validatePushMessage(message);
    if (validated == null) {
      _recordPushFunnel(
        const PushFunnelEvent(
          stage: PushFunnelStage.opened,
          outcome: PushFunnelOutcome.invalid,
        ),
      );
      return;
    }
    await (_recorder ?? _recordToAnnouncementStore)(
      validated,
      _mayHandle,
    );
    // A profile switch during the record must not let the tap
    // open its route under the new profile either.
    if (!_mayHandle()) return;
    _recordPushFunnel(
      PushFunnelEvent(
        stage: PushFunnelStage.opened,
        outcome: PushFunnelOutcome.recorded,
        hasRoute: validated.route != null,
        hasImage: validated.imageUrl != null,
      ),
    );
    final route = validated.route;
    if (route != null) _routeOpener(route);
  }

  /// Persist a validated message to the in-app Notifications
  /// list. Idempotent (keyed by message id) so recording the
  /// same message twice is a no-op. No action URL is stored:
  /// free-form links from a payload are dropped by validation.
  /// The live gate is re-checked immediately before the write
  /// and again after it lands: if it closed in between, the
  /// row is discarded (without a tombstone, so a legitimate
  /// re-delivery to an adult can still record).
  Future<void> _recordToAnnouncementStore(
    ValidatedPushMessage message,
    bool Function() mayHandle,
  ) async {
    try {
      if (!mayHandle()) return;
      if (!sl.isRegistered<AnnouncementStore>()) return;
      final store = sl<AnnouncementStore>();
      final id = EntityId('push_${message.id}');
      if (store.has(id)) return;
      await store.saveNew(
        Announcement(
          id: id,
          title: message.title,
          body: message.body,
          date: _today(message.sentTime),
          imageUrl: ImageUrl.fromNullable(message.imageUrl),
        ),
        message.sentTime?.millisecondsSinceEpoch ??
            DateTime.now().millisecondsSinceEpoch,
      );
      if (!mayHandle()) await store.discard(id);
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in store.saveNew', context: 'push'); }
  }

  Future<void> _showForeground(
    ValidatedPushMessage message,
    bool Function() mayHandle,
  ) async {
    try {
      await NotificationService.instance.showMessage(
        id: EntityNumericId(message.id.hashCode & 0x7fffffff),
        title: message.title,
        body: message.body,
        imageUrl: ImageUrl.fromNullable(message.imageUrl),
        shouldShow: mayHandle,
      );
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in ImageUrl.fromNullable', context: 'push'); }
  }

  // FCM sentTime is a UTC instant: its raw y/m/d is the UTC date,
  // which is still yesterday in JST/WIB for the first hours of the
  // local day. Stamp the local calendar day instead.
  static String _today(DateTime? t) => localDateString(t ?? DateTime.now());
}
