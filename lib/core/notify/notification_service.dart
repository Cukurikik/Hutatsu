import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../logging/error_reporting.dart';
import '../network/public_https_url.dart';
import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';
import 'alert_digest.dart';
import 'inbox_log.dart';
import 'notification_router.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Thin wrapper over flutter_local_notifications.
///
/// Two different jobs, with two different platform stories:
///
///   • "New episode" alerts run on Android and iOS (ronde 74; the owner
///     reversed the Android-only decision). On iOS they depend on
///     BGTaskScheduler windows the system is free to delay or skip, so
///     the settings UI states plainly that timing is not guaranteed —
///     an honest late alert, never a promised one. tvOS has no such
///     surface and stays a no-op.
///   • Push broadcasts ([showMessage]) work on iOS too: APNs does the waking,
///     so none of the above applies.
/// The plugin show call, seam-injected in tests so the
/// gate re-check before display can be proven without a
/// platform channel.
typedef NotificationPluginShow =
    Future<void> Function(
      // Plain int: episode/message ids are EntityNumericId
      // and the digest/source-updates ids are NotificationId,
      // both extension types over the plugin's int id.
      int id,
      String title,
      String body,
      NotificationDetails details,
      String? payload,
    );

/// The plugin zonedSchedule call, seam-injected in tests so
/// the scheduled tray title can be proven without a platform
/// channel, exactly like [NotificationPluginShow].
typedef NotificationPluginSchedule =
    Future<void> Function(
      EntityNumericId id,
      String title,
      String body,
      DateTime whenUtc,
      NotificationDetails details,
      String? payload,
    );

/// The plugin cancel call, seam-injected in tests so the
/// best-effort cancel can be proven without a platform
/// channel, exactly like [NotificationPluginShow].
typedef NotificationPluginCancel =
    Future<void> Function(EntityNumericId id);

class NotificationService {
  NotificationService._({
    PlatformInfo? platform,
    Dio? dio,
    NotificationPluginShow? pluginShow,
    NotificationPluginSchedule? pluginSchedule,
    NotificationPluginCancel? pluginCancel,
    Future<void> Function()? initializer,
    Future<bool> Function()? permissionRequester,
  }) : _platform = platform ?? PlatformInfo.system(),
       _dio = dio ?? NetworkClientProfile.unbounded.create(),
       _pluginShow = pluginShow,
       _pluginSchedule = pluginSchedule,
       _pluginCancel = pluginCancel,
       _initializer = initializer,
       _permissionRequester = permissionRequester;

  @visibleForTesting
  NotificationService.withPlatform(
    PlatformInfo platform, {
    Dio? dio,
    NotificationPluginShow? pluginShow,
    NotificationPluginSchedule? pluginSchedule,
    NotificationPluginCancel? pluginCancel,
    Future<void> Function()? initializer,
    Future<bool> Function()? permissionRequester,
  }) : _platform = platform,
       _dio = dio ?? NetworkClientProfile.unbounded.create(),
       _pluginShow = pluginShow,
       _pluginSchedule = pluginSchedule,
       _pluginCancel = pluginCancel,
       _initializer = initializer,
       _permissionRequester = permissionRequester;

  static final NotificationService instance = NotificationService._();

  final PlatformInfo _platform;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Dio _dio;
  final NotificationPluginShow? _pluginShow;
  final NotificationPluginSchedule? _pluginSchedule;
  final NotificationPluginCancel? _pluginCancel;
  final Future<void> Function()? _initializer;
  final Future<bool> Function()? _permissionRequester;
  // Native (CS worker) notification taps come over this channel.
  static const MethodChannel _notifChannel = MethodChannel(
    'hutatsu/notifications',
  );
  bool _inited = false;

  /// iPhone/iPad (not tvOS, which Dart also reports as iOS).
  bool get _isIosPhone => _platform.isIos && !isAppleTv;

  Future<bool> get canShowAlerts async {
    // Best-effort like every tray path below: a throwing
    // plugin channel must not escape into the caller
    // (requestAlertPermission's fallback asks this again,
    // so the throw would only surface twice). Logged, not
    // silent; false is the honest fail-closed answer,
    // exactly like the absent/null values below.
    try {
      if (_platform.isAndroid) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.areNotificationsEnabled() ??
            false;
      }
      if (_isIosPhone) {
        final options = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.checkPermissions();
        return options?.isEnabled ?? false;
      }
      return false;
    } catch (e, st) {
      ErrorReporting.logError(
        'canShowAlerts failed: $e',
        st,
        context: 'notify',
      );
      return false;
    }
  }

  /// Ask for the OS notification permission just-in-time:
  /// only from an explicit user action that needs alerts
  /// (subscribing to a show / release), never from [init]
  /// or boot. Returns whether alerts can show afterwards;
  /// a denial is the caller's cue for the honest
  /// "allow notifications in settings" message. Already
  /// granted (or pre-Android-13, where there is no runtime
  /// permission) resolves without a prompt.
  Future<bool> requestAlertPermission() async {
    // A throwing plugin (missing activity, dead channel) must
    // not escape into the subscribe tap that asked: the honest
    // answer then is whatever the OS currently allows, and the
    // caller shows its allow-in-settings message.
    try {
      final requester = _permissionRequester;
      if (requester != null) return await requester();
      if (_platform.isAndroid) {
        final granted = await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
        return granted ?? await canShowAlerts;
      }
      if (_isIosPhone) {
        final granted = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
        return granted ?? await canShowAlerts;
      }
      return false;
    } catch (e, st) {
      // Not silent: a dead plugin channel must be diagnosable
      // from the log even though the tap itself survives.
      ErrorReporting.logError(
        'requestAlertPermission failed: $e',
        st,
        context: 'notify',
      );
      try {
        return await canShowAlerts;
      } catch (e2, st2) {
        ErrorReporting.logError(
          'requestAlertPermission fallback failed: $e2',
          st2,
          context: 'notify',
        );
        return false;
      }
    }
  }

  Future<void> init() async {
    if (_inited || !_platform.isMobile) return;
    // Best-effort like every tray path below: a throwing
    // plugin channel must not escape into boot (where the
    // catch-all would also skip the subscription sweep)
    // or into the detail subscribe/schedule tap after its
    // store write. Logged, not silent; _inited stays
    // false on failure so the next call retries.
    try {
      final initializer = _initializer;
      if (initializer != null) {
        await initializer();
        _inited = true;
        return;
      }
      // IK3: notification small icon is the monochrome silhouette of the
      // one Hutatsu mark (torii master, IK1), not the full-colour launcher
      // tile Android would flatten to a blob in the status bar.
      const android =
          AndroidInitializationSettings('@drawable/ic_launcher_torii_mono');
      // PushService owns the runtime permission request, so local notifications
      // do not request the same Android permission a second time.
      const darwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(android: android, iOS: darwin);
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: (r) =>
            openShowFromNotification(r.payload),
      );
      _inited = true;
    } catch (e, st) {
      ErrorReporting.logError('init failed: $e', st, context: 'notify');
    }
  }

  /// Wire notification taps and open the show if the app was launched by one.
  /// Call once the navigator is ready. Handles both notification kinds:
  ///   • Flutter-plugin (JS): init callback for live taps, launch-details here.
  ///   • Native worker (CS): the hutatsu/notifications channel — openShow for
  ///     live taps (onNewIntent), getInitialNotification for cold/back launch.
  Future<void> handleLaunch() async {
    if (!_platform.isAndroid && !_isIosPhone) return;
    // Best-effort: a throwing init/plugin channel must not
    // escape into the unawaited post-frame tap wiring, and
    // on Android it must not stop the native worker channel
    // below from being wired either — a dead plugin would
    // otherwise kill native taps for the whole session.
    // Logged, not silent, like requestAlertPermission.
    try {
      if (!_inited) await init();
      // Ronde 74: a tapped episode alert cold-launches the app; the
      // plugin's launch details carry the same payload Android uses.
      // Live taps arrive through the init callback above.
      final d = await _plugin.getNotificationAppLaunchDetails();
      if (d?.didNotificationLaunchApp ?? false) {
        await openShowFromNotification(d!.notificationResponse?.payload);
      }
    } catch (e, st) {
      ErrorReporting.logError(
        'handleLaunch plugin failed: $e',
        st,
        context: 'notify',
      );
    }
    if (_isIosPhone) return;
    // The native half below is the Android CloudStream worker's channel.
    _notifChannel.setMethodCallHandler((call) async {
      if (call.method == 'openShow') {
        // Fail-closed per argument: a mistyped/legacy
        // non-String native argument must no-op exactly
        // like a null payload (the router is null-safe),
        // never throw TypeError inside the handler and
        // lose the live tap as an error envelope.
        final arguments = call.arguments;
        await openShowFromNotification(
          arguments is String ? arguments : null,
        );
      }
    });
    try {
      final native = await _notifChannel.invokeMethod<String>(
        'getInitialNotification',
      );
      await openShowFromNotification(native);
    } catch (_) {}
  }

  /// Notify that [title] has a new episode ([episode]). [id] should be stable
  /// per-show so repeated alerts replace rather than stack. [payload] carries
  /// "sourceId|url" for tap handling.
  /// [reading] picks the wording and the channel: manga and novels get their
  /// own so they can be muted without silencing episode alerts, and so the text
  /// doesn't call a chapter an episode.
  /// Shows the alert, reporting honestly whether it reached
  /// the tray, exactly like [showAlertDigest]. True means
  /// terminal as before: shown, or a platform with no tray
  /// surface. False means an internal init/plugin failure
  /// swallowed below, so the caller must not treat the
  /// episode as alerted or persist its count.
  Future<bool> showNewEpisode({
    required EntityNumericId id,
    required String title,
    required int episode,
    String? payload,
    bool reading = false,
  }) async {
    if (!_platform.isAndroid && !_isIosPhone) return true;
    // Best-effort: a throwing init/plugin channel must not
    // escape into the subscription sweep, whose per-sub
    // catch would then skip the log/count writes after
    // this call and re-alert the same episode every
    // sweep. Logged, not silent, exactly like
    // showAlertDigest.
    try {
      if (!_inited) await init();
      final details = NotificationDetails(
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
        android: AndroidNotificationDetails(
          reading ? 'new_chapters' : 'new_episodes',
          reading ? 'New chapters' : 'New episodes',
          channelDescription: reading
              ? 'Alerts when a subscribed manga or novel has a new chapter'
              : 'Alerts when a subscribed show has a new episode available',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
      // The tray title is untrusted source text (sub.title):
      // same sanitize contract as the digest lines and InboxLog
      // rows, with the digest's generic label when nothing
      // displayable survives. Shown through the pluginShow seam
      // like showMessage so the display can be pinned in tests.
      final cleanTitle = InboxLog.sanitize(title);
      final shownTitle = cleanTitle.isEmpty
          ? (reading ? 'New chapter' : 'New episode')
          : cleanTitle;
      final body = '${reading ? 'Chapter' : 'Episode'} $episode is out';
      final pluginShow = _pluginShow;
      if (pluginShow != null) {
        await pluginShow(id, shownTitle, body, details, payload);
      } else {
        await _plugin.show(id, shownTitle, body, details, payload: payload);
      }
      return true;
    } catch (e, st) {
      ErrorReporting.logError(
        'showNewEpisode failed: $e',
        st,
        context: 'notify',
      );
      return false;
    }
  }

  /// Stable id for the alert digest, so a later sweep REPLACES the
  /// previous digest instead of stacking (audit B9).
  static const NotificationId _alertDigestNotifId = NotificationId(90002);

  /// Show one digest notification for a sweep's new episodes /
  /// chapters. [plan] is already gate-safe (profile, Kids,
  /// incognito, adult, redaction decided by [planAlertDigest]);
  /// an empty plan shows nothing. Android + iPhone like
  /// [showNewEpisode]; tvOS stays a no-op.
  /// Shows the digest, reporting honestly whether it reached
  /// the tray. True means terminal exactly as before: shown,
  /// an empty plan, or a platform with no tray surface. False
  /// means an internal init/plugin failure swallowed below, so
  /// the caller must not treat the collected alerts as shown.
  Future<bool> showAlertDigest(DigestPlan plan) async {
    if (plan.isEmpty) return true;
    if (!_platform.isAndroid && !_isIosPhone) return true;
    // Best-effort: a throwing init/plugin channel must not
    // escape into the sweep that emits the digest at its
    // end (counts already persisted, no try around the
    // call) — the throw would not show the digest either,
    // it would only surface as a sweep failure. Logged,
    // not silent, exactly like cancelReleaseAlert.
    try {
      if (!_inited) await init();
      const details = NotificationDetails(
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
        android: AndroidNotificationDetails(
          'new_episodes',
          'New episodes',
          channelDescription:
              'Alerts when a subscribed show has a new episode available',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
      // Line titles are untrusted source text. The planner
      // already sanitizes them, but a DigestPlan can also be
      // built without it, so display sanitizes again under
      // the same contract as the other tray titles — a no-op
      // for planner output, with the generic label when
      // nothing displayable survives. Shown through the
      // pluginShow seam like showNewEpisode/showMessage so
      // the display can be pinned in tests.
      String lineTitle(DigestLine line) {
        final clean = InboxLog.sanitize(line.title);
        if (clean.isNotEmpty) return clean;
        return line.reading ? 'New chapter' : 'New episode';
      }

      final body = [
        for (final line in plan.lines)
          '${lineTitle(line)} — ${line.reading ? 'Chapter' : 'Episode'} '
              '${line.number} is out',
        if (plan.overflow > 0) '+${plan.overflow} more',
      ].join('\n');
      final title = plan.total == 1
          ? '1 new release'
          : '${plan.total} new releases';
      final pluginShow = _pluginShow;
      if (pluginShow != null) {
        await pluginShow(_alertDigestNotifId, title, body, details, null);
      } else {
        await _plugin.show(_alertDigestNotifId, title, body, details);
      }
      return true;
    } catch (e, st) {
      ErrorReporting.logError(
        'showAlertDigest failed: $e',
        st,
        context: 'notify',
      );
      return false;
    }
  }

  /// Schedule a one-shot local alert for a release instant the user
  /// explicitly subscribed to on Detail. The instant is UTC end to end
  /// ([tz.UTC] location), so zone travel and DST never move it; Android
  /// uses inexact-while-idle rather than demanding the exact-alarm
  /// permission, so delivery may land minutes late — the UI copy says
  /// "at release", never a guaranteed second. Returns false when the
  /// platform has no such surface (tvOS/desktop) or the instant passed.
  Future<bool> scheduleReleaseAlert({
    required EntityNumericId id,
    required String title,
    required String body,
    required DateTime airsAtUtc,
    String? payload,
  }) async {
    if (!_platform.isAndroid && !_isIosPhone) return false;
    if (!airsAtUtc.toUtc().isAfter(DateTime.now().toUtc())) return false;
    // Best-effort: a throwing init/plugin channel must not
    // escape into the detail toggle (try/finally, no catch,
    // after the subscription row is already stored) — the
    // throw would not schedule the alert either, it would
    // only lose the toast and leak an error into onTap.
    // False is the honest answer, exactly like the
    // unsupported-platform and past-time gates above.
    // Logged, not silent, like showMessage.
    try {
      if (!_inited) await init();
      // init is best-effort now (siklus150): a failed init
      // must stay the honest false of siklus147, never a
      // scheduled-on-uninitialized-plugin true.
      if (!_inited) return false;
      const details = NotificationDetails(
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
        android: AndroidNotificationDetails(
          'release_schedule',
          'Release schedule',
          channelDescription:
              'Alerts at the release time of episodes you subscribed to',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
      // The title is untrusted source text (the caller only
      // trims it, or swaps in a generic label for adult rows):
      // display it under the same sanitize contract as the
      // digest and new-episode tray titles, so bidi/control/
      // zero-width disguises never reach the scheduled tray,
      // and a title that sanitizes to nothing falls back to
      // the app name instead of showing blank. The body is
      // caller l10n and is left exactly as given.
      final cleanTitle = InboxLog.sanitize(title);
      final shownTitle = cleanTitle.isEmpty ? 'Hutatsu' : cleanTitle;
      final pluginSchedule = _pluginSchedule;
      if (pluginSchedule != null) {
        await pluginSchedule(
          id,
          shownTitle,
          body,
          airsAtUtc.toUtc(),
          details,
          payload,
        );
      } else {
        await _plugin.zonedSchedule(
          id,
          shownTitle,
          body,
          tz.TZDateTime.from(airsAtUtc.toUtc(), tz.UTC),
          details,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      }
      return true;
    } catch (e, st) {
      ErrorReporting.logError(
        'scheduleReleaseAlert failed: $e',
        st,
        context: 'notify',
      );
      return false;
    }
  }

  /// Cancel a previously scheduled release alert (unsubscribe, or the
  /// schedule moved and is being replaced under the same id).
  Future<void> cancelReleaseAlert(EntityNumericId id) async {
    if (!_platform.isAndroid && !_isIosPhone) return;
    // Best-effort: a throwing init/plugin channel must not
    // escape into the unsubscribe tap or the profile-delete
    // purge loop — the throw would not cancel the alert
    // either, it would only stop the caller's remaining
    // work (toast, later rows, later purges). Logged, not
    // silent, exactly like requestAlertPermission.
    try {
      if (!_inited) await init();
      final pluginCancel = _pluginCancel;
      if (pluginCancel != null) {
        await pluginCancel(id);
      } else {
        await _plugin.cancel(id);
      }
    } catch (e, st) {
      ErrorReporting.logError(
        'cancelReleaseAlert failed: $e',
        st,
        context: 'notify',
      );
    }
  }

  /// Stable id for the "source updates available" notification, so a later check
  /// REPLACES the previous one instead of stacking.
  static const NotificationId _sourceUpdatesNotifId = NotificationId(90001);

  /// Notify that [count] installed sources have updates available. A no-op when
  /// [count] is 0. No payload — tapping just opens the app (the badges/Update
  /// buttons live on the Sources screen).
  Future<void> showSourceUpdates({required int count}) async {
    if (!_platform.isAndroid || count <= 0) return;
    // Best-effort: a throwing init/plugin channel must not
    // escape into the caller, exactly like showNewEpisode.
    // Logged, not silent.
    try {
      if (!_inited) await init();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'source_updates',
          'Source updates',
          channelDescription:
              'Alerts when installed sources have updates available',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      );
      // Static text, shown through the pluginShow seam like
      // the other tray paths so the display can be pinned
      // in tests; id, wording and channel are unchanged.
      final body = count == 1
          ? '1 source has an update'
          : '$count sources have updates';
      final pluginShow = _pluginShow;
      if (pluginShow != null) {
        await pluginShow(
          _sourceUpdatesNotifId,
          'Source updates available',
          body,
          details,
          null,
        );
      } else {
        await _plugin.show(
          _sourceUpdatesNotifId,
          'Source updates available',
          body,
          details,
        );
      }
    } catch (e, st) {
      ErrorReporting.logError(
        'showSourceUpdates failed: $e',
        st,
        context: 'notify',
      );
    }
  }

  /// Show a general announcement / push message. Used for FCM foreground
  /// messages, which Android does not display on its own (backgrounded ones the
  /// system draws itself, image included). [imageUrl], when set and reachable,
  /// renders as a big-picture notification; [payload] is optional tap data.
  ///
  /// [shouldShow] is the caller's live gate (push privacy):
  /// re-checked after init, after the image download, and
  /// immediately before the plugin show, so a profile switch
  /// to Kids/opt-out landing mid-download drops the display
  /// instead of surfacing it under the new profile.
  Future<void> showMessage({
    required EntityNumericId id,
    required String title,
    required String body,
    ImageUrl? imageUrl,
    String? payload,
    bool Function()? shouldShow,
  }) async {
    // iOS draws foreground pushes itself once
    // setForegroundNotificationPresentationOptions is set (see PushService),
    // so redrawing here would show every broadcast twice.
    if (!_platform.isAndroid) return;
    // Best-effort: a throwing gate/init/plugin channel
    // must not escape into the caller (home posts its
    // update message with no try around the call) — the
    // throw would not show the message either, it would
    // only surface as a caller failure. Logged, not
    // silent, exactly like showAlertDigest.
    try {
      if (shouldShow != null && !shouldShow()) return;
      if (!_inited) await init();
      if (shouldShow != null && !shouldShow()) return;
      StyleInformation? style;
      if (imageUrl != null && imageUrl.isNotEmpty) {
        final picture = await _downloadBitmap(WebUrl(imageUrl));
        if (picture != null) {
          style = BigPictureStyleInformation(
            picture,
            contentTitle: title,
            summaryText: body,
            hideExpandedLargeIcon: true,
          );
        }
      }
      if (shouldShow != null && !shouldShow()) return;
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'announcements',
          'Announcements',
          channelDescription: 'News and updates from Hutatsu',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: style,
        ),
      );
      final pluginShow = _pluginShow;
      if (pluginShow != null) {
        await pluginShow(id, title, body, details, payload);
      } else {
        await _plugin.show(id, title, body, details, payload: payload);
      }
    } catch (e, st) {
      ErrorReporting.logError(
        'showMessage failed: $e',
        st,
        context: 'notify',
      );
    }
  }

  /// Download a remote image into a temp file for a big-picture notification.
  /// Returns null on any failure so the notification still shows as text.
  ///
  /// The URL is payload-chosen, so every hop — the initial URL
  /// and each redirect target — must pass the public-https
  /// boundary ([isPublicHttpsUrl]) BEFORE it is requested.
  /// Redirects are followed manually (at most 3) for exactly
  /// that reason: Dio's automatic following would fetch a
  /// redirect to 169.254.169.254 or a LAN host before any
  /// after-the-fact check could refuse it.
  Future<FilePathAndroidBitmap?> _downloadBitmap(WebUrl url) async {
    try {
      var uri = Uri.tryParse(url);
      for (var hop = 0; hop <= 3; hop++) {
        if (uri == null || !isPublicHttpsUrl(uri)) return null;
        final res = await _dio.getUri<ResponseBody>(
          uri,
          options: Options(
            responseType: ResponseType.stream,
            receiveTimeout: const Duration(seconds: 10),
            sendTimeout: const Duration(seconds: 10),
            followRedirects: false,
            validateStatus: (status) =>
                status != null && status >= 200 && status < 400,
          ),
        );
        final status = res.statusCode ?? 0;
        if (status >= 300) {
          final location = res.headers.value('location');
          // Drain-cancel the redirect body before the next hop.
          await res.data?.stream.listen((_) {}).cancel();
          if (location == null || location.isEmpty) return null;
          uri = uri.resolve(location);
          continue;
        }
        final body = res.data;
        if (body == null) return null;
        // A big picture is not a file download: stream with a
        // hard cap and abort past it, instead of buffering an
        // unbounded payload into memory and temp.
        final bytes = <int>[];
        await for (final chunk in body.stream) {
          bytes.addAll(chunk);
          if (bytes.length > 8 * 1024 * 1024) return null;
        }
        if (bytes.isEmpty) return null;
        final file = File(
          '${Directory.systemTemp.path}/notif_${url.hashCode}.img',
        );
        await file.writeAsBytes(bytes);
        return FilePathAndroidBitmap(file.path);
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
