import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

/// Cached after [resolveAppleTv] runs at boot. Null until then.
bool? _appleTv;

/// Whether this isolate is running on Apple TV (tvOS).
///
/// Prefer [resolveAppleTv] at startup — Dart reports tvOS as iOS and the OS
/// version string often has no "tvos" token (especially on the simulator), so
/// the native `isTv` channel is the source of truth.
bool get isAppleTv => _appleTv ?? _guessAppleTv();

/// Asks the tvOS runner whether this is Apple TV, then caches the result for
/// [isAppleTv]. Safe to call on every platform (no-ops / false off Apple).
///
/// Only a definitive answer is cached: non-Apple, or the native
/// channel actually answering. A channel that throws or does not
/// answer (iPhone has no handler; tvOS may not be ready yet)
/// falls back to the guess for this call WITHOUT caching it, so
/// a later call (boot retry) can still learn the truth instead
/// of a wrong guess deciding capability gates — push included —
/// for the whole process lifetime.
Future<bool> resolveAppleTv({
  @visibleForTesting Future<bool?> Function()? probe,
  @visibleForTesting bool? isIos,
}) async {
  if (_appleTv != null) return _appleTv!;
  final ios = isIos ?? Platform.isIOS;
  if (!ios) {
    _appleTv = false;
    return false;
  }
  // tvOS AppDelegate answers this; iPhone has no handler.
  try {
    final v = probe != null
        ? await probe()
        : await const MethodChannel(
            'com.spyou.watch_app/device',
          ).invokeMethod<bool>('isTv');
    if (v != null) {
      _appleTv = v;
      return v;
    }
  } catch (_) {
    // No native handler (iPhone) or channel not ready yet.
  }
  return _guessAppleTv(isIos: ios);
}

@visibleForTesting
void resetAppleTvForTest() => _appleTv = null;

/// Best-effort without native help. Unreliable on the tvOS Simulator.
bool _guessAppleTv({bool? isIos}) {
  if (!(isIos ?? Platform.isIOS)) return false;
  final os = Platform.operatingSystem.toLowerCase();
  if (os == 'tvos') return true;
  final v = Platform.operatingSystemVersion.toLowerCase();
  return v.contains('tvos') || v.contains('apple tv');
}
