import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../privacy/incognito_mode.dart';
import 'app_logger.dart';

/// Crash reporting, behind explicit consent (D12).
///
/// Collection is OFF by default — including on installs that predate
/// the consent switch — and only turns on when the current
/// owner+profile opts in on the support page
/// (`SupportStore.crashConsent`, applied via [applyConsent] from the
/// injector's identity/incognito/consent listeners). Incognito always
/// pauses collection and drops breadcrumbs, whatever the stored
/// consent says. No consent on file = nothing is collected, ever.
///
/// Every call is safe to make before (or without) Firebase: a build
/// with no `google-services.json`, a device with no Play Services, or
/// a debug run all leave reporting off and every method a no-op.
/// Nothing here may ever be the reason the app fails to start.
///
/// Why it exists: a crash took the process with it, so the in-app log
/// never got to say what happened, and the only evidence was a screen
/// recording of the app disappearing. Crashlytics catches the ones
/// the Dart logger cannot see — native signals and uncaught platform
/// exceptions included.
///
/// It pairs with [AppLogger] rather than replacing it: this says WHAT
/// crashed, the log says what the app was doing before.
class CrashReports {
  CrashReports._();

  /// Firebase finished initialising, so the SDK can be told the
  /// collection state. Consent may arrive before or after this.
  static bool _firebaseReady = false;

  /// The current identity's explicit opt-in, as last applied.
  /// Fail-closed: starts false, and [applyConsent] is the only way in.
  static bool _consented = false;

  /// Collection is actually live right now.
  static bool _on = false;

  /// True once reporting is live. Read by tests and by anything that
  /// wants to avoid building a report nobody will send.
  static bool get enabled => _on;

  /// The last applied consent (before incognito/debug/Firebase
  /// gating). Read by tests.
  static bool get consented => _consented;

  /// Call after `Firebase.initializeApp()` succeeds. This does NOT
  /// turn collection on by itself any more (D12): it only marks the
  /// SDK reachable, then applies whatever consent is on file.
  ///
  /// Off in debug: a crash while developing is already on the
  /// console, and filling the dashboard with them buries the real
  /// ones from real users.
  static Future<void> enable() async {
    _firebaseReady = true;
    await _syncCollection();
  }

  /// Applies the current identity's consent choice. Called when the
  /// identity loads/changes, when incognito flips, and when the
  /// support-page switch changes — so a profile that never consented
  /// stops collection the moment it becomes active.
  static Future<void> applyConsent(bool consented) async {
    _consented = consented;
    await _syncCollection();
  }

  /// Stops reporting and forgets the applied consent.
  static Future<void> disable() async {
    _consented = false;
    await _syncCollection();
  }

  static Future<void> _syncCollection() async {
    final want = _consented && !IncognitoMode.on && !kDebugMode;
    if (!_firebaseReady) {
      _on = false;
      return;
    }
    try {
      await FirebaseCrashlytics.instance
          .setCrashlyticsCollectionEnabled(want);
      _on = want;
    } catch (_) {
      _on = false;
    }
  }

  static bool get _live => _on && !IncognitoMode.on;

  /// Records [error]. [fatal] marks the ones that ended the app,
  /// which is what the crash-free-users figure counts.
  ///
  /// The message is redacted with the same rule the shared log uses:
  /// error strings routinely carry a source URL, and its path/query
  /// (title slug, token) must never sit in a third-party dashboard.
  static void record(Object error, StackTrace? stack, {bool fatal = false}) {
    if (!_live) return;
    try {
      FirebaseCrashlytics.instance.recordError(
        AppLogger.redact(error.toString()),
        stack,
        fatal: fatal,
      );
    } catch (_) {
      /* reporting a crash must never cause one */
    }
  }

  /// A short label for what the app was doing, attached to whatever
  /// crashes next. Crashlytics keeps the last 64; it is a breadcrumb
  /// trail, not a log. Only `Observability` may call this, with its
  /// closed allowlist values.
  static void note(String message) {
    if (!_live) return;
    try {
      FirebaseCrashlytics.instance.log(AppLogger.redact(message));
    } catch (_) {
      /* best effort */
    }
  }

  /// Context that makes an issue list readable at a glance. Keys are
  /// capped at 64 by Crashlytics, so use few and keep them stable.
  /// Only `Observability` may call this, with its four approved keys.
  ///
  /// Never an account, an email or an id: an issue can sit in the
  /// dashboard for months, and nothing here should trace back to a
  /// person.
  static void setKey(String key, Object value) {
    if (!_live) return;
    try {
      FirebaseCrashlytics.instance.setCustomKey(
        key,
        AppLogger.redact(value.toString()),
      );
    } catch (_) {
      /* best effort */
    }
  }
}
