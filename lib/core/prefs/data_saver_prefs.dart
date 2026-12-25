import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'resolution_px.dart';

/// T8 — one global Data Saver switch for every surface that spends the
/// user's data plan without being asked each time.
///
/// Deliberately a *policy layer*, not a rewrite of the per-surface
/// preferences: the saved quality, smart-download Wi-Fi-only flag,
/// torrent mobile-data flag and trailer-autoplay flag are never
/// overwritten. While Data Saver is on, the effective value at each
/// use site is capped/held; turning it off restores exactly what the
/// user had saved. A quality the user picks by hand inside the player
/// is an explicit choice and is never capped.
///
/// Device-level, not per-profile: a data plan belongs to the device,
/// and a profile switch must not silently re-enable heavy traffic.
class DataSaverPrefs {
  const DataSaverPrefs._();

  static const String boxName = 'data_saver_prefs';
  static const String _enabledKey = 'enabled';

  /// Highest automatic stream resolution while Data Saver is on.
  static const int qualityCapPx = 480;
  static const String qualityCapLabel = '480p';

  /// Bumped on every write so surfaces that read [enabled] during
  /// build can rebuild, same contract as `StreamingPrefs.revision`.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  // Siklus159: box bisa sudah terbuka Box<dynamic>/
  // Box<Object?>/Box<Object> oleh jalur lain, atau tipe
  // asing (Box<String>/skalar) - Hive.box polos throw
  // HiveError dan abort baca/tulis data saver. Baca/tulis
  // lewat tipe yang benar-benar terbuka; tipe asing/
  // tertutup fail-closed (enabled OFF, setEnabled no-op
  // tanpa bump revision, box asing utuh zero-write).
  static _DataSaverBox? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <_DataSaverBox Function()>[
      () => _DataSaverBox.of(Hive.box<dynamic>(boxName)),
      () => _DataSaverBox.of(Hive.box<Object?>(boxName)),
      () => _DataSaverBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return null;
  }

  /// Junk or missing storage reads OFF: Data Saver is opt-in, and a
  /// corrupt value must not silently degrade every stream.
  static bool get enabled => _boxOrNull?.get(_enabledKey) == true;

  static Future<void> setEnabled(bool value) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.put(_enabledKey, value);
    revision.value++;
  }

  /// The automatic quality preference actually used to pick a stream.
  ///
  /// Off: [saved] untouched (`null` reads as the existing 'auto').
  /// On: anything above the cap — including 'auto'/'highest', which
  /// would otherwise start on the largest stream — becomes the cap.
  /// A saved preference at or below the cap is kept as-is. When no
  /// stream exists at the cap, `pickDefault`'s closest-match rule
  /// lands on the nearest available, so playback never breaks.
  static String effectiveQuality(String? saved, {bool? saverOn}) {
    if (!(saverOn ?? enabled)) return saved ?? 'auto';
    final px = resolutionPx(saved);
    if (px == null || px > qualityCapPx) return qualityCapLabel;
    return saved!;
  }

  /// Smart downloads only start on proven-unmetered Wi-Fi while Data
  /// Saver is on, whatever the smart-downloads toggle says. The saved
  /// toggle itself is not rewritten.
  static bool effectiveWifiOnly(bool savedWifiOnly, {bool? saverOn}) =>
      savedWifiOnly || (saverOn ?? enabled);

  /// Torrents never use mobile data while Data Saver is on, whatever
  /// the torrent toggle says. The saved toggle is not rewritten.
  static bool effectiveAllowMobileData(bool savedAllow, {bool? saverOn}) =>
      savedAllow && !(saverOn ?? enabled);

  /// The Detail hero trailer does not autoplay (and therefore does
  /// not download) while Data Saver is on. Tapping it still plays.
  static bool effectiveTrailerAutoplay(bool savedAutoplay, {bool? saverOn}) =>
      savedAutoplay && !(saverOn ?? enabled);

  /// TMDB image size actually requested: one step down while Data
  /// Saver is on (w500 poster → w342, w780 backdrop → w500, TV art
  /// never past w780). Non-TMDB art has no size knob and is untouched
  /// by callers; unknown sizes pass through unchanged.
  static String effectiveTmdbSize(String size, {bool? saverOn}) {
    if (!(saverOn ?? enabled)) return size;
    return switch (size) {
      'original' || 'w1280' => 'w780',
      'w780' => 'w500',
      'w500' => 'w342',
      _ => size,
    };
  }
}

class _DataSaverBox {
  _DataSaverBox.of(Box<dynamic> box)
    : _get = ((dynamic k) => box.get(k)),
      _put = ((dynamic k, Object v) => box.put(k, v));

  final dynamic Function(dynamic) _get;
  final Future<void> Function(dynamic, Object) _put;

  dynamic get(dynamic key) => _get(key);
  Future<void> put(dynamic key, Object value) => _put(key, value);
}
