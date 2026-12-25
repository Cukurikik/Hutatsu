import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'echo_library.dart';

/// Built-in Echo equalizer presets: a closed set, like the
/// playback rates and sleep-timer choices, so no caller can
/// drive the backend to an arbitrary filter chain. Gains are
/// 10-band (31 Hz..16 kHz, the Player v2 band layout) in dB
/// on a 0.5 grid inside -12..+12, with the largest boost
/// capped at +6 dB: there is no preamp stage in the Echo
/// chain (media_kit's ffmpeg build lacks the `volume`
/// libavfilter), so presets stay modest instead of stacking
/// boost into clipping.
enum EchoEqPreset {
  flat([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  bass([6, 5, 4, 2, 0, 0, 0, 0, 0, 0]),
  vocal([-2, -1, 0, 1, 3, 4, 3, 2, 0, -1]),
  bright([0, 0, 0, 0, 0, 1, 2, 4, 5, 4]),
  podcast([-4, -3, -1, 1, 3, 3, 2, 1, 0, -2]),
  night([2, 2, 1, 0, 0, 0, -1, -2, -3, -4]);

  const EchoEqPreset(this.gainsDb);

  /// Band gains low to high, matching [echoEqBandHz].
  final List<double> gainsDb;

  bool get isFlat => this == EchoEqPreset.flat;
}

/// Band centre frequencies, low to high.
const List<int> echoEqBandHz = [
  31,
  62,
  125,
  250,
  500,
  1000,
  2000,
  4000,
  8000,
  16000,
];

/// Sanitizes a stored preset name. Anything that is not
/// exactly a known preset name — a number, a hostile string,
/// a preset from a newer build — reads as null and the
/// caller falls back to flat.
EchoEqPreset? echoSanitizeEqPreset(Object? raw) {
  if (raw is! String) return null;
  for (final preset in EchoEqPreset.values) {
    if (preset.name == raw) return preset;
  }
  return null;
}

/// The mpv `af` chain for [preset]: one lavfi `equalizer`
/// filter per non-zero band, the Player v2 pattern. Flat is
/// the empty chain — no filter at all, so the default path
/// is byte-identical to before EQ existed and a missing
/// equalizer filter can never silence flat playback. Only
/// an explicit listener choice adds filters.
String echoEqAfChain(EchoEqPreset preset) {
  final filters = <String>[];
  for (var i = 0; i < echoEqBandHz.length; i++) {
    final gain = preset.gainsDb[i];
    if (gain == 0) continue;
    final text = gain == gain.roundToDouble()
        ? gain.toInt().toString()
        : gain.toString();
    filters.add('equalizer=f=${echoEqBandHz[i]}:t=o:w=1:g=$text');
  }
  if (filters.isEmpty) return '';
  return 'lavfi=[${filters.join(',')}]';
}

/// Persistence seam for the Echo EQ preset, mirroring
/// [EchoRatePersistence]: keyed by owner-scoped identity,
/// null identity is fail-closed, incognito is session-only
/// (the choice still applies live, it is just never read
/// from or written to storage).
abstract interface class EchoEqPersistence {
  String? get identity;
  bool get incognitoOn;
  EchoEqPreset? read();
  Future<bool> write(EchoEqPreset preset, {required String identity});
}

/// Hive-backed [EchoEqPersistence] in the existing
/// backup-excluded `echo_library` box, under its own
/// per-identity key. Only the preset name is stored: no
/// track title, stream URL or header ever reaches it.
class EchoEqStore implements EchoEqPersistence {
  EchoEqStore({
    String? Function()? currentIdentity,
    bool Function()? incognito,
  }) : _currentIdentity = currentIdentity,
       _incognito = incognito;

  static const String keyPrefix = '__echo_eq__:';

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

  _EchoEqBox? get _boxOrNull => _EchoEqBox.open();

  @override
  EchoEqPreset? read() {
    if (incognitoOn) return null;
    final current = identity;
    if (current == null) return null;
    final box = _boxOrNull;
    if (box == null) return null;
    return echoSanitizeEqPreset(box.get(keyFor(current)));
  }

  @override
  Future<bool> write(
    EchoEqPreset preset, {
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
    await box.put(keyFor(identity), preset.name);
    return true;
  }
}

/// Whitelist adapter: hanya box dynamic/Object?/Object yang
/// disentuh. Box tipe asing (mis. `Box<String>` nama sama)
/// fail-closed: baca null, tulis false dan box asing utuh,
/// bukan throw dari `Hive.box<dynamic>`.
final class _EchoEqBox {
  _EchoEqBox(this._get, this._put);
  final Object? Function(String key) _get;
  final Future<void> Function(String key, String value) _put;

  static _EchoEqBox? open() {
    if (!Hive.isBoxOpen(EchoLibraryStore.boxName)) return null;
    for (final make in <_EchoEqBox Function()>[
      () {
        final b = Hive.box<dynamic>(EchoLibraryStore.boxName);
        return _EchoEqBox(b.get, b.put);
      },
      () {
        final b = Hive.box<Object?>(EchoLibraryStore.boxName);
        return _EchoEqBox(b.get, b.put);
      },
      () {
        final b = Hive.box<Object>(EchoLibraryStore.boxName);
        return _EchoEqBox(b.get, (k, v) => b.put(k, v));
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
  Future<void> put(String key, String value) => _put(key, value);
}
