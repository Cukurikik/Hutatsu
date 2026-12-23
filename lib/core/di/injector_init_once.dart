import 'package:flutter/foundation.dart' show visibleForTesting;

import '../app_mode.dart';
import '../locator/service_locator.dart';

export '../locator/service_locator.dart';
import 'init_listener_registry.dart';


bool _dependenciesReady = false;
Future<void>? _dependenciesInitInFlight;

/// Runs the dependency graph construction at most once per container.
///
/// Boot can reach [initDependencies] again after a failure (the splash
/// Retry/Continue gate, then the boot error screen's Try again). A bare
/// second run over a partly built GetIt container throws "already
/// registered" for the first type the failed run managed to register,
/// masking the real failure and trapping boot. So: a completed run is
/// a no-op while its container is still registered, concurrent callers
/// share the in-flight run, and a failed run clears its partial
/// registrations before rethrowing, so the next attempt starts from an
/// empty container exactly like the first.
Future<void> runDependencyInitOnce(Future<void> Function() body) async {
  if (_dependenciesReady && sl.isRegistered<AppMode>()) return;
  final inFlight = _dependenciesInitInFlight;
  if (inFlight != null) return inFlight;
  _dependenciesReady = false; clearInitListeners(); // lepas listener run lalu
  final run = () async {
    try {
      await body();
      if (!sl.isRegistered<AppMode>()) {
        // The container was reset under this run (boot watchdog
        // timeout, then Try again): the graph is incomplete even
        // though body returned, so fail and let the retry rebuild.
        throw StateError('dependency container reset during init');
      }
      _dependenciesReady = true;
    } catch (_) {
      // Drop the partial graph; the original error is the one boot
      // must surface, so a reset failure never replaces it.
      clearInitListeners(); // gagal: jangan tinggalkan listener basi
      try { await sl.reset(); } catch (_) {}
      rethrow;
    }
  }();
  _dependenciesInitInFlight = run;
  try {
    await run;
  } finally {
    if (identical(_dependenciesInitInFlight, run)) {
      _dependenciesInitInFlight = null;
    }
  }
}

@visibleForTesting
void resetDependencyInitGuardForTest() { clearInitListeners();
  _dependenciesReady = false;
  _dependenciesInitInFlight = null;
}

