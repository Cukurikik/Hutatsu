import 'dart:async';

import 'package:wakelock_plus/wakelock_plus.dart';

/// Platform toggle behind [WakelockCoordinator]; injectable for tests.
typedef WakelockBackend = Future<void> Function(bool enable);

Future<void> _platformWakelock(bool enable) =>
    enable ? WakelockPlus.enable() : WakelockPlus.disable();

/// Single owner of the global screen wake-lock (P6 battery audit).
///
/// Before this, five surfaces (phone player, DRM player, TV Exo player,
/// manga reader, novel reader) toggled the process-global
/// `WakelockPlus.enable/disable` directly. The lock is not refcounted by
/// the plugin, so whichever surface paused or closed first switched the
/// screen off under every other surface still holding it — closing a
/// reader over a playing video, or pausing the player under an open
/// reader, dropped keep-awake for both.
///
/// Owners are per-instance tokens: a surface acquires/releases only its
/// own token, and the platform lock toggles solely on the 0<->1 owner
/// transition. Platform failures are best-effort (a missing channel in
/// tests/desktop must never crash playback); a failed toggle leaves the
/// platform state mismatched on purpose so the next acquire/release
/// retries instead of believing a lock that was never taken.
class WakelockCoordinator {
  WakelockCoordinator({WakelockBackend backend = _platformWakelock})
      : _backend = backend;

  static final WakelockCoordinator instance = WakelockCoordinator();

  final WakelockBackend _backend;
  final Set<Object> _owners = <Object>{};
  bool _platformOn = false;
  Future<void> _tail = Future<void>.value();

  /// Owners currently holding the lock (diagnostics/tests).
  int get ownerCount => _owners.length;

  /// Whether any owner wants the screen kept awake.
  bool get isHeld => _owners.isNotEmpty;

  /// Completes when every queued platform toggle has settled.
  Future<void> get settled => _tail;

  void acquire(Object owner) {
    _owners.add(owner);
    _sync();
  }

  void release(Object owner) {
    _owners.remove(owner);
    _sync();
  }

  /// Idempotent acquire/release for state-driven owners (playing/paused,
  /// pref on/off): safe to call on every state tick.
  void setHeld(Object owner, bool held) {
    if (held) {
      acquire(owner);
    } else {
      release(owner);
    }
  }

  void _sync() {
    // Serialize toggles: an enable racing a disable must land in call
    // order, and each step re-reads the desired state so a burst of
    // acquire/release collapses to at most one platform call.
    _tail = _tail.then((_) async {
      final want = _owners.isNotEmpty;
      if (want == _platformOn) return;
      try {
        await _backend(want);
        _platformOn = want;
      } catch (_) {
        // Best-effort: keep _platformOn stale so the next owner change
        // retries the toggle instead of assuming it landed.
      }
    });
    unawaited(_tail);
  }
}
