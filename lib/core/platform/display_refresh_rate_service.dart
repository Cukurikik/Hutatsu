import 'dart:async';

import 'package:flutter_displaymode/flutter_displaymode.dart';

/// Android display refresh-rate preference via `flutter_displaymode`,
/// pinned exact.
///
/// The plugin only asks Android for a preferred [DisplayMode]; the
/// system still decides whether to honour it. Hutatsu deliberately
/// uses a narrower policy than the plugin helper:
///
/// * Android phone/tablet only (the caller supplies the TV gate);
/// * never change resolution — only a faster mode with exactly the
///   active width and height may be requested;
/// * malformed, duplicate, auto, or implausible modes are ignored;
/// * plugin/activity failures are swallowed so boot never breaks and
///   a later [sync] can retry.
///
/// This carries no title, profile, or viewing data, so identity,
/// Kids, and incognito do not change the display policy.
enum DisplayRefreshRateStatus {
  unsupported,
  alreadyOptimal,
  alreadyPreferred,
  requested,
  noFasterMode,
  failed,
}

final class DisplayRefreshRateResult {
  const DisplayRefreshRateResult({
    required this.status,
    this.active,
    this.requested,
  });

  final DisplayRefreshRateStatus status;
  final DisplayMode? active;
  final DisplayMode? requested;
}

/// Plugin seam so tests never touch a platform channel.
abstract interface class DisplayRefreshRateAdapter {
  Future<List<DisplayMode>> supportedModes();
  Future<DisplayMode> activeMode();
  Future<DisplayMode> preferredMode();
  Future<void> setPreferredMode(DisplayMode mode);
}

final class PluginDisplayRefreshRateAdapter
    implements DisplayRefreshRateAdapter {
  const PluginDisplayRefreshRateAdapter();

  @override
  Future<List<DisplayMode>> supportedModes() => FlutterDisplayMode.supported;

  @override
  Future<DisplayMode> activeMode() => FlutterDisplayMode.active;

  @override
  Future<DisplayMode> preferredMode() => FlutterDisplayMode.preferred;

  @override
  Future<void> setPreferredMode(DisplayMode mode) =>
      FlutterDisplayMode.setPreferredMode(mode);
}

final class DisplayRefreshRateService {
  DisplayRefreshRateService({
    required bool Function() supported,
    DisplayRefreshRateAdapter adapter =
        const PluginDisplayRefreshRateAdapter(),
  }) : _supported = supported,
       _adapter = adapter;

  final bool Function() _supported;
  final DisplayRefreshRateAdapter _adapter;

  Future<DisplayRefreshRateResult>? _inFlight;

  /// Bound a corrupt/hostile plugin reply. Real Android displays
  /// expose a handful of modes, never hundreds.
  static const int maxSupportedModes = 128;

  /// Plausible panel ceiling. This rejects corrupt values without
  /// assuming today's 60/90/120/144/165 Hz ladder is final.
  static const double maxRefreshRate = 1000;

  static bool _isUsableMode(DisplayMode mode) =>
      mode.id > 0 &&
      mode.width > 0 &&
      mode.height > 0 &&
      mode.refreshRate.isFinite &&
      mode.refreshRate > 0 &&
      mode.refreshRate <= maxRefreshRate;

  /// Fastest usable mode at exactly [active]'s resolution.
  ///
  /// Returns null when [active] is malformed, the list is oversized,
  /// duplicate ids disagree, or no faster same-resolution mode exists.
  /// Ties choose the smallest mode id so the request is deterministic.
  static DisplayMode? fastestSameResolutionMode({
    required DisplayMode active,
    required List<DisplayMode> supported,
  }) {
    if (!_isUsableMode(active) || supported.length > maxSupportedModes) {
      return null;
    }
    final byId = <int, DisplayMode>{};
    DisplayMode? best;
    for (final mode in supported) {
      if (!_isUsableMode(mode)) continue;
      final previous = byId[mode.id];
      if (previous != null &&
          (previous.width != mode.width ||
              previous.height != mode.height ||
              previous.refreshRate != mode.refreshRate)) {
        return null;
      }
      byId[mode.id] = mode;
      if (mode.width != active.width || mode.height != active.height) {
        continue;
      }
      if (best == null ||
          mode.refreshRate > best.refreshRate ||
          (mode.refreshRate == best.refreshRate && mode.id < best.id)) {
        best = mode;
      }
    }
    if (best == null || best.refreshRate <= active.refreshRate) return null;
    return best;
  }

  /// Requests the fastest same-resolution mode once per process
  /// state. Concurrent callers share one plugin round-trip. A failed
  /// attempt is forgotten, so the next call retries.
  Future<DisplayRefreshRateResult> sync() {
    final running = _inFlight;
    if (running != null) return running;
    final future = _sync();
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<DisplayRefreshRateResult> _sync() async {
    try {
      if (!_supported()) {
        return const DisplayRefreshRateResult(
          status: DisplayRefreshRateStatus.unsupported,
        );
      }
      final active = await _adapter.activeMode();
      if (!_isUsableMode(active)) {
        return DisplayRefreshRateResult(
          status: DisplayRefreshRateStatus.failed,
          active: active,
        );
      }
      final supported = await _adapter.supportedModes();
      final fastest = fastestSameResolutionMode(
        active: active,
        supported: supported,
      );
      if (fastest == null) {
        // Distinguish a genuinely optimal panel from a malformed or
        // oversized reply only in the status name; neither requests
        // a mode change.
        final malformed =
            supported.length > maxSupportedModes ||
            _hasConflictingDuplicateIds(supported);
        final hasSameResolution = supported.any(
          (mode) =>
              _isUsableMode(mode) &&
              mode.width == active.width &&
              mode.height == active.height,
        );
        return DisplayRefreshRateResult(
          status: malformed
              ? DisplayRefreshRateStatus.failed
              : hasSameResolution
              ? DisplayRefreshRateStatus.alreadyOptimal
              : DisplayRefreshRateStatus.noFasterMode,
          active: active,
        );
      }
      final preferred = await _adapter.preferredMode();
      if (preferred.id == fastest.id &&
          preferred.width == fastest.width &&
          preferred.height == fastest.height &&
          preferred.refreshRate == fastest.refreshRate) {
        return DisplayRefreshRateResult(
          status: DisplayRefreshRateStatus.alreadyPreferred,
          active: active,
          requested: fastest,
        );
      }
      await _adapter.setPreferredMode(fastest);
      return DisplayRefreshRateResult(
        status: DisplayRefreshRateStatus.requested,
        active: active,
        requested: fastest,
      );
    } catch (_) {
      return const DisplayRefreshRateResult(
        status: DisplayRefreshRateStatus.failed,
      );
    }
  }

  static bool _hasConflictingDuplicateIds(List<DisplayMode> supported) {
    final byId = <int, DisplayMode>{};
    for (final mode in supported) {
      if (!_isUsableMode(mode)) continue;
      final previous = byId[mode.id];
      if (previous != null &&
          (previous.width != mode.width ||
              previous.height != mode.height ||
              previous.refreshRate != mode.refreshRate)) {
        return true;
      }
      byId[mode.id] = mode;
    }
    return false;
  }
}
