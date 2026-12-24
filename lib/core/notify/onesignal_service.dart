import 'dart:async';

import 'package:onesignal_flutter/onesignal_flutter.dart';

import '../logging/error_reporting.dart';

/// Public OneSignal app id for "Hutatsu App" (owner, 23 Des 2026).
///
/// This id is public by design: it ships in every OneSignal client
/// and identifies the app, nothing more. No secret, REST API key or
/// dashboard credential belongs in the app, and none is here — the
/// single definition below is the only copy in lib/ (pinned by
/// test/core/notify/onesignal_service_test.dart).
const String hutatsuOneSignalAppId = '501f9d52-2cb5-44d3-9ae0-17e51afbe55f';

/// SDK initialize seam, injectable so tests can fail, hang or record
/// the call without a platform channel.
typedef OneSignalInitializeSdk = Future<void> Function(String appId);

/// SDK permission seam. Kept separate from initialize on purpose:
/// boot init must never prompt (see [OneSignalPushService]).
typedef OneSignalRequestPermissionSdk = Future<bool> Function();

/// OneSignal push registration seam (owner-approved 23 Des 2026).
///
/// Boot contract, deliberately narrow:
///
/// - [initialize] is fire-and-forget from boot: bounded by a
///   timeout, never throws, and a failure is an honest degraded log
///   line only. It never blocks boot or Home, never opens a
///   Retry/Continue gate, and never requests notification
///   permission — a fresh install sees no prompt from this seam.
/// - Permission is requested only through [requestPermissionOptIn],
///   which nothing calls automatically. A future settings/opt-in
///   surface is the wajar context for that prompt; until one exists
///   the prompt simply does not happen, and on Android 13+ the
///   subscription stays unpermissioned until the user opts in.
/// - The plugin ships Android/iOS only. On tvOS/desktop the
///   platform channel is missing and initialize degrades to the
///   log line instead of touching anything else.
/// - Push cannot reach a device yet: the OneSignal dashboard app
///   has no FCM/APNs platform configured (verified 23 Des 2026,
///   players 0). Until the owner uploads the Firebase service
///   account JSON (Android) / APNs key (iOS) in the dashboard and
///   a build with this SDK is installed, initialize registers
///   nothing deliverable. The native Android SDK pulls FCM in
///   transitively; no new google-services plugin or Gradle config
///   is added here.
class OneSignalPushService {
  OneSignalPushService({
    OneSignalInitializeSdk? initializeSdk,
    OneSignalRequestPermissionSdk? requestPermissionSdk,
    void Function(String message)? log,
    this.timeout = const Duration(seconds: 8),
  }) : _initializeSdk = initializeSdk ?? _defaultInitialize,
       _requestPermissionSdk =
           requestPermissionSdk ?? _defaultRequestPermission,
       _log = log ?? ErrorReporting.info;

  /// The instance boot fires; tests build their own with fakes.
  static final OneSignalPushService instance = OneSignalPushService();

  final OneSignalInitializeSdk _initializeSdk;
  final OneSignalRequestPermissionSdk _requestPermissionSdk;
  final void Function(String message) _log;

  /// Bound on the SDK initialize call so a hung platform channel
  /// can never hold boot (boot does not await this at all; the
  /// bound keeps the background future itself honest).
  final Duration timeout;

  bool _initialized = false;

  /// Whether the SDK initialize call landed. False is the honest
  /// degraded state, not a boot failure.
  bool get initialized => _initialized;

  static Future<void> _defaultInitialize(String appId) =>
      OneSignal.initialize(appId);

  static Future<bool> _defaultRequestPermission() =>
      OneSignal.Notifications.requestPermission(false);

  /// Registers with OneSignal. Returns true when the SDK accepted
  /// the initialize call; false (degraded, logged) on any error or
  /// timeout. Idempotent after success; a failed attempt may be
  /// retried by a later explicit call. Never requests permission.
  Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      await _initializeSdk(hutatsuOneSignalAppId).timeout(timeout);
      _initialized = true;
      _log('[onesignal] initialized (permission not requested)');
      return true;
    } catch (e) {
      _log('[onesignal] degraded: initialize failed: $e');
      return false;
    }
  }

  /// Explicit opt-in permission request. Nothing in boot calls
  /// this; only a user-facing opt-in surface may. Never throws.
  Future<bool> requestPermissionOptIn() async {
    try {
      return await _requestPermissionSdk().timeout(timeout);
    } catch (e) {
      _log('[onesignal] degraded: permission request failed: $e');
      return false;
    }
  }
}
