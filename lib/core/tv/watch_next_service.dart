import 'dart:async';

import 'package:flutter/services.dart';

import '../platform/platform_info.dart';
import '../playback/watch_history.dart';
import 'watch_next_channel.dart';

/// Keeps the Android TV Watch Next row + Leanback preview
/// channel in sync with Continue Watching (Audit Skills C8).
///
/// TV only: phones/tablets and iOS never touch the channel (the
/// widget owns those surfaces). Every push runs through one
/// serialized queue with generation checks, mirroring
/// ContinueWidgetService: a sync already in flight finishes
/// before the purge behind it, and queued pushes from a previous
/// identity are dropped, so a program can never land after its
/// purge and resurrect the old profile on the launcher. Logout,
/// profile switch and profile delete all arrive as a context
/// change: [purgeNow] first, then [refresh] under the new gate.
class WatchNextService {
  WatchNextService({
    required WatchNextGate Function() gate,
    required List<HistoryEntry> Function() entries,
    required String Function() channelName,
    required String Function(double? number) episodeLabel,
    required Future<void> Function(Map<String, Object?> payload) sender,
    PlatformInfo? platform,
    bool Function()? isTv,
    Duration debounceDuration = const Duration(seconds: 2),
  }) : _gate = gate,
       _entries = entries,
       _channelName = channelName,
       _episodeLabel = episodeLabel,
       _sender = sender,
       _platform = platform ?? PlatformInfo.system(),
       _isTv = isTv ?? (() => false),
       _debounceDuration = debounceDuration;

  final WatchNextGate Function() _gate;
  final List<HistoryEntry> Function() _entries;
  final String Function() _channelName;
  final String Function(double? number) _episodeLabel;
  final Future<void> Function(Map<String, Object?> payload) _sender;
  final PlatformInfo _platform;
  final bool Function() _isTv;
  final Duration _debounceDuration;

  static const _channel = MethodChannel('hutatsu/watch_next');

  /// Default transport (the Kotlin TvContract channel).
  static Future<void> channelSend(Map<String, Object?> payload) async {
    if (payload['kind'] == 'purge') {
      await _channel.invokeMethod('purge');
    } else {
      await _channel.invokeMethod('sync', payload);
    }
  }

  bool get _supported => _platform.isAndroid && _isTv();

  Timer? _debounce;
  int _generation = 0;
  String? _lastSignature;
  Future<void> _queue = Future<void>.value();

  Future<void> _enqueue(Future<void> Function() task) {
    final run = _queue.then((_) => task());
    // A failed task never poisons the chain.
    _queue = run.catchError((_) {});
    return run;
  }

  /// Debounced rebuild under the current gate.
  void refresh() {
    if (!_supported) return;
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () {
      unawaited(_push());
    });
  }

  /// Immediate purge (identity transition / launch reconcile).
  /// Bumps the generation so queued syncs from the previous
  /// identity are dropped instead of landing after the purge.
  Future<void> purgeNow() {
    _debounce?.cancel();
    final generation = ++_generation;
    if (!_supported) return Future<void>.value();
    return _enqueue(() async {
      if (generation != _generation) return;
      await _send(const WatchNextPlan.purge());
    });
  }

  Future<void> _push() {
    final generation = _generation;
    return _enqueue(() async {
      if (generation != _generation) return;
      final plan = buildWatchNextPlan(
        _entries(),
        gate: _gate(),
        episodeLabel: _episodeLabel,
      );
      await _send(plan);
    });
  }

  Future<void> _send(WatchNextPlan plan) async {
    if (plan.signature == _lastSignature) return;
    try {
      await _sender(
        plan.purge
            ? {'kind': 'purge'}
            : {
                'kind': 'sync',
                'channelName': _channelName(),
                'programs': plan.programs.map((p) => p.toPayload()).toList(),
              },
      );
      _lastSignature = plan.signature;
    } catch (_) {
      // Native unavailable (no TvProvider on this device, channel
      // rejected): forget the signature so the next refresh
      // retries instead of believing the launcher is current.
      _lastSignature = null;
    }
  }
}
