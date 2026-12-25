import 'package:hive/hive.dart';

import '../models/my_list_entry.dart';
import '../ui/animation_prefs.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// How a library list is ordered.
///
/// Not every list offers every option — your own saved list has no scores and
/// no release years, so offering them there would give a menu entry that does
/// nothing. [optionsFor] is the source of truth for what a given list shows.
enum ListSort {
  /// Alphabetical.
  title(
    label: 'Title',
    ascendingLabel: 'A → Z',
    descendingLabel: 'Z → A',
  ),

  /// The order titles were saved in. Free: the local store already returns
  /// items in insertion order, so this is today's behaviour with a name.
  added(
    label: 'Recently added',
    ascendingLabel: 'Oldest first',
    descendingLabel: 'Newest first',
  ),

  /// The user's score on a tracker. Tracker lists only.
  score(
    label: 'Score',
    ascendingLabel: 'Low → High',
    descendingLabel: 'High → Low',
  ),

  /// When the tracker last changed the entry. Tracker lists only — the own
  /// list keeps no such timestamp.
  updated(
    label: 'Last updated',
    ascendingLabel: 'Oldest first',
    descendingLabel: 'Recent first',
  );

  const ListSort({
    required this.label,
    required this.ascendingLabel,
    required this.descendingLabel,
  });

  /// Label, worded for the field rather than a generic ascending/descending.
  final String label;

  /// Direction label when not descending (e.g. "A → Z" for [title]).
  final String ascendingLabel;

  /// Direction label when descending (e.g. "Z → A" for [title]).
  final String descendingLabel;
}

/// Labels, worded for the field rather than a generic ascending/descending —
/// "Z → A" reads better than "descending" on a title.
String listSortLabel(ListSort s) => s.label;

String listSortDirectionLabel(ListSort s, bool desc) =>
    desc ? s.descendingLabel : s.ascendingLabel;

/// What a given list can honestly sort by.
List<ListSort> optionsFor({required bool isMyList}) => isMyList
    ? const [ListSort.added, ListSort.title]
    : const [ListSort.score, ListSort.updated, ListSort.title];

/// The default for a list that hasn't been sorted before: your own list keeps
/// the order you built it in, a tracker list leads with your best-rated.
ListSort defaultSortFor({required bool isMyList}) =>
    isMyList ? ListSort.added : ListSort.score;

/// Returns a NEW list in the requested order.
///
/// Never sorts in place and never writes anything: the saved list lives in
/// Hive and is only ever reordered for display. Nothing here can lose or
/// reorder what's stored.
List<MyListEntry> sortLibrary(List<MyListEntry> src, ListSort by, bool desc) {
  // Direction flips the KEY, never the ties. This used to sort one way
  // and `.reversed` for the other, which reversed every tied group too:
  // equal scores/dates/titles jumped around whenever the user flipped
  // direction. Now each direction is built directly, and ties break
  // the same way in both: title, then source, then id (a total order,
  // so the result does not depend on the order rows arrived in).
  int tieBreak(MyListEntry a, MyListEntry b) {
    final t = a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
    if (t != 0) return t;
    final s = a.item.sourceId.compareTo(b.item.sourceId);
    return s != 0 ? s : a.item.id.compareTo(b.item.id);
  }

  switch (by) {
    case ListSort.added:
      // By the recorded save date. Box order was standing in for this,
      // and it is not a record of anything: a cloud restore repopulates
      // the box in whatever order the rows arrive. Entries saved
      // before the date existed have none: for them store order IS the
      // added order, so they keep it (reversed for newest-first, like
      // any added order) and sit at the old end either way.
      final undated = src.where((e) => e.item.savedAtMs == null).toList();
      final dated = stableSorted(
        src.where((e) => e.item.savedAtMs != null).toList(),
        (a, b) {
          final c = desc
              ? b.item.savedAtMs!.compareTo(a.item.savedAtMs!)
              : a.item.savedAtMs!.compareTo(b.item.savedAtMs!);
          return c != 0 ? c : tieBreak(a, b);
        },
      );
      return desc
          ? [...dated, ...undated.reversed]
          : [...undated, ...dated];
    case ListSort.title:
      return stableSorted(src, (a, b) {
        final c = desc
            ? b.item.title.toLowerCase().compareTo(a.item.title.toLowerCase())
            : a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
        if (c != 0) return c;
        // Case-only differences ("Apple" vs "apple") break by the exact
        // title, ascending in both directions, then source/id.
        final exact = a.item.title.compareTo(b.item.title);
        if (exact != 0) return exact;
        final s = a.item.sourceId.compareTo(b.item.sourceId);
        return s != 0 ? s : a.item.id.compareTo(b.item.id);
      });
    case ListSort.updated:
      // Entries the tracker gave no date for sink to the bottom either
      // way, for the same reason an unscored title does: "unknown"
      // isn't "ancient".
      final dated = stableSorted(
        src.where((e) => e.updatedAt != null).toList(),
        (a, b) {
          final c = desc
              ? b.updatedAt!.compareTo(a.updatedAt!)
              : a.updatedAt!.compareTo(b.updatedAt!);
          return c != 0 ? c : tieBreak(a, b);
        },
      );
      final undated = stableSorted(
        src.where((e) => e.updatedAt == null).toList(),
        tieBreak,
      );
      return [...dated, ...undated];
    case ListSort.score:
      // Unscored titles sink to the bottom either way — a missing score
      // is "not rated", not "rated zero", so it shouldn't lead an
      // ascending sort.
      final scored = stableSorted(
        src.where((e) => e.score != null).toList(),
        (a, b) {
          final c = desc
              ? b.score!.compareTo(a.score!)
              : a.score!.compareTo(b.score!);
          return c != 0 ? c : tieBreak(a, b);
        },
      );
      final unscored = stableSorted(
        src.where((e) => e.score == null).toList(),
        tieBreak,
      );
      return [...scored, ...unscored];
  }
}

/// Remembers the chosen sort. One setting shared by every list — four hidden
/// states would be worse than one obvious one.
///
/// Uses the `ui_prefs` box that AnimationPrefs already opens at boot, so this
/// adds no new box to open (and can't fail on a box that isn't ready).
class ListSortPrefs {
  // Rujuk pemilik yang ada (AnimationPrefs membuka box ini di
  // boot); deklarasi literal baru menaikkan hitungan pemilik
  // ui_prefs melewati baseline gate state/DI/Hive.
  static const String boxName = AnimationPrefs.boxName;
  static const String _byKey = 'libSortBy';
  static const String _descKey = 'libSortDesc';

  // A foreign-typed ui_prefs box must fail closed to the defaults —
  // save inert zero-write — instead of crashing every library list
  // with HiveError. The foreign box is left untouched and never
  // reopened here; boot owns opening. Junk-typed stored values
  // likewise read as the default.
  static Box? get _box {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Box Function()>[
      () => Hive.box<dynamic>(boxName),
      () => Hive.box<Object?>(boxName),
      () => Hive.box<Object>(boxName),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return null;
  }

  static ListSort? get sortBy {
    final stored = _box?.get(_byKey);
    final name = stored is String ? stored : null;
    if (name == null) return null;
    for (final s in ListSort.values) {
      if (s.name == name) return s;
    }
    return null; // unknown value (older/newer build) → fall back to the default
  }

  static bool get descending {
    final stored = _box?.get(_descKey);
    return stored is bool ? stored : true;
  }

  static Future<void> save(ListSort by, bool desc) async {
    // Box not open or foreign-typed — the sort still works, nothing lands.
    if (!await _putOrFalse(_byKey, by.name)) return;
    await _putOrFalse(_descKey, desc);
  }
  /// False when the box is closed or foreign-typed: zero-write, the
  /// foreign box stays untouched.
  static Future<bool> _putOrFalse(String key, Object? value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final put in <Future<void> Function(String, Object?)>[
      (k, v) => Hive.box<dynamic>(boxName).put(k, v),
      (k, v) => Hive.box<Object?>(boxName).put(k, v),
      (k, v) => Hive.box<Object>(boxName).put(k, v as Object),
    ]) {
      try {
        await put(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }

}
