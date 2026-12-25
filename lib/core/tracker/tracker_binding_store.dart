import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Persists the user's manual "this show = that tracker entry" corrections
/// (the match-fixer), keyed by `sourceId|showUrl`. The value maps each
/// tracker's `displayName` to the chosen tracker-native id, so a wrong
/// auto-match (typically the wrong season) can be pinned once and reused on
/// every later open. Empty/absent = fall back to automatic malId/title
/// resolution, i.e. exactly today's behaviour.
class TrackerBindingStore {
  static const String boxName = 'tracker_bindings';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  /// jarum142: the box may already be open as a typed box (or
  /// not open at all). A plain Hive.box call then throws
  /// HiveError, aborting the synchronous UI reads and the
  /// documented empty/absent fallback to automatic resolution.
  /// Only the untyped / Object spellings can hold our pin maps;
  /// any other open type reads as absent and refuses writes.
  Box<dynamic>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  Box<dynamic> get _boxForWrite {
    final box = _boxOrNull;
    if (box == null) {
      // jarum142: never write into a foreign-typed box, and
      // never let a pin look saved or removed when it was not.
      throw StateError('tracker_bindings unavailable');
    }
    return box;
  }

  // S100 jarum100: komponen kunci spasi tepi beda pin
  // untuk show yang sama — trim kanonik di keyOf dan
  // di semua pintu get/set/remove/clear.
  static String keyOf(SourceId sourceId, ShowUrl showUrl) =>
      '${sourceId.value.trim()}|${showUrl.value.trim()}';

  static String _key(String key) => key.trim();

  /// The pinned `{trackerName: id}` map for a show, or empty when none set.
  Map<String, String> get(String key) {
    final box = _boxOrNull;
    if (box == null) return const {};
    final raw = box.get(_key(key));
    if (raw is! Map) return const {};
    // S96 jarum96: pin kosong/spasi + nama tracker
    // kosong dibuang — bukan ikatan entri karangan.
    // S99 jarum99: kunci legacy ' Fake ' tidak ter-trim —
    // get/remove/set beda nama, pin tidak terhapus.
    return {
      for (final e in raw.entries)
        if (e.key is String &&
            (e.key as String).trim().isNotEmpty &&
            trackerPinnedIdText(e.value) != null)
          (e.key as String).trim(): trackerPinnedIdText(e.value)!.value,
    };
  }

  /// Pin [trackerName] → [id] for a show, merged with any existing pins.
  Future<void> set(String key, String trackerName, EntityId id) async {
    // S97 jarum97: pin kosong/nama kosong jalur tulis
    // menimpa pin sah lalu dibuang get() — pin hilang
    // senyap. Tolak di pintu tulis, trim yang sah.
    final name = trackerName.trim();
    final pin = trackerPinnedIdText(id.value);
    if (name.isEmpty || pin == null) return;
    final box = _boxForWrite;
    final next = Map<String, String>.from(get(key));
    next[name] = pin.value;
    await box.put(_key(key), next);
  }

  /// Drop only [trackerName]'s pin for a show, leaving the other trackers'
  /// pins in place. Used when one tracker's entry is removed — keeping the pin
  /// would re-bind the next fetch to an entry that no longer exists.
  Future<void> remove(String key, String trackerName) async {
    // S99 jarum99: remove nama spasi harus mengenai pin
    // yang sama dengan set/get yang sudah trim.
    final name = trackerName.trim();
    if (name.isEmpty) return;
    final box = _boxForWrite;
    final next = Map<String, String>.from(get(key));
    if (next.remove(name) == null) return;
    next.isEmpty ? await box.delete(_key(key)) : await box.put(_key(key), next);
  }

  Future<void> clear(String key) async {
    await _boxForWrite.delete(_key(key));
  }
}

