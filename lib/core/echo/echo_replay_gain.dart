import 'dart:math';

import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'echo_library.dart';

/// Echo replay gain: opt-in loudness normalization from
/// gain metadata an extension supplies per track. The host
/// never invents loudness data and never analyzes audio:
/// a track without valid metadata plays at exactly the
/// old volume, and with the setting off (the default) the
/// backend volume is never touched for gain at all.
///
/// The accepted gain range in decibels. A value outside it
/// is not a plausible track gain; it reads as absent.
const double echoReplayGainMinDb = -24;
const double echoReplayGainMaxDb = 12;

/// Sanitizes one extension-supplied gain value. Only a
/// finite number inside [echoReplayGainMinDb]..[echoReplayGainMaxDb]
/// is honoured; a string, NaN, infinity, a bool, or an
/// out-of-range hostile value reads as null (no metadata),
/// so the track plays at full volume exactly as before.
double? echoSanitizeReplayGainDb(Object? raw) {
  if (raw is! num) return null;
  final db = raw.toDouble();
  if (!db.isFinite || db < echoReplayGainMinDb || db > echoReplayGainMaxDb) {
    return null;
  }
  return db;
}

/// Reads the optional gain from one extension track entry:
/// `replayGainDb` first, then `loudnessDb`, both meaning
/// "decibels of gain to apply to this track" (negative for
/// a loud track). The first field that sanitizes wins; an
/// entry with neither, or only invalid values, has no gain.
double? echoReplayGainDbFromEntry(Map<dynamic, dynamic> entry) =>
    echoSanitizeReplayGainDb(entry['replayGainDb']) ??
    echoSanitizeReplayGainDb(entry['loudnessDb']);

/// Volume factor for a gain in decibels: `10^(dB/20)`,
/// clamped to `0.1..1.0`. The factor never exceeds 1.0:
/// a positive gain (a quiet track) is honestly capped at
/// full volume instead of boosting into clipping, so
/// replay gain here only ever turns loud tracks down.
/// Absent or invalid metadata is exactly 1.0.
double echoReplayGainFactor(double? db) {
  final sanitized = echoSanitizeReplayGainDb(db);
  if (sanitized == null) return 1.0;
  final factor = pow(10, sanitized / 20).toDouble();
  if (!factor.isFinite) return 1.0;
  return factor.clamp(0.1, 1.0);
}

/// Sanitizes a stored replay-gain choice. Only the exact
/// bool true arms it; anything else reads as off,
/// fail-closed, mirroring the gapless choice.
bool echoSanitizeReplayGain(Object? raw) => raw == true;

/// Persistence seam for the Echo replay-gain choice,
/// mirroring the gapless seam: keyed by owner-scoped
/// identity, null identity is fail-closed, incognito is
/// session-only (the choice still applies live, it is
/// just never read from or written to storage).
abstract interface class EchoReplayGainPersistence {
  String? get identity;
  bool get incognitoOn;
  bool read();
  Future<bool> write(bool enabled, {required String identity});
}

/// Hive-backed [EchoReplayGainPersistence] in the existing
/// backup-excluded `echo_library` box, under its own
/// per-identity key. Only the bool is stored: no track
/// title, gain value, stream URL or header ever reaches it.
class EchoReplayGainStore implements EchoReplayGainPersistence {
  EchoReplayGainStore({
    String? Function()? currentIdentity,
    bool Function()? incognito,
  }) : _currentIdentity = currentIdentity,
       _incognito = incognito;

  static const String keyPrefix = '__echo_replay_gain__:';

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

  // Siklus199: echo_library bersama bisa sudah terbuka jalur
  // Box<dynamic>/Box<Object?>/Box<Object> oleh jalur lain, atau
  // tipe asing (Box<int>/skalar) - Hive.box<dynamic> polos throw
  // HiveError dan bocor lewat read/write. Baca/tulis lewat tipe
  // benar-benar; tipe asing fail-closed (default, tulis ditolak,
  // box asing utuh zero-write), tertutup dibuka lagi seperti semula.
  _ReplayGainBox? get _boxOrNull {
    if (!Hive.isBoxOpen(EchoLibraryStore.boxName)) return null;
    for (final open in <_ReplayGainBox Function()>[
      () => _ReplayGainBox.of(
        Hive.box<dynamic>(EchoLibraryStore.boxName),
      ),
      () => _ReplayGainBox.of(
        Hive.box<Object?>(EchoLibraryStore.boxName),
      ),
      () => _ReplayGainBox.of(
        Hive.box<Object>(EchoLibraryStore.boxName),
      ),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return null;
  }

  @override
  bool read() {
    if (incognitoOn) return false;
    final current = identity;
    if (current == null) return false;
    final box = _boxOrNull;
    if (box == null) return false;
    return echoSanitizeReplayGain(box.get(keyFor(current)));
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
      // Open but foreign-typed: fail closed, never reopen/quarantine it.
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

class _ReplayGainBox {
  _ReplayGainBox.of(Box<dynamic> box)
    : _get = ((dynamic k) => box.get(k)),
      _put = ((dynamic k, Object v) => box.put(k, v));

  final dynamic Function(dynamic) _get;
  final Future<void> Function(dynamic, Object) _put;

  dynamic get(dynamic key) => _get(key);
  Future<void> put(dynamic key, Object value) => _put(key, value);
}
