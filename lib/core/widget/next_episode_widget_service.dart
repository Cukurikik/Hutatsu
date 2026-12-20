import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../privacy/incognito_mode.dart';
import '../platform/platform_info.dart';
import '../schedule/next_episode_countdown.dart';
import '../time/clock.dart';
import 'continue_widget_snapshot.dart' show ContinueWidgetGate;

/// Pushes the next-episode countdown snapshot to the Android
/// home-screen widget (D7).
///
/// Deliberately the small sibling of ContinueWidgetService:
/// same serialized queue, generation counter and clear
/// semantics, but no cover fetch and no throttle — the
/// snapshot signature excludes the countdown text, so pushes
/// only happen when the next episode itself changes, and the
/// native provider recomputes the countdown from the stored
/// instant on its periodic update.
///
/// Registration is the merge wiring's job (the injector is
/// another round's territory): the caller supplies the live
/// gate, the candidate list for the current account+profile
/// (release subscriptions and/or catalogue airings), labels,
/// and the sender — [NextEpisodeWidgetTransport.send] in
/// production. Android phone only; iOS WidgetKit needs the
/// owner's App Group provisioning, and TV has no home-screen
/// widget surface.
class NextEpisodeWidgetService {
  NextEpisodeWidgetService({
    required ContinueWidgetGate Function() gate,
    required List<NextReleaseCandidate> Function() candidates,
    required NextEpisodeWidgetLabels Function() labels,
    required Future<void> Function(Map<String, Object?> payload) sender,
    PlatformInfo? platform,
    bool Function()? isTv,
    Clock clock = const SystemClock(),
    Duration debounceDuration = const Duration(seconds: 2),
  }) : _gate = gate,
       _candidates = candidates,
       _labels = labels,
       _sender = sender,
       _platform = platform ?? PlatformInfo.system(),
       _isTv = isTv ?? (() => false),
       _clock = clock,
       _debounceDuration = debounceDuration;

  final ContinueWidgetGate Function() _gate;
  final List<NextReleaseCandidate> Function() _candidates;
  final NextEpisodeWidgetLabels Function() _labels;
  final Future<void> Function(Map<String, Object?> payload) _sender;
  final PlatformInfo _platform;
  final bool Function() _isTv;
  final Clock _clock;
  final Duration _debounceDuration;

  bool get _supported => _platform.isAndroid && !_isTv();

  Timer? _debounce;
  bool _initialized = false;
  int _generation = 0;
  String? _lastSignature;

  /// The one serialized push queue: tasks run in enqueue
  /// order; a failed task never poisons the chain.
  Future<void> _queue = Future<void>.value();

  Future<void> _enqueue(Future<void> Function() task) {
    final run = _queue.then((_) => task());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> init() async {
    if (!_supported || _initialized) return;
    _initialized = true;
    IncognitoMode.notifier.addListener(() {
      if (IncognitoMode.on) {
        unawaited(clearNow());
      } else {
        refresh();
      }
    });
    refresh();
  }

  /// Debounced rebuild (subscriptions/profile/prefs changed).
  void refresh() {
    if (!_supported) return;
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () {
      final generation = _generation;
      unawaited(_enqueue(() => _push(generation)));
    });
  }

  /// Immediate rebuild through the same queue (tests;
  /// production goes through [refresh]/[clearNow]).
  @visibleForTesting
  Future<void> pushNow() {
    if (!_supported) return Future<void>.value();
    final generation = _generation;
    return _enqueue(() => _push(generation));
  }

  /// Immediate total clear (incognito on, identity
  /// transition). Cancels any pending rebuild, invalidates
  /// queued/in-flight pushes via the generation counter, and
  /// queues behind any send already in flight so the clear
  /// lands last.
  Future<void> clearNow() {
    if (!_supported) return Future<void>.value();
    _debounce?.cancel();
    _generation++;
    final generation = _generation;
    _lastSignature = null;
    return _enqueue(() => _sendClear(generation));
  }

  Future<void> _sendClear(int generation) async {
    try {
      await _sender(
        const NextEpisodeWidgetSnapshot(
          kind: NextEpisodeWidgetKind.clear,
          title: '',
          sub: '',
        ).toPayload(),
      );
    } catch (_) {
      // Honest retry state: signature already forgotten by
      // clearNow, so the next refresh re-clears instead of
      // believing the previous episode is gone.
      _lastSignature = null;
      return;
    }
    if (generation == _generation) {
      _lastSignature = 'clear||0|0';
    }
  }

  Future<void> _push(int generation) async {
    if (generation != _generation) return;
    final NextEpisodeWidgetSnapshot snapshot;
    try {
      snapshot = buildNextEpisodeWidgetSnapshot(
        _candidates(),
        gate: _gate(),
        labels: _labels(),
        clock: _clock,
      );
    } catch (_) {
      // A candidate source that throws must not leave a stale
      // titled snapshot up: clear, and forget the signature
      // so the next refresh retries honestly.
      _lastSignature = null;
      await _sendClear(generation);
      return;
    }
    if (snapshot.signature == _lastSignature) return;
    try {
      await _sender(snapshot.toPayload());
    } catch (_) {
      _lastSignature = null;
      return;
    }
    if (generation == _generation) {
      _lastSignature = snapshot.signature;
    }
  }
}
