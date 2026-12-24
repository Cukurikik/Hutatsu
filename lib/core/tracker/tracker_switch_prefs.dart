import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// Remembers which list the My List screen was last switched to (own list vs
/// a tracker), so the tracker switcher re-opens where the viewer left it.
class TrackerSwitchPrefs {
  const TrackerSwitchPrefs._();

  static const String boxName = 'tracker_switch_prefs';
  static const String _key = 'lastTracker';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  static _TrackerSwitchBox get _box => const _TrackerSwitchBox();

  // Siklus123: satu definisi normalisasi fail-closed —
  // nama kosong/spasi-saja dari box rusak/restore tidak
  // pernah match displayName persis, restore mati
  // diam-diam permanen. Trim; kosong berarti own list.
  static String? _normalized(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Display name of the last-picked tracker, or null for the own list.
  static String? lastTracker() => _normalized(_box.get(_key));

  static Future<void> saveLastTracker(String? displayName) async {
    try {
      final normalized = _normalized(displayName);
      if (normalized == null) {
        await _box.delete(_key);
      } else {
        await _box.put(_key, normalized);
      }
    } catch (_) {
      // Remembering the view is optional; selecting a list must still work.
    }
  }
}

// Siklus149: box tracker_switch_prefs yang terbuka tipe
// asing/tertutup fail-closed own list, bukan throw
// HiveError mentah dari Hive.box polos. Hanya ejaan
// dynamic/Object?/Object yang sah dibaca-ditulis; tipe
// asing zero-write, box asing utuh.
class _TrackerSwitchBox {
  const _TrackerSwitchBox();

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(TrackerSwitchPrefs.boxName)) return null;
    try {
      return Hive.box<dynamic>(TrackerSwitchPrefs.boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(TrackerSwitchPrefs.boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(TrackerSwitchPrefs.boxName);
    } on HiveError {
      return null;
    }
  }

  dynamic get(dynamic key) => _raw?.get(key);

  Future<void> put(dynamic key, dynamic value) async {
    await _raw?.put(key, value);
  }

  Future<void> delete(dynamic key) async {
    await _raw?.delete(key);
  }
}
