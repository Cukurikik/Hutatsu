import 'package:flutter/material.dart';

import '../../core/cast/dart_cast_adapter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// Player UI for the ADDITIONAL pure-Dart cast path (AirPlay / DLNA /
/// Chromecast via [DartCastAdapter]). The native cast button/panel stay
/// the working default and are untouched; this surface is isolated and
/// labelled as its own path.
///
/// Fail-closed contract, enforced here AND re-enforced by the adapter:
/// discovery runs only from the explicit search action (opening the
/// panel never scans, nothing ever auto-connects), a session starts
/// only when the user explicitly picks a discovered target, and the
/// gate (identity not loaded -> Kids -> incognito -> NSFW media
/// without the 18+ toggle) is checked before discovery, before the
/// media provider is touched (so no proxy is started for a gated
/// profile), again after the media provider returns, and before every
/// transport action. A gate that closes mid-session disconnects.
///
/// The UI never passes a title, poster, or subtitle label to the
/// adapter: the player only has adult *evidence* ([mediaIsNsfw]), not
/// proof a title is non-adult, so metadata stays off the target
/// entirely rather than risking an adult title on a shared screen.
/// Secret request headers are never part of a media request; the host
/// routes header-locked streams through its LAN proxy instead.
enum DartCastPanelPhase {
  /// Panel opened; discovery has not run yet.
  idle,
  discovering,
  found,
  noneFound,

  /// Discovery produced no report: availability is unknown, never
  /// claimed as available or empty.
  unknown,
  blocked,
  loading,
  active,
  failed,
}

/// Why the panel refused or failed, in UI terms. Never carries media
/// or device details.
enum DartCastPanelBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,

  /// The native cast path already has a live session; the two paths
  /// share the host LAN proxy, so this path refuses rather than
  /// reconfiguring it under the native session.
  nativeCastActive,
  noSource,
  discoveryFailed,
  loadFailed,
}

class DartCastPanelController extends ChangeNotifier {
  DartCastPanelController({
    required DartCastAdapter adapter,
    required DartCastGateContext Function() gateProvider,
    required bool Function() mediaIsNsfw,
    required Future<DartCastMediaRequest?> Function() mediaProvider,
    bool Function()? nativeCastActive,
    VoidCallback? onLoaded,
    VoidCallback? onDisconnected,
    DateTime Function()? clock,
  }) : _adapter = adapter,
       _gateProvider = gateProvider,
       _mediaIsNsfw = mediaIsNsfw,
       _mediaProvider = mediaProvider,
       _nativeCastActive = nativeCastActive ?? (() => false),
       _onLoaded = onLoaded,
       _onDisconnected = onDisconnected,
       _clock = clock ?? DateTime.now;

  final DartCastAdapter _adapter;
  final DartCastGateContext Function() _gateProvider;
  final bool Function() _mediaIsNsfw;
  final Future<DartCastMediaRequest?> Function() _mediaProvider;
  final bool Function() _nativeCastActive;
  final VoidCallback? _onLoaded;
  final VoidCallback? _onDisconnected;
  final DateTime Function() _clock;

  DartCastPanelPhase _phase = DartCastPanelPhase.idle;
  DartCastPanelBlock? _block;
  List<DartCastTarget> _targets = const [];
  DartCastTarget? _activeTarget;
  bool _playing = false;
  bool _busy = false;
  bool _disposed = false;
  int _droppedSubtitleCount = 0;

  // The adapter exposes no position stream, so seek is relative to a
  // local estimate (load start position + elapsed while playing).
  // It is only used as the seek base, never displayed as fact.
  Duration _basePosition = Duration.zero;
  DateTime? _playingSince;

  DartCastPanelPhase get phase => _phase;
  DartCastPanelBlock? get block => _block;
  List<DartCastTarget> get targets => _targets;
  DartCastTarget? get activeTarget => _activeTarget;
  bool get isPlaying => _playing;
  bool get isBusy => _busy;
  int get droppedSubtitleCount => _droppedSubtitleCount;

  Duration get estimatedPosition {
    final since = _playingSince;
    if (!_playing || since == null) return _basePosition;
    final elapsed = _clock().difference(since);
    return _basePosition + (elapsed.isNegative ? Duration.zero : elapsed);
  }

  /// Gate state right now, for honest initial status before any
  /// discovery runs. Null when open.
  DartCastPanelBlock? get currentGateBlock =>
      _gateBlock() ??
      (_nativeCastActive() ? DartCastPanelBlock.nativeCastActive : null);

  /// Same order as the adapter/plugin gate. Returns null when open.
  DartCastPanelBlock? _gateBlock() {
    final gate = _gateProvider();
    if (!gate.identityLoaded) {
      return DartCastPanelBlock.identityNotLoaded;
    }
    if (gate.isKids) return DartCastPanelBlock.kidsProfile;
    if (gate.isIncognito) return DartCastPanelBlock.incognito;
    if (_mediaIsNsfw() && !gate.adultToggle18) {
      return DartCastPanelBlock.nsfwNeedsAdultToggle;
    }
    return null;
  }

  DartCastPanelBlock _mapBlock(DartCastBlock? block) => switch (block) {
    DartCastBlock.identityNotLoaded =>
      DartCastPanelBlock.identityNotLoaded,
    DartCastBlock.kidsProfile => DartCastPanelBlock.kidsProfile,
    DartCastBlock.incognito => DartCastPanelBlock.incognito,
    DartCastBlock.nsfwNeedsAdultToggle =>
      DartCastPanelBlock.nsfwNeedsAdultToggle,
    DartCastBlock.discoveryFailed ||
    DartCastBlock.discoveryInProgress => DartCastPanelBlock.discoveryFailed,
    _ => DartCastPanelBlock.loadFailed,
  };

  void _set(DartCastPanelPhase phase, [DartCastPanelBlock? block]) {
    _phase = phase;
    _block = block;
    if (!_disposed) notifyListeners();
  }

  /// Explicit user action only. Opening the panel never calls this.
  Future<void> discover() async {
    if (_busy || _phase == DartCastPanelPhase.active) return;
    final gateBlock = _gateBlock();
    if (gateBlock != null) {
      _targets = const [];
      _set(DartCastPanelPhase.blocked, gateBlock);
      return;
    }
    if (_nativeCastActive()) {
      _targets = const [];
      _set(DartCastPanelPhase.blocked, DartCastPanelBlock.nativeCastActive);
      return;
    }
    _busy = true;
    _set(DartCastPanelPhase.discovering);
    try {
      final result = await _adapter.discover(
        _gateProvider(),
        mediaIsNsfw: _mediaIsNsfw(),
      );
      switch (result.status) {
        case DartCastDiscoveryStatus.found:
          _targets = result.targets;
          _set(DartCastPanelPhase.found);
        case DartCastDiscoveryStatus.noneFound:
          _targets = const [];
          _set(DartCastPanelPhase.noneFound);
        case DartCastDiscoveryStatus.unknown:
          _targets = const [];
          _set(
            DartCastPanelPhase.unknown,
            result.block == null ? null : _mapBlock(result.block),
          );
        case DartCastDiscoveryStatus.blocked:
          _targets = const [];
          _set(DartCastPanelPhase.blocked, _mapBlock(result.block));
      }
    } catch (_) {
      // A throwing adapter/host must not strand the panel in
      // `discovering` with an unhandled async error: report the
      // failure honestly and leave Search usable for a retry.
      _targets = const [];
      _set(DartCastPanelPhase.failed, DartCastPanelBlock.discoveryFailed);
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Explicit pick of a discovered target — the only way a session
  /// starts. Targets not in the current discovery result are refused
  /// without touching the media provider or the adapter.
  Future<void> select(DartCastTarget target) async {
    if (_busy || _phase == DartCastPanelPhase.active) return;
    if (!_targets.any((t) => t.id == target.id)) return;
    final gateBlock = _gateBlock();
    if (gateBlock != null) {
      _set(DartCastPanelPhase.blocked, gateBlock);
      return;
    }
    if (_nativeCastActive()) {
      _set(DartCastPanelPhase.blocked, DartCastPanelBlock.nativeCastActive);
      return;
    }
    _busy = true;
    _set(DartCastPanelPhase.loading);
    try {
      final media = await _mediaProvider();
      if (media == null) {
        _set(DartCastPanelPhase.failed, DartCastPanelBlock.noSource);
        return;
      }
      // The profile may have changed while the host prepared media
      // (e.g. started the LAN proxy): re-check before connecting.
      final recheck = _gateBlock();
      if (recheck != null) {
        _set(DartCastPanelPhase.blocked, recheck);
        return;
      }
      if (_nativeCastActive()) {
        _set(
          DartCastPanelPhase.blocked,
          DartCastPanelBlock.nativeCastActive,
        );
        return;
      }
      final result = await _adapter.load(
        _gateProvider(),
        targetId: target.id,
        media: media,
      );
      _droppedSubtitleCount = result.droppedSubtitleCount;
      if (!result.ok) {
        _set(DartCastPanelPhase.failed, _mapBlock(result.block));
        return;
      }
      _activeTarget = target;
      _playing = true;
      _basePosition = media.startAt;
      _playingSince = _clock();
      _set(DartCastPanelPhase.active);
      _onLoaded?.call();
    } catch (_) {
      // The host media provider (e.g. LAN-proxy preparation) and the
      // adapter load can throw instead of returning a block. Without
      // this the panel stayed in `loading` forever and the error was
      // unhandled; now it reports failure and the target can be
      // picked again.
      _activeTarget = null;
      _playing = false;
      _playingSince = null;
      _set(DartCastPanelPhase.failed, DartCastPanelBlock.loadFailed);
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _transport(
    Future<DartCastBlock?> Function(DartCastGateContext gate) action,
    void Function() onOk,
  ) async {
    if (_busy || _phase != DartCastPanelPhase.active) return;
    // NSFW toggle is part of the UI gate even though the adapter's
    // transport gate does not take it: a gate that closed mid-session
    // loses the session instead of keeping control of the target.
    final gateBlock = _gateBlock();
    if (gateBlock != null) {
      await disconnect();
      _set(DartCastPanelPhase.blocked, gateBlock);
      return;
    }
    _busy = true;
    try {
      final block = await action(_gateProvider());
      if (block == null) {
        onOk();
        if (!_disposed) notifyListeners();
      } else if (block == DartCastBlock.noActiveSession) {
        _activeTarget = null;
        _playing = false;
        _playingSince = null;
        _set(
          _targets.isEmpty
              ? DartCastPanelPhase.idle
              : DartCastPanelPhase.found,
        );
      } else if (_adapter.activeTargetId == null) {
        // Session is gone: report the failure honestly.
        _activeTarget = null;
        _playing = false;
        _playingSince = null;
        _set(DartCastPanelPhase.failed, _mapBlock(block));
      } else {
        // Session still alive: stay active so transport/disconnect
        // remain reachable instead of stranding the session.
        _set(DartCastPanelPhase.active, _mapBlock(block));
      }
    } catch (_) {
      if (_adapter.activeTargetId == null) {
        _activeTarget = null;
        _playing = false;
        _playingSince = null;
        _set(DartCastPanelPhase.failed, DartCastPanelBlock.loadFailed);
      } else {
        _set(DartCastPanelPhase.active, DartCastPanelBlock.loadFailed);
      }
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> play() => _transport(_adapter.play, () {
    _playing = true;
    _playingSince = _clock();
  });

  Future<void> pause() => _transport(_adapter.pause, () {
    _basePosition = estimatedPosition;
    _playing = false;
    _playingSince = null;
  });

  Future<void> seekBy(Duration delta) {
    var target = estimatedPosition + delta;
    if (target < Duration.zero) target = Duration.zero;
    return _transport(
      (gate) => _adapter.seek(gate, target),
      () {
        _basePosition = target;
        _playingSince = _playing ? _clock() : null;
      },
    );
  }

  /// Stop playback on the target and end the session. Targets stay
  /// listed so reconnecting is another explicit pick.
  Future<void> stop() async {
    if (_busy || _phase != DartCastPanelPhase.active) return;
    await _transport(_adapter.stop, () {});
    if (_phase == DartCastPanelPhase.active) {
      await disconnect();
    }
  }

  /// Always allowed, even from a gated profile.
  Future<void> disconnect() async {
    final wasActive = _activeTarget != null;
    try {
      await _adapter.disconnect();
    } catch (_) {
      // Local state below still clears: a throwing disconnect must
      // not strand a phantom active session in the panel.
    }
    _activeTarget = null;
    _playing = false;
    _playingSince = null;
    _basePosition = Duration.zero;
    _set(
      _targets.isEmpty ? DartCastPanelPhase.idle : DartCastPanelPhase.found,
    );
    if (wasActive) _onDisconnected?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Bottom-sheet surface. Standard focusable buttons/tiles only, so a
/// TV D-pad can traverse it; the primary action takes autofocus.
class DartCastPanel extends StatelessWidget {
  const DartCastPanel({super.key, required this.controller});

  final DartCastPanelController controller;

  String _statusText(BuildContext context) {
    final l10n = context.l10n;
    return switch (controller.phase) {
      DartCastPanelPhase.idle => switch (controller.currentGateBlock) {
        DartCastPanelBlock.nsfwNeedsAdultToggle => l10n.dartCastAdultBlocked,
        DartCastPanelBlock.nativeCastActive => l10n.dartCastNativeActive,
        null => l10n.dartCastNotSearched,
        _ => l10n.dartCastBlocked,
      },
      DartCastPanelPhase.discovering => l10n.dartCastSearching,
      DartCastPanelPhase.found => l10n.dartCastPickDevice,
      DartCastPanelPhase.noneFound => l10n.dartCastNoneFound,
      DartCastPanelPhase.unknown => l10n.dartCastUnknown,
      DartCastPanelPhase.loading => l10n.dartCastConnecting,
      DartCastPanelPhase.active => l10n.dartCastActive(
        controller.activeTarget?.label ?? '',
      ),
      DartCastPanelPhase.blocked => switch (controller.block) {
        DartCastPanelBlock.nsfwNeedsAdultToggle => l10n.dartCastAdultBlocked,
        DartCastPanelBlock.nativeCastActive => l10n.dartCastNativeActive,
        _ => l10n.dartCastBlocked,
      },
      DartCastPanelPhase.failed => switch (controller.block) {
        DartCastPanelBlock.noSource => l10n.dartCastNoSource,
        DartCastPanelBlock.nsfwNeedsAdultToggle => l10n.dartCastAdultBlocked,
        DartCastPanelBlock.nativeCastActive => l10n.dartCastNativeActive,
        _ => l10n.dartCastFailed,
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final l10n = context.l10n;
        final phase = controller.phase;
        final busy = controller.isBusy;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.cast_outlined,
                      color: AppColors.accent,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(l10n.dartCastTitle, style: AppText.title),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.textSecondary,
                      ),
                      tooltip: l10n.close,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _statusText(context),
                    style: AppText.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (phase == DartCastPanelPhase.active) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        iconSize: 36,
                        icon: const Icon(
                          Icons.replay_10,
                          color: AppColors.textPrimary,
                        ),
                        tooltip: l10n.rewind10Seconds,
                        onPressed: busy
                            ? null
                            : () => controller.seekBy(
                                const Duration(seconds: -10),
                              ),
                      ),
                      const SizedBox(width: 16),
                      IconButton(
                        autofocus: true,
                        iconSize: 52,
                        icon: Icon(
                          controller.isPlaying
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_filled,
                          color: AppColors.textPrimary,
                        ),
                        tooltip: controller.isPlaying ? l10n.pause : l10n.play,
                        onPressed: busy
                            ? null
                            : () => controller.isPlaying
                                  ? controller.pause()
                                  : controller.play(),
                      ),
                      const SizedBox(width: 16),
                      IconButton(
                        iconSize: 36,
                        icon: const Icon(
                          Icons.forward_10,
                          color: AppColors.textPrimary,
                        ),
                        tooltip: l10n.forward10Seconds,
                        onPressed: busy
                            ? null
                            : () => controller.seekBy(
                                const Duration(seconds: 10),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: busy ? null : controller.disconnect,
                    icon: const Icon(Icons.cast),
                    label: Text(l10n.dartCastDisconnect),
                  ),
                ] else ...[
                  if (phase == DartCastPanelPhase.found)
                    for (final target in controller.targets)
                      ListTile(
                        autofocus: target == controller.targets.first,
                        leading: const Icon(
                          Icons.tv_rounded,
                          color: AppColors.textPrimary,
                        ),
                        title: Text(
                          target.label,
                          style: AppText.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          target.protocol.name,
                          style: AppText.caption.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        enabled: !busy,
                        onTap: busy ? null : () => controller.select(target),
                      ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    autofocus: phase != DartCastPanelPhase.found,
                    onPressed: busy ? null : controller.discover,
                    icon: phase == DartCastPanelPhase.discovering
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search_rounded),
                    label: Text(l10n.dartCastSearch),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
