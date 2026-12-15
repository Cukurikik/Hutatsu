import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

/// Thin wrapper over Firebase Analytics.
///
/// [enabled] is flipped on only after `Firebase.initializeApp()` succeeds, so
/// every call is a safe no-op when Firebase isn't configured — a build without
/// `google-services.json`, or an iOS build without `GoogleService-Info.plist`.
/// Nothing here can crash the app or block a user action.
class Analytics {
  Analytics._();

  static bool enabled = false;

  static NavigatorObserver? _observer;

  /// NavigatorObserver that auto-logs a `screen_view` on every route push.
  ///
  /// Building the real observer touches `FirebaseAnalytics.instance`, which
  /// THROWS `[core/no-app]` when Firebase isn't initialized — so we fall back to
  /// a plain no-op observer instead of crashing during the MaterialApp build.
  static NavigatorObserver get observer {
    if (_observer != null) return _observer!;
    try {
      return _observer = FirebaseAnalyticsObserver(
        analytics: FirebaseAnalytics.instance,
      );
    } catch (_) {
      // Deliberately NOT cached: caching the no-op fallback would keep
      // screen_view dead for the whole session even if Firebase init
      // succeeds on a boot retry after this first access. The next
      // access re-checks and upgrades to the real observer.
      return NavigatorObserver();
    }
  }

  /// Log a custom event (e.g. `Analytics.log('video_play', {'source': 'anilist'})`).
  static Future<void> log(String name, [Map<String, Object>? params]) async {
    if (!enabled) return;
    try {
      await FirebaseAnalytics.instance.logEvent(name: name, parameters: params);
    } catch (e) {
      if (kDebugMode) ErrorReporting.debug('logEvent($name) failed: $e', context: 'analytics');
    }
  }
}
