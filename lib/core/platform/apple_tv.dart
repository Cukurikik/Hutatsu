import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

import 'platform_info.dart';

/// Cached after [resolveAppleTv] gets a definitive answer. Null until then.
bool? _appleTv;

/// Whether this isolate is running on Apple TV (tvOS).
///
/// Prefer [resolveAppleTv] at startup — Dart reports tvOS as iOS and the OS
/// version string often has no "tvos" token (especially on the simulator), so
/// the native `isTv` channel is the source of truth.
bool get isAppleTv => _appleTv ?? _guessAppleTv();

/// Channel shared with Android's device bridge: same name, same `isTv`
/// method, same bool reply on both platforms. iOS/tvOS answers from
/// `UIDevice.userInterfaceIdiom`; Android from the UI mode. Any other
/// method (e.g. Android-only `mpvLibraryPath`) is not implemented on Apple
/// platforms and surfaces in Dart as [MissingPluginException].
const MethodChannel _deviceChannel = MethodChannel(
  'com.hutatsu.app/device',
);

/// Asks the native runner whether this is Apple TV, then caches the result
/// for [isAppleTv]. Safe to call on every platform (no-ops / false off
/// Apple).
///
/// Contract (F3): a native bool is definitive and cached. A missing
/// handler, a platform error, a null reply, or a reply of the wrong type
/// is NOT definitive — older builds have no iOS handler at all, and the
/// handler may simply not be registered yet at boot. Those fall back to
/// the OS-string guess for this call, and a false guess is deliberately
/// not cached, so a later call can still learn the truth instead of
/// pinning a tvOS device to the phone layout for the whole process.
Future<bool> resolveAppleTv({
  // Seams for contract tests: production callers pass nothing.
  MethodChannel? channel,
  @visibleForTesting Future<bool?> Function()? probe,
  @visibleForTesting bool? isIos,
  PlatformInfo? platform,
  String? operatingSystem,
  String? operatingSystemVersion,
  @visibleForTesting Duration timeout = const Duration(seconds: 3),
}) async {
  final cached = _appleTv;
  if (cached != null) return cached;
  if (!(isIos ?? (platform ?? PlatformInfo.system()).isIos)) {
    _appleTv = false;
    return false;
  }
  try {
    // B1: a hung native channel is not a definitive answer -- bound it
    // and fall through to the uncached guess like a missing handler.
    final v = probe != null
        ? await probe().timeout(timeout)
        : await (channel ?? _deviceChannel)
            .invokeMethod<bool>('isTv')
            .timeout(timeout);
    if (v != null) {
      _appleTv = v;
      return v;
    }
  } catch (_) {
    // No native handler (older iOS build), channel not ready yet, or a
    // reply that is not a bool: fall through to the guess, uncached.
  }
  final guess = _guessAppleTv(
    operatingSystem: operatingSystem ?? platform?.os.name,
    operatingSystemVersion: operatingSystemVersion,
  );
  if (guess) _appleTv = true;
  return guess;
}

/// Clears the cached answer so contract tests can resolve again.
@visibleForTesting
void resetAppleTvCacheForTest() => _appleTv = null;

@visibleForTesting
void resetAppleTvForTest() => _appleTv = null;

/// Best-effort without native help. Unreliable on the tvOS Simulator.
bool _guessAppleTv({String? operatingSystem, String? operatingSystemVersion}) {
  final os = (operatingSystem ?? Platform.operatingSystem).toLowerCase();
  if (os == 'tvos') return true;
  if (os != 'ios') return false;
  final v = (operatingSystemVersion ?? Platform.operatingSystemVersion)
      .toLowerCase();
  return v.contains('tvos') || v.contains('apple tv');
}
