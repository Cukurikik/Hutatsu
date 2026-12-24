import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Which sources are turned OFF for search. Default: none — every source is
/// searched. This is SEARCH-ONLY and independent of the global enable/disable,
/// so switching a source off here only hides it from search results; it stays
/// usable as the Home/active source. Backed by a tiny Hive box.
///
/// A [ChangeNotifier] so the picker sheet rebuilds live as toggles flip.
class SearchSourcePrefs extends ChangeNotifier {
  static const String boxName = 'search_prefs';
  static const String _excludedKey = 'excludedSources';

  /// Opens the box. Call once during app bootstrap before constructing.
  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  /// Null when the box is closed or was opened under a foreign type
  /// (corrupt/foreign writer, backup transfer): every read then fails
  /// closed and every write is inert instead of throwing HiveError
  /// into search callers.
  Box? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box(boxName);
    } on HiveError {
      return null;
    }
  }

  /// Only exact non-blank strings survive: junk entries (null, num,
  /// bool, Map from a foreign writer) must not stringify into fake
  /// source ids like 'null' or '123'.
  Set<String> _cleanSet(Object? raw) => raw is List
      ? {
          for (final e in raw)
            if (e is String && e.trim().isNotEmpty) e,
        }
      : <String>{};

  /// The source ids excluded from search.
  Set<String> get excluded => _cleanSet(_boxOrNull?.get(_excludedKey));

  /// True when [id] participates in search (the default for any unknown id).
  bool isIncluded(EntityId id) => !excluded.contains(id);

  /// Turn one source on/off for search.
  Future<void> setIncluded(EntityId id, bool included) async {
    final box = _boxOrNull;
    if (box == null) return;
    final set = excluded;
    if (included ? set.remove(id) : set.add(id)) {
      await box.put(_excludedKey, set.toList());
      notifyListeners();
    }
  }

  /// Turn many sources on/off for search at once (per-category select all/none).
  Future<void> setManyIncluded(Iterable<EntityId> ids, bool included) async {
    final box = _boxOrNull;
    if (box == null) return;
    final set = excluded;
    var changed = false;
    for (final id in ids) {
      changed = (included ? set.remove(id) : set.add(id)) || changed;
    }
    if (changed) {
      await box.put(_excludedKey, set.toList());
      notifyListeners();
    }
  }

  static const String _cataloguesKey = 'tvSearchCatalogues';

  /// Catalogue providers (`PreferredProvider` names, e.g. `anilist`) the TV
  /// all-sources search also runs on, each as its own row above the
  /// sources. Empty by default.
  Set<String> get catalogues => _cleanSet(_boxOrNull?.get(_cataloguesKey));

  /// Sets the catalogue providers the TV all-sources search runs on.
  Future<void> setCatalogues(Set<String> names) async {
    final box = _boxOrNull;
    if (box == null) return;
    final clean = {
      for (final n in names)
        if (n.trim().isNotEmpty) n,
    };
    final now = catalogues;
    if (now.length == clean.length && now.containsAll(clean)) return;
    await box.put(_cataloguesKey, clean.toList());
    notifyListeners();
  }
}
