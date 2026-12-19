import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hutatsu/core/cache/memory_cache.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Generates Netflix/CloudStream-style scrub-preview frames.
///
/// Two engines, picked per source:
/// * **Local files** (downloads) → native [MediaMetadataRetriever] via the
///   `hutatsu/seek_preview` channel. Instant, free, reliable for files.
/// * **Online streams** (HLS / redirect mirrors) → `keyframe_thumbs`, a
///   standalone native decoder (range-requests + FFmpeg, decodes only the one
///   keyframe needed) via the `hutatsu/keyframe_thumbs` channel. Replaces an
///   earlier hidden-second-mpv-player approach that was flaky (screenshots
///   often came back empty) and re-downloaded the whole stream just to make
///   thumbnails.
///
/// "Latest target wins": rapid [request] calls during a drag collapse to the
/// newest position; only one extraction runs at a time.
class SeekPreview {
  final ResourceUri uri;
  final Map<String, String>? headers;

  /// True for on-device files (use MMR); false for http streams (use
  /// keyframe_thumbs).
  final bool local;

  static const MethodChannel _localCh = MethodChannel('hutatsu/seek_preview');
  static const MethodChannel _nativeCh = MethodChannel(
    'hutatsu/keyframe_thumbs',
  );

  /// The most recent decoded frame (JPEG bytes), or null until the first lands.
  final ValueNotifier<Uint8List?> frame = ValueNotifier<Uint8List?>(null);

  /// True once the current target has gone unanswered long enough that the
  /// UI should stop showing a spinner and fall back to a plain time bubble
  /// (a persistently failing/slow source would otherwise spin forever).
  final ValueNotifier<bool> timedOut = ValueNotifier<bool>(false);
  Timer? _giveUpTimer;
  static const _giveUpDelay = Duration(seconds: 5);

  SeekPreview({required this.uri, this.headers, required this.local}) {
    frame.addListener(() {
      if (frame.value != null) timedOut.value = false;
    });
  }

  bool _disposed = false;
  bool _busy = false;
  Duration? _pending;
  Duration? _latestOnlineTarget;
  static const _intervalMs = 2000;
  static const _cacheLimit = 48;
  // A frame asked for again becomes most recently used; a frame
  // stored over an existing target keeps that target's position.
  final _onlineFrames = MemoryCache<Duration, Uint8List>(
    capacity: _cacheLimit,
    touchOnGet: true,
  );
  final _warmTargets = <Duration>[];
  Timer? _prefetch;

  Duration _samplePosition(Duration pos) =>
      Duration(milliseconds: pos.inMilliseconds ~/ _intervalMs * _intervalMs);

  /// Prepare the current thumbnail and its neighbors without publishing them.
  void warm(
    Duration pos, {
    required Duration duration,
    bool Function()? isBuffering,
  }) {
    if (_disposed || local || duration <= Duration.zero) return;
    _prefetch?.cancel();
    final center = _samplePosition(pos);
    const step = Duration(milliseconds: _intervalMs);
    _warmTargets
      ..clear()
      ..addAll(
        [
          center,
          center + step,
          center - step,
        ].where((target) => target >= Duration.zero && target < duration),
      );
    unawaited(_drain(isBuffering: isBuffering));

    if (isBuffering == null) return;
    final stepMs = math.max(30000, (duration.inMilliseconds / 24).ceil());
    final targets = [
      for (var ms = stepMs ~/ 2; ms < duration.inMilliseconds; ms += stepMs)
        _samplePosition(Duration(milliseconds: ms)),
    ].iterator;
    _prefetch = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_busy || isBuffering()) return;
      if (_warmTargets.isEmpty) {
        if (!targets.moveNext()) {
          timer.cancel();
          return;
        }
        final target = targets.current;
        if (_onlineFrames.containsKey(target)) return;
        _warmTargets.add(target);
      }
      unawaited(_drain(isBuffering: isBuffering));
    });
  }

  /// Ask for a preview frame at [pos]. Safe to call rapidly while dragging.
  void request(Duration pos) {
    if (_disposed) return;
    _prefetch?.cancel();
    _warmTargets.clear();
    _giveUpTimer?.cancel();
    timedOut.value = false;
    final target = local ? pos : _samplePosition(pos);
    if (!local) _latestOnlineTarget = target;
    final cached = _onlineFrames.get(target);
    if (cached != null) {
      _pending = null;
      frame.value = cached;
      return;
    }
    if (!local) _showNearest(target);
    _pending = target;
    if (!local) {
      _giveUpTimer = Timer(_giveUpDelay, () {
        if (!_disposed && _latestOnlineTarget == target && frame.value == null) {
          timedOut.value = true;
        }
      });
    }
    unawaited(_drain());
  }

  void _showNearest(Duration target) {
    var closestMs = 1 << 53;
    Uint8List? closest;
    for (final entry in _onlineFrames.entries) {
      final distance = (entry.key - target).inMilliseconds.abs();
      if (distance >= closestMs) continue;
      closestMs = distance;
      closest = entry.value;
    }
    frame.value = closest;
  }

  Future<void> _drain({bool Function()? isBuffering}) async {
    if (_busy || _disposed) return;
    _busy = true;
    try {
      while (!_disposed && (_pending != null || _warmTargets.isNotEmpty)) {
        final interactive = _pending != null;
        if (!interactive && isBuffering?.call() == true) break;
        final target = _pending ?? _warmTargets.removeAt(0);
        _pending = null;
        if (local) {
          await _localFrame(target);
        } else {
          final bytes =
              _onlineFrames.peek(target) ?? await _nativeFrame(target);
          if (_disposed || bytes == null || bytes.isEmpty) continue;
          _onlineFrames.put(target, bytes);
          final latest = _latestOnlineTarget;
          if (latest != null && (interactive || _pending == target)) {
            if (_pending == target) _pending = null;
            _showNearest(latest);
          }
        }
      }
    } finally {
      _busy = false;
    }
  }

  // ── Local files: native MediaMetadataRetriever ────────────────────────────
  Future<void> _localFrame(Duration target) async {
    try {
      final bytes = await _localCh.invokeMethod<Uint8List>('frame', {
        'url': uri,
        'positionMs': target.inMilliseconds,
        'headers': headers,
        'maxWidth': 320,
      });
      ErrorReporting.debug(
        '[seekpreview] local pos=${target.inMilliseconds}ms '
        'bytes=${bytes?.length}',
      );
      if (!_disposed && bytes != null && bytes.isNotEmpty) frame.value = bytes;
    } catch (e) {
      ErrorReporting.debug('[seekpreview] local ERROR: $e');
    }
  }

  // ── Online streams: keyframe_thumbs (range-request + single-frame decode) ─
  Future<Uint8List?> _nativeFrame(Duration target) async {
    try {
      final bytes = await _nativeCh.invokeMethod<Uint8List>('frame', {
        'url': uri,
        'positionMs': target.inMilliseconds,
        'headers': headers,
      });
      ErrorReporting.debug(
        '[seekpreview] native pos=${target.inMilliseconds}ms '
        'bytes=${bytes?.length}',
      );
      return bytes;
    } catch (e) {
      ErrorReporting.debug('[seekpreview] native ERROR: $e');
      return null;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _prefetch?.cancel();
    _giveUpTimer?.cancel();
    _pending = null;
    _warmTargets.clear();
    _onlineFrames.clear();
    try {
      await (local ? _localCh : _nativeCh).invokeMethod('release');
    } catch (e) {
      ErrorReporting.warning('seek preview release failed: $e', context: 'player');
    }
  }
}
