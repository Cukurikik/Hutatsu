import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:flutter/services.dart' show MissingPluginException, PlatformException;

import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';

/// Host seam for the `app_badge_plus` launcher-icon badge plugin.
///
/// The badge is a single number on the app icon, visible to anyone who
/// can see the home screen, so this seam is deliberately narrow:
///
/// - The count comes only from real local data: the injected
///   [AppBadgeService.unseenCount] reader, wired in DI to
///   `AnnouncementStore.unseenCount()` (the same unseen notifications
///   list behind the in-app bell). There is no API here that accepts a
///   title, body, or any media detail, so an adult or Kids title can
///   never leak through the badge — only a capped integer crosses.
/// - The gate is checked on every sync. Identity not loaded, an empty
///   profile scope, a Kids profile, incognito, or unseen items that
///   may include adult content while the 18+ toggle is off all
///   SUPPRESS the badge totally (clear it), rather than showing a
///   count whose composition the current profile must not see.
/// - A profile-scope change clears the previous profile's badge
///   before anything new is applied, and [clearForLogout] /
///   [clearForProfileChange] give logout/profile surfaces an explicit
///   clear. If that clear fails, no new positive count is applied.
/// - The count is capped at [AppBadgeService.maxBadgeCount] (99, what
///   Samsung/Huawei launchers render as "99+"); negative or unknown
///   counts fail closed to a clear, never to a guessed number.
/// - Unsupported platforms (tvOS — the plugin declares no tvOS
///   platform — Windows, Linux, anything else) are an honest recorded
///   no-op: the platform channel is never touched and the outcome
///   says [AppBadgeOutcome.unsupportedPlatform], not success.
/// - This seam never requests notification/badge permission. Push
///   permission stays owned by PushService and local notifications
///   keep `requestBadgePermission: false`; on iOS a badge set without
///   badge authorization may silently not appear, which is one more
///   reason the outcome is "requested", never "shown".
///
/// The package itself is not trusted blindly:
///
/// - Its Android `isSupported()` has a side effect — it calls
///   `updateBadge(0)` while probing, erasing the current badge — and
///   it reports supported on MIUI/HyperOS launchers whose
///   `updateBadge` is an empty no-op in 1.4.0. This seam therefore
///   never calls `isSupported()` and never claims the launcher
///   displayed anything: Android `updateBadge` swallows launcher
///   errors natively and replies success regardless, so
///   [AppBadgeOutcome.requested] means exactly "handed to the
///   platform, display unverified".
/// - Android support is per-launcher (Samsung/Huawei/Sony/... badge
///   broadcasts and providers; Pixel/Nexus launchers show only
///   notification dots and ignore counts). The plugin's manifest adds
///   launcher badge permissions plus POST_NOTIFICATIONS, which the
///   app already declares; no runtime permission is requested here.
///
/// Registered lazily in DI and not yet wired into a production
/// surface: nothing calls [sync] at boot/logout yet, so app behaviour
/// does not change until a gated surface adopts it explicitly.
class AppBadgeGateContext {
  const AppBadgeGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
    required this.unseenMayIncludeAdultContent,
    required this.profileScope,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  /// Explicit 18+ toggle on an adult profile.
  final bool adultToggle18;

  /// Whether the unseen list may contain adult-content alerts (for
  /// example a new-episode alert for an adult title). The store does
  /// not partition unseen items by adult flag, so when this is true
  /// and [adultToggle18] is off the whole badge is suppressed rather
  /// than showing a count that partly reflects hidden content. A
  /// host that cannot prove otherwise must pass true.
  final bool unseenMayIncludeAdultContent;

  /// Opaque host identifier for the active account/profile. Kept in
  /// memory only, never logged; an empty scope is treated as
  /// identity not loaded.
  final String profileScope;
}

/// What one badge operation actually did. Honest by construction:
/// [requested] is not "shown" (see the class doc).
enum AppBadgeOutcome {
  /// A positive capped count was handed to the platform plugin.
  /// Whether the launcher displays it is unverified.
  requested,

  /// A clear (count 0) was handed to the platform plugin.
  cleared,

  /// The gate suppressed the badge; see [AppBadgeResult.suppression].
  /// A clear was handed to the platform unless the badge was already
  /// known clear for this scope.
  suppressed,

  /// Same scope and count already requested; no platform call made.
  unchanged,

  /// tvOS/Windows/Linux/other: no platform call, nothing claimed.
  unsupportedPlatform,

  /// The unseen-count reader returned null, a negative value, or
  /// threw. The badge was cleared fail-closed instead of guessing.
  unknownCountCleared,

  /// The platform call threw (missing plugin, platform error, ...).
  /// Recorded, never reported as success; a later sync retries.
  failed,

  /// The service was disposed; no platform call was made.
  disposed,
}

/// Why the gate suppressed the badge.
enum AppBadgeSuppression {
  identityNotLoaded,
  kidsProfile,
  incognito,
  adultContentHidden,
}

/// Result of one badge operation. Carries no title, scope, or media
/// detail; [logSummary] is safe to log verbatim.
class AppBadgeResult {
  const AppBadgeResult({
    required this.outcome,
    required this.requestedCount,
    this.suppression,
    this.capped = false,
    this.error,
  });

  final AppBadgeOutcome outcome;

  /// The count handed to the platform (0 for a clear), or the count
  /// that would have been handed over when the platform was
  /// unsupported/disposed. Always within 0..99.
  final int requestedCount;

  final AppBadgeSuppression? suppression;

  /// True when the real unseen count exceeded the 99 cap.
  final bool capped;

  /// The platform/reader error behind [AppBadgeOutcome.failed] or
  /// [AppBadgeOutcome.unknownCountCleared], for diagnostics. Never
  /// put this in a user-facing string.
  final Object? error;

  String get logSummary =>
      'appBadge outcome=${outcome.name} count=$requestedCount'
      '${suppression == null ? '' : ' suppression=${suppression!.name}'}'
      '${capped ? ' capped=true' : ''}';
}

/// Hands a capped count (0 = clear) to the platform badge plugin.
typedef AppBadgePlatformUpdate = Future<void> Function(int count);

/// Reads the real unseen-notification count, or null when it is not
/// known yet (store not open / not registered).
typedef AppBadgeUnseenCountReader = int? Function();

class AppBadgeService {
  AppBadgeService({
    required AppBadgeUnseenCountReader unseenCount,
    AppBadgePlatformUpdate? platformUpdate,
    PlatformInfo? platform,
    bool Function()? isAppleTvDevice,
  }) : _unseenCount = unseenCount,
       _platformUpdate = platformUpdate ?? AppBadgePlus.updateBadge,
       _platform = platform ?? PlatformInfo.system(),
       _isAppleTvDevice = isAppleTvDevice ?? (() => isAppleTv);

  /// Launcher badges render at most two digits ("99+"); anything
  /// above is capped so the number stays a count, not a fingerprint
  /// of exactly how much unseen content exists.
  static const int maxBadgeCount = 99;

  final AppBadgeUnseenCountReader _unseenCount;
  final AppBadgePlatformUpdate _platformUpdate;
  final PlatformInfo _platform;
  final bool Function() _isAppleTvDevice;

  /// Serializes operations so a clear and a sync can never race and
  /// leave a stale profile's count on the icon.
  Future<void> _queue = Future<void>.value();

  bool _disposed = false;
  String? _lastScope;
  int? _lastRequestedCount;
  AppBadgeResult? _lastResult;

  /// The most recent completed operation, for honest diagnostics.
  AppBadgeResult? get lastResult => _lastResult;

  /// Android, iPhone/iPad, and macOS are the platforms the plugin
  /// declares. tvOS reports as iOS in Dart but has no plugin
  /// registration, so it is excluded explicitly.
  bool get _platformSupported =>
      _platform.isAndroid ||
      (_platform.isIos && !_isAppleTvDevice()) ||
      _platform.os == PlatformOs.macos;

  /// Sync the badge from the real unseen count under [gate].
  ///
  /// [force] re-hands the count to the platform even when the same
  /// scope+count was already requested (for example after the app
  /// returns to the foreground and a launcher may have dropped it).
  Future<AppBadgeResult> sync(
    AppBadgeGateContext gate, {
    bool force = false,
  }) {
    return _enqueue(() => _sync(gate, force: force));
  }

  /// Clear the badge because the account signed out. The next sync
  /// starts from no scope, so a different account never inherits
  /// this count even if it happens to have the same unseen total.
  Future<AppBadgeResult> clearForLogout() =>
      _enqueue(() => _clearExplicit());

  /// Clear the badge because the active profile is changing. The
  /// next [sync] under the new scope applies only that profile's
  /// own gated count.
  Future<AppBadgeResult> clearForProfileChange() =>
      _enqueue(() => _clearExplicit());

  /// Stop accepting operations. Does not touch the platform: a
  /// disposed service must not race the surface replacing it, so a
  /// host that wants the icon cleared must await
  /// [clearForLogout]/[clearForProfileChange] before disposing.
  void dispose() {
    _disposed = true;
  }

  Future<AppBadgeResult> _enqueue(
    Future<AppBadgeResult> Function() operation,
  ) {
    final result = _queue.then((_) async {
      final AppBadgeResult r;
      try {
        r = await operation();
      } catch (e) {
        // Defensive: every expected failure is already an outcome,
        // but an unexpected throw must still fail closed as a
        // recorded failure, never escape as a crash or a success.
        _lastRequestedCount = null;
        final failed = AppBadgeResult(
          outcome: AppBadgeOutcome.failed,
          requestedCount: 0,
          error: e,
        );
        _lastResult = failed;
        return failed;
      }
      _lastResult = r;
      return r;
    });
    // Keep the chain alive after a failure; the failure itself is
    // reported through the returned future/result, not swallowed.
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  AppBadgeSuppression? _suppressionFor(AppBadgeGateContext gate) {
    if (!gate.identityLoaded || gate.profileScope.trim().isEmpty) {
      return AppBadgeSuppression.identityNotLoaded;
    }
    if (gate.isKids) return AppBadgeSuppression.kidsProfile;
    if (gate.isIncognito) return AppBadgeSuppression.incognito;
    if (gate.unseenMayIncludeAdultContent && !gate.adultToggle18) {
      return AppBadgeSuppression.adultContentHidden;
    }
    return null;
  }

  Future<AppBadgeResult> _sync(
    AppBadgeGateContext gate, {
    required bool force,
  }) async {
    if (_disposed) {
      return const AppBadgeResult(
        outcome: AppBadgeOutcome.disposed,
        requestedCount: 0,
      );
    }
    final scope = gate.profileScope.trim();
    final suppression = _suppressionFor(gate);

    if (!_platformSupported) {
      // Honest no-op. Scope is still tracked so a later supported
      // platform/process never dedupes against a count that was
      // never actually handed over.
      _lastScope = scope.isEmpty ? null : scope;
      _lastRequestedCount = null;
      return AppBadgeResult(
        outcome: AppBadgeOutcome.unsupportedPlatform,
        requestedCount: 0,
        suppression: suppression,
      );
    }

    // Profile/account change: the previous scope's count must leave
    // the icon before this scope is evaluated, whatever the new
    // gate decides. A failed clear blocks any new positive count.
    if (_lastScope != null && _lastScope != scope) {
      final clearError = await _tryPlatformUpdate(0);
      if (clearError != null) {
        _lastRequestedCount = null;
        return AppBadgeResult(
          outcome: AppBadgeOutcome.failed,
          requestedCount: 0,
          error: clearError,
        );
      }
      _lastRequestedCount = 0;
    }
    _lastScope = scope.isEmpty ? null : scope;

    if (suppression != null) {
      if (_lastRequestedCount == 0 && !force) {
        return AppBadgeResult(
          outcome: AppBadgeOutcome.suppressed,
          requestedCount: 0,
          suppression: suppression,
        );
      }
      final error = await _tryPlatformUpdate(0);
      if (error != null) {
        _lastRequestedCount = null;
        return AppBadgeResult(
          outcome: AppBadgeOutcome.failed,
          requestedCount: 0,
          suppression: suppression,
          error: error,
        );
      }
      _lastRequestedCount = 0;
      return AppBadgeResult(
        outcome: AppBadgeOutcome.suppressed,
        requestedCount: 0,
        suppression: suppression,
      );
    }

    final int? unseen;
    try {
      unseen = _unseenCount();
    } catch (e) {
      return _unknownCount(e);
    }
    if (unseen == null || unseen < 0) {
      return _unknownCount(
        StateError('unseen count unknown or negative'),
      );
    }

    final capped = unseen > maxBadgeCount;
    final count = capped ? maxBadgeCount : unseen;
    if (!force && _lastRequestedCount == count) {
      return AppBadgeResult(
        outcome: AppBadgeOutcome.unchanged,
        requestedCount: count,
        capped: capped,
      );
    }
    final error = await _tryPlatformUpdate(count);
    if (error != null) {
      // Unknown platform state: forget the dedupe record so the
      // next sync retries instead of claiming unchanged.
      _lastRequestedCount = null;
      return AppBadgeResult(
        outcome: AppBadgeOutcome.failed,
        requestedCount: count,
        capped: capped,
        error: error,
      );
    }
    _lastRequestedCount = count;
    return AppBadgeResult(
      outcome: count == 0
          ? AppBadgeOutcome.cleared
          : AppBadgeOutcome.requested,
      requestedCount: count,
      capped: capped,
    );
  }

  Future<AppBadgeResult> _unknownCount(Object error) async {
    final clearError = await _tryPlatformUpdate(0);
    if (clearError != null) {
      _lastRequestedCount = null;
      return AppBadgeResult(
        outcome: AppBadgeOutcome.failed,
        requestedCount: 0,
        error: clearError,
      );
    }
    _lastRequestedCount = 0;
    return AppBadgeResult(
      outcome: AppBadgeOutcome.unknownCountCleared,
      requestedCount: 0,
      error: error,
    );
  }

  Future<AppBadgeResult> _clearExplicit() async {
    if (_disposed) {
      return const AppBadgeResult(
        outcome: AppBadgeOutcome.disposed,
        requestedCount: 0,
      );
    }
    _lastScope = null;
    if (!_platformSupported) {
      _lastRequestedCount = null;
      return const AppBadgeResult(
        outcome: AppBadgeOutcome.unsupportedPlatform,
        requestedCount: 0,
      );
    }
    final error = await _tryPlatformUpdate(0);
    if (error != null) {
      _lastRequestedCount = null;
      return AppBadgeResult(
        outcome: AppBadgeOutcome.failed,
        requestedCount: 0,
        error: error,
      );
    }
    _lastRequestedCount = 0;
    return const AppBadgeResult(
      outcome: AppBadgeOutcome.cleared,
      requestedCount: 0,
    );
  }

  /// Returns null on platform success, the error otherwise. A
  /// missing plugin (unregistered platform build) is a failure like
  /// any other, never a silent success.
  Future<Object?> _tryPlatformUpdate(int count) async {
    try {
      await _platformUpdate(count);
      return null;
    } on MissingPluginException catch (e) {
      return e;
    } on PlatformException catch (e) {
      return e;
    } catch (e) {
      return e;
    }
  }
}
