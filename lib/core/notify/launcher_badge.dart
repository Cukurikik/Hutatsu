import 'dart:async';

import 'package:app_badge_plus/app_badge_plus.dart';

/// Launcher icon badge wiring (audit skills B2).
///
/// The count is the same unseen-notification total behind the in-app
/// bell ([AnnouncementStore.unseenCount] via its summary), capped at
/// [launcherBadgeCap]. The badge is a public surface — anyone holding
/// the phone sees it — so the gate is fail-closed and total, never
/// partial:
///
/// - identity not loaded yet, a Kids profile, or incognito: badge
///   cleared (0), whatever the unseen total is;
/// - any unseen content alert (new episode/chapter, push, or an
///   unknown type — its adult status is not recorded, so it counts
///   as unknown) while the explicit 18+ toggles are off: badge
///   cleared as a whole, not reduced to the "safe" remainder;
/// - profile switch, logout and account change clear first, then
///   rebuild under the new identity's gate (wired in the injector).
///
/// No notification permission is requested for the badge, and nothing
/// here logs: no titles, no identity, not even the count. A platform
/// that cannot show a badge (many Android launchers, TV) simply
/// ignores the update; failures are swallowed and the next refresh
/// retries because the last-sent signature is forgotten.
const int launcherBadgeCap = 99;

/// Fresh gate facts, read live at refresh time. Defaults are the
/// closed state so a forgotten field can never open the badge.
class LauncherBadgeGate {
  const LauncherBadgeGate({
    this.supported = false,
    this.identityLoaded = false,
    this.isKids = false,
    this.incognito = false,
    this.adultContentEnabled = false,
  });

  /// False on surfaces with no launcher badge (TV). Still resolves
  /// to 0 so a stale badge from another surface is cleared.
  final bool supported;
  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// The explicit 18+ toggles. Content alerts carry no adult flag,
  /// so unknown status needs the toggles on before their existence
  /// may be counted on the home screen.
  final bool adultContentEnabled;
}

/// The unseen total plus whether any unseen row is a content alert
/// of unknown adult status. Titles never leave the store.
typedef LauncherBadgeSummary = ({int unseenTotal, bool hasUnseenContentAlert});

/// Pure resolution: gate + summary -> the exact badge number.
int resolveLauncherBadgeCount(
  LauncherBadgeGate gate,
  LauncherBadgeSummary summary,
) {
  if (!gate.supported ||
      !gate.identityLoaded ||
      gate.isKids ||
      gate.incognito) {
    return 0;
  }
  if (summary.hasUnseenContentAlert && !gate.adultContentEnabled) {
    return 0;
  }
  if (summary.unseenTotal <= 0) return 0;
  return summary.unseenTotal > launcherBadgeCap
      ? launcherBadgeCap
      : summary.unseenTotal;
}

/// Applies one badge number to the platform. Injectable for tests.
typedef LauncherBadgeSender = Future<void> Function(int count);

class LauncherBadgeService {
  LauncherBadgeService({
    required LauncherBadgeGate Function() gate,
    required LauncherBadgeSummary Function() summary,
    required LauncherBadgeSender sender,
  })  : _gate = gate,
        _summary = summary,
        _sender = sender;

  /// Production service over app_badge_plus (pinned exact 1.4.0,
  /// MIT). Constructing it touches no platform channel. The sender
  /// never requests notification permission: where the platform or
  /// launcher cannot show a badge without it, the update is simply
  /// not visible and nothing prompts.
  factory LauncherBadgeService.production({
    required LauncherBadgeGate Function() gate,
    required LauncherBadgeSummary Function() summary,
  }) {
    return LauncherBadgeService(
      gate: gate,
      summary: summary,
      sender: (count) => AppBadgePlus.updateBadge(count),
    );
  }

  final LauncherBadgeGate Function() _gate;
  final LauncherBadgeSummary Function() _summary;
  final LauncherBadgeSender _sender;

  /// Serializes applies so a clear issued during an in-flight
  /// refresh can never be overwritten by that refresh landing late.
  Future<void> _queue = Future<void>.value();

  /// Last number the platform accepted; null = unknown (launch, or
  /// the last apply failed), so the next refresh always sends.
  int? _lastSent;

  /// Recompute from the live gate + summary and apply. The facts
  /// are read when the queued apply runs, not when it is queued, so
  /// a burst of triggers converges on the newest state.
  Future<void> refresh() => _enqueue(() {
        final LauncherBadgeGate gate;
        final LauncherBadgeSummary summary;
        try {
          gate = _gate();
          summary = _summary();
        } catch (_) {
          // A gate/summary that cannot answer fails closed.
          return 0;
        }
        return resolveLauncherBadgeCount(gate, summary);
      });

  /// Force the badge to 0 regardless of gate/summary (launch
  /// reconciliation, incognito on, identity transition).
  Future<void> clearNow() => _enqueue(() => 0);

  /// Clear first, then rebuild under the current gate. Used on
  /// profile switch / logout / account change so the previous
  /// identity's number never survives into the next one, even if
  /// the rebuild itself then fails.
  Future<void> clearAndRefresh() async {
    await clearNow();
    await refresh();
  }

  Future<void> _enqueue(int Function() resolve) {
    final run = _queue.then((_) async {
      final count = resolve();
      if (count == _lastSent) return;
      try {
        await _sender(count);
        _lastSent = count;
      } catch (_) {
        // Unsupported launcher/platform or a badge the OS refuses:
        // stay silent, forget the signature, retry on next refresh.
        _lastSent = null;
      }
    });
    // Keep the chain alive even if one apply somehow throws.
    _queue = run.catchError((_) {});
    return run;
  }
}
