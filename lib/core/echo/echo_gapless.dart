import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'echo_library.dart';

/// Echo gapless preload window in wall-clock seconds: the
/// next track resolves and opens paused on a second backend
/// once this much of the current track is left, so the
/// completion swap only has to press play. Twenty seconds
/// covers a slow extension resolve plus stream open without
/// holding a second player for most of the track. Gapless
/// is opt-in and off by default: with it off the player
/// never creates a second backend for a transition and the
/// ordinary completion advance is byte-identical to before.
const int echoGaplessPreloadSeconds = 20;

/// Sanitizes a stored gapless choice. Only the exact bool
/// true arms it; a number, a string, a hostile or corrupt
/// value, or a choice from a newer build reads as off,
/// fail-closed.
bool echoSanitizeGapless(Object? raw) => raw == true;

/// A gapless preload that may start now: resolve and open
/// queue entry [nextIndex] paused, swap on completion.
class EchoGaplessPlan {
  const EchoGaplessPlan({required this.nextIndex});

  final int nextIndex;
}

/// Pure eligibility for starting a gapless preload from a
/// position tick. Returns null — no preload, the ordinary
/// completion advance owns the transition — unless every
/// condition holds:
///
/// - gapless is armed and crossfade is off (the two are
///   mutually exclusive transitions; an armed crossfade
///   already preloads and overlaps, so gapless never
///   double-preloads behind it);
/// - playback is actually playing, no sleep-at-end-of-track
///   is armed (sleep wins), repeat is not one (the same
///   track restarting resolves fresh, never from a preload);
/// - the duration is known and the remaining track time is
///   inside the preload window. Position advances at [rate]
///   times wall-clock, so the window is
///   `echoGaplessPreloadSeconds * rate` of track time;
/// - a next entry exists: `index + 1`, or the wrap to 0
///   under repeat-all without shuffle. A shuffle wrap is
///   skipped honestly — the next lap reshuffles, so there
///   is no known next track to preload — and a single-track
///   repeat-all wrap onto itself is skipped;
/// - the next track is neither gated nor unplayable.
EchoGaplessPlan? echoGaplessPlan({
  required bool enabled,
  required int crossfadeSeconds,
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
  if (!enabled || crossfadeSeconds != 0) return null;
  if (!playing || sleepAtEndOfTrack) return null;
  if (repeat == EchoRepeatMode.one) return null;
  // The offered rate contract is 0.5x-2x (echoSanitizeRate);
  // a finite rate outside it is corrupt/hostile and an
  // extreme one overflows the window to Infinity, whose
  // round() throws on the position tick. Fail closed:
  // the ordinary completion advance owns the transition.
  if (!rate.isFinite || rate < 0.5 || rate > 2.0) return null;
  if (duration <= Duration.zero) return null;
  if (position < Duration.zero) return null;
  final remaining = duration - position;
  if (remaining <= Duration.zero) return null;
  final window = Duration(
    microseconds:
        (echoGaplessPreloadSeconds *
                rate *
                Duration.microsecondsPerSecond)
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
  return EchoGaplessPlan(nextIndex: nextIndex);
}

/// Persistence seam for the Echo gapless choice, mirroring
/// the crossfade seam: keyed by owner-scoped identity, null
/// identity is fail-closed, incognito is session-only (the
/// choice still applies live, it is just never read from or
/// written to storage).
abstract interface class EchoGaplessPersistence {
  String? get identity;
  bool get incognitoOn;
  bool read();
  Future<bool> write(bool enabled, {required String identity});
}

/// Hive-backed [EchoGaplessPersistence] in the existing
/// backup-excluded `echo_library` box, under its own
/// per-identity key. Only the bool is stored: no track
/// title, stream URL or header ever reaches it.
class EchoGaplessStore implements EchoGaplessPersistence {
  EchoGaplessStore({
    String? Function()? currentIdentity,
    bool Function()? incognito,
  }) : _currentIdentity = currentIdentity,
       _incognito = incognito;

  static const String keyPrefix = '__echo_gapless__:';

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

  _EchoGaplessBox? get _boxOrNull => _EchoGaplessBox.open();

  @override
  bool read() {
    if (incognitoOn) return false;
    final current = identity;
    if (current == null) return false;
    final box = _boxOrNull;
    if (box == null) return false;
    return echoSanitizeGapless(box.get(keyFor(current)));
  }

  @override
  Future<bool> write(
    bool enabled, {
    required String identity,
  }) async {
    // Rechecked at write time: a profile/account switch or
    // an incognito flip between the tap and the write must
    // not land the choice under the new context.
    if (incognitoOn || identity != this.identity) return false;
    var box = _boxOrNull;
    if (box == null && Hive.isBoxOpen(EchoLibraryStore.boxName)) {
      return false;
    }
    if (box == null) {
      if (Hive.isBoxOpen(EchoLibraryStore.boxName)) return false;
      await openBoxSafely<dynamic>(EchoLibraryStore.boxName);
      if (incognitoOn || identity != this.identity) return false;
      box = _boxOrNull;
      if (box == null) return false;
    }
    await box.put(keyFor(identity), enabled);
    return true;
  }
}

/// Whitelist adapter: hanya box dynamic/Object?/Object yang
/// disentuh. Box tipe asing (mis. `Box<String>` nama sama)
/// fail-closed: baca false, tulis false dan box asing utuh,
/// bukan throw dari `Hive.box<dynamic>`.
final class _EchoGaplessBox {
  _EchoGaplessBox(this._get, this._put);
  final Object? Function(String key) _get;
  final Future<void> Function(String key, bool value) _put;

  static _EchoGaplessBox? open() {
    if (!Hive.isBoxOpen(EchoLibraryStore.boxName)) return null;
    for (final make in <_EchoGaplessBox Function()>[
      () {
        final b = Hive.box<dynamic>(EchoLibraryStore.boxName);
        return _EchoGaplessBox(b.get, b.put);
      },
      () {
        final b = Hive.box<Object?>(EchoLibraryStore.boxName);
        return _EchoGaplessBox(b.get, b.put);
      },
      () {
        final b = Hive.box<Object>(EchoLibraryStore.boxName);
        return _EchoGaplessBox(b.get, (k, v) => b.put(k, v));
      },
    ]) {
      try {
        return make();
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Object? get(String key) => _get(key);
  Future<void> put(String key, bool value) => _put(key, value);
}
