import 'dart:math';

import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'echo_library.dart';

/// Echo crossfade choices in seconds: a closed set like the
/// EQ presets, playback rates and sleep-timer choices, so no
/// caller can arm an unbounded overlap. Zero is off and is
/// the default: with crossfade off the player never creates
/// a second backend and never touches backend volume, so
/// the default path is byte-identical to before crossfade
/// existed. Only an explicit listener choice overlaps two
/// tracks.
const List<int> echoCrossfadeSeconds = [0, 3, 5, 8, 12];

/// Sanitizes a stored crossfade choice. Anything that is
/// not exactly an [int] inside [echoCrossfadeSeconds] — a
/// double, a string, a hostile or corrupt value, a choice
/// from a newer build — reads as 0 (off), fail-closed.
int echoSanitizeCrossfadeSeconds(Object? raw) {
  if (raw is! int) return 0;
  return echoCrossfadeSeconds.contains(raw) ? raw : 0;
}

/// Equal-power crossfade gains at [progress] in `[0, 1]`:
/// the outgoing track follows cos, the incoming sin, so
/// `out * out + in * in == 1` at every point and the summed
/// power never dips the way a linear fade does. Both ends
/// are exact (1 to 0, 0 to 1) and the midpoint is ~0.707
/// on both sides. Out-of-range progress clamps.
({double out, double into}) echoCrossfadeGains(double progress) {
  if (!progress.isFinite || progress <= 0) {
    return (out: 1.0, into: 0.0);
  }
  if (progress >= 1) return (out: 0.0, into: 1.0);
  final angle = progress * pi / 2;
  return (out: cos(angle), into: sin(angle));
}

/// A crossfade that may start now: overlap [fadeSeconds]
/// of wall-clock time into queue entry [nextIndex].
class EchoCrossfadePlan {
  const EchoCrossfadePlan({
    required this.fadeSeconds,
    required this.nextIndex,
  });

  final int fadeSeconds;
  final int nextIndex;
}

/// Pure eligibility for starting a crossfade from a position
/// tick. Returns null — no overlap, the ordinary completion
/// advance owns the transition — unless every condition
/// holds:
///
/// - crossfade is armed ([fadeSeconds] in the closed set,
///   non-zero) and playback is actually playing;
/// - the duration is known and more than twice the fade, so
///   a short track is never mostly overlap;
/// - the remaining track time is inside the fade window.
///   Position advances at [rate] times wall-clock, so the
///   window is `fadeSeconds * rate` of track time for
///   `fadeSeconds` of wall-clock ramp;
/// - no sleep-at-end-of-track is armed (sleep wins) and
///   repeat is not one (the same track restarting is not a
///   transition to overlap into);
/// - a next entry exists: `index + 1`, or the wrap to 0
///   under repeat-all without shuffle. A shuffle wrap is
///   skipped honestly — the next lap reshuffles, so there
///   is no known next track to overlap into — and a
///   single-track repeat-all wrap onto itself is skipped;
/// - the next track is neither gated nor unplayable.
EchoCrossfadePlan? echoCrossfadePlan({
  required int fadeSeconds,
  required bool playing,
  required Duration position,
  required Duration duration,
  required double rate,
  required bool sleepAtEndOfTrack,
  required EchoRepeatMode repeat,
  required bool shuffle,
  required int index,
  required int queueLength,
  required bool nextGated,
  required bool nextPlayable,
}) {
  if (!echoCrossfadeSeconds.contains(fadeSeconds) ||
      fadeSeconds == 0) {
    return null;
  }
  if (!playing || sleepAtEndOfTrack) return null;
  if (repeat == EchoRepeatMode.one) return null;
  // The offered rate contract is 0.5x-2x (echoSanitizeRate);
  // a finite rate outside it is corrupt/hostile and an
  // extreme one overflows the window to Infinity, whose
  // round() throws on the position tick. Fail closed:
  // the ordinary completion advance owns the transition.
  if (!rate.isFinite || rate < 0.5 || rate > 2.0) return null;
  if (duration <= Duration(seconds: fadeSeconds * 2)) {
    return null;
  }
  if (position < Duration.zero) return null;
  final remaining = duration - position;
  if (remaining <= Duration.zero) return null;
  final window = Duration(
    microseconds: (fadeSeconds * rate * Duration.microsecondsPerSecond)
        .round(),
  );
  if (remaining > window) return null;
  if (index < 0 || index >= queueLength) return null;
  final int nextIndex;
  if (index + 1 < queueLength) {
    nextIndex = index + 1;
  } else if (repeat == EchoRepeatMode.all &&
      !shuffle &&
      queueLength > 1) {
    nextIndex = 0;
  } else {
    return null;
  }
  if (nextGated || !nextPlayable) return null;
  return EchoCrossfadePlan(
    fadeSeconds: fadeSeconds,
    nextIndex: nextIndex,
  );
}

/// Persistence seam for the Echo crossfade choice, mirroring
/// the EQ preset seam: keyed by owner-scoped identity, null
/// identity is fail-closed, incognito is session-only (the
/// choice still applies live, it is just never read from or
/// written to storage).
abstract interface class EchoCrossfadePersistence {
  String? get identity;
  bool get incognitoOn;
  int read();
  Future<bool> write(int seconds, {required String identity});
}

/// Hive-backed [EchoCrossfadePersistence] in the existing
/// backup-excluded `echo_library` box, under its own
/// per-identity key. Only the seconds number is stored: no
/// track title, stream URL or header ever reaches it.
class EchoCrossfadeStore implements EchoCrossfadePersistence {
  EchoCrossfadeStore({
    String? Function()? currentIdentity,
    bool Function()? incognito,
  }) : _currentIdentity = currentIdentity,
       _incognito = incognito;

  static const String keyPrefix = '__echo_crossfade__:';

  final String? Function()? _currentIdentity;
  final bool Function()? _incognito;

  @override
  String? get identity {
    final value = _currentIdentity?.call();
    return (value == null || value.isEmpty) ? null : value;
  }

  @override
  bool get incognitoOn => _incognito?.call() ?? false;

  static String keyFor(String identity) => '$keyPrefix$identity';

  // Adapter whitelist: only dynamic/Object?/Object boxes are
  // readable/writable. A foreign typed box (int/String/List)
  // fails closed: reads default, writes are refused zero-write,
  // the foreign box is never reopened/quarantined.
  Object? _getOrNull(String key) {
    if (!Hive.isBoxOpen(EchoLibraryStore.boxName)) return null;
    for (final get in <Object? Function()>[
      () => Hive.box<dynamic>(EchoLibraryStore.boxName).get(key),
      () => Hive.box<Object?>(EchoLibraryStore.boxName).get(key),
      () => Hive.box<Object>(EchoLibraryStore.boxName).get(key),
    ]) {
      try {
        return get();
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Future<bool> _putOrFalse(String key, Object value) async {
    if (!Hive.isBoxOpen(EchoLibraryStore.boxName)) return false;
    for (final put in <Future<void> Function()>[
      () => Hive.box<dynamic>(EchoLibraryStore.boxName).put(key, value),
      () => Hive.box<Object?>(EchoLibraryStore.boxName).put(key, value),
      () => Hive.box<Object>(EchoLibraryStore.boxName).put(key, value),
    ]) {
      try {
        await put();
        return true;
      } catch (_) {
        continue;
      }
    }
    return false;
  }

  @override
  int read() {
    if (incognitoOn) return 0;
    final current = identity;
    if (current == null) return 0;
    return echoSanitizeCrossfadeSeconds(_getOrNull(keyFor(current)));
  }

  @override
  Future<bool> write(
    int seconds, {
    required String identity,
  }) async {
    // Rechecked at write time: a profile/account switch or
    // an incognito flip between the tap and the write must
    // not land the choice under the new context.
    if (incognitoOn || identity != this.identity) return false;
    if (!Hive.isBoxOpen(EchoLibraryStore.boxName)) {
      await openBoxSafely<dynamic>(EchoLibraryStore.boxName);
      if (incognitoOn || identity != this.identity) return false;
    }
    return _putOrFalse(
      keyFor(identity),
      echoSanitizeCrossfadeSeconds(seconds),
    );
  }
}

