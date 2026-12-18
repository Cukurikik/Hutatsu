import 'dart:async';

import 'package:flutter/foundation.dart';

import '../async/serial_queue.dart';

/// Why a profile-cache purge was requested. The reason is
/// diagnostic only; every reason purges the same unpartitioned
/// caches and blocks partitioned-cache reads until it lands.
enum ProfileCachePurgeReason {
  profileSwitch,
  identityTransition,
  kidsOrIncognito,
  incognitoExit,
  logout,
}

/// Outcome of one purge. [clean] is true only when every step
/// completed; a failed step is named in [failures] and the
/// gate stays blocked, so nothing may claim the previous
/// profile's cache is gone.
class ProfileCachePurgeResult {
  const ProfileCachePurgeResult({
    required this.reason,
    required this.failures,
  });

  final ProfileCachePurgeReason reason;
  final List<String> failures;

  bool get clean => failures.isEmpty;
}

/// Synchronous read gate for partitioned profile caches.
///
/// A purge is asynchronous (disk deletes), but the profile
/// switch that triggers it is synchronous: without this gate a
/// Home load racing the purge could paint the previous
/// profile's remembered rows under the new profile. [begin]
/// therefore blocks reads immediately, in the same synchronous
/// turn as the switch, and only a fully clean purge for the
/// latest generation unblocks them. A failed purge stays
/// blocked (fail-closed) until a later purge succeeds.
class ProfileCachePurgeGate {
  int _generation = 0;
  bool _blocked = false;
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  bool get readsAllowed => !_blocked;
  bool get blocked => _blocked;
  int get generation => _generation;

  /// Blocks reads now and returns the token for this purge.
  int begin() {
    _generation++;
    _blocked = true;
    revision.value++;
    return _generation;
  }

  /// Unblocks only when [token] is still the latest purge and
  /// it finished clean. An older purge landing after a newer
  /// one started must not reopen reads mid-purge.
  void complete(int token, {required bool clean}) {
    if (token != _generation) return;
    if (clean) {
      _blocked = false;
      revision.value++;
    }
  }

  void resetForTest() {
    _generation = 0;
    _blocked = false;
    revision.value++;
  }
}

/// Serial coordinator for the caches that are NOT partitioned
/// per profile (image disk/memory caches, extension index
/// bodies, the managed-extension index, remembered Home rows,
/// Stremio home previews). Partitioned stores still purge
/// here on a transition: separation stops cross-profile reads,
/// purging stops the previous profile's rows lingering on a
/// shared device at all.
///
/// Every step runs even when an earlier one fails, mirroring
/// the logout wipe: one broken store must not leave the rest
/// behind. Failures are reported, never swallowed into a
/// false "clean".
class ProfileCachePurge {
  ProfileCachePurge({Map<String, Future<void> Function()> steps = const {}})
    : _steps = Map.of(steps);

  /// Production instance. The injector configures its steps
  /// once the stores exist; before that a purge is a no-op
  /// that still cycles the gate, which is safe because no
  /// profile identity (and therefore no cache read) exists yet.
  static final ProfileCachePurge shared = ProfileCachePurge();

  final ProfileCachePurgeGate gate = ProfileCachePurgeGate();
  final SerialQueue _queue = SerialQueue();
  Map<String, Future<void> Function()> _steps;
  ProfileCachePurgeResult? _lastResult;

  ProfileCachePurgeResult? get lastResult => _lastResult;

  void configure(Map<String, Future<void> Function()> steps) {
    _steps = Map.of(steps);
  }

  /// Starts a purge. The gate blocks synchronously before this
  /// returns; the returned future completes with the honest
  /// outcome. Concurrent purges serialise, and reads stay
  /// blocked until the latest one lands clean.
  Future<ProfileCachePurgeResult> purge(ProfileCachePurgeReason reason) {
    final token = gate.begin();
    final steps = Map.of(_steps);
    return _queue.run(() async {
      final failures = <String>[];
      for (final step in steps.entries) {
        try {
          await step.value();
        } catch (_) {
          failures.add(step.key);
        }
      }
      final result = ProfileCachePurgeResult(
        reason: reason,
        failures: List.unmodifiable(failures),
      );
      _lastResult = result;
      gate.complete(token, clean: result.clean);
      return result;
    });
  }

  void resetForTest() {
    _steps = {};
    _lastResult = null;
    gate.resetForTest();
  }
}
