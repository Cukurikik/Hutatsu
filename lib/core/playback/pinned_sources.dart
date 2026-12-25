import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Source IDs the user pinned to the top of the source picker. Device-local,
/// order preserved (newest pin last). [notifier] lets the picker rebuild live.
abstract final class PinnedSources {
  static const String boxName = 'pinned_sources';
  static const String _key = 'ids';

  static final ValueNotifier<List<String>> notifier = ValueNotifier(const []);

  /// Only exact non-blank strings survive; junk entries (null/num/bool/Map
  /// from a corrupt or foreign write) must never stringify into fake ids
  /// like 'null'/'123'. Duplicates collapse, order preserved.
  static List<String> _cleanIds(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    return [
      for (final e in raw)
        if (e is String && e.trim().isNotEmpty && seen.add(e)) e,
    ];
  }

  /// Null when the box is already open with a foreign type; callers fail
  /// closed instead of crashing the source picker with a HiveError.
  static Future<WhitelistedBox?> _boxOrNull() async {
    try {
      if (Hive.isBoxOpen(boxName)) {
        return WhitelistedBox.openOrNull(boxName);
      }
      await openBoxSafely(boxName);
      return WhitelistedBox.openOrNull(boxName);
    } on HiveError {
      return null;
    }
  }

  static Future<void> init() async {
    final box = await _boxOrNull();
    notifier.value = box == null ? const [] : _cleanIds(box.get(_key));
  }

  static bool isPinned(EntityId id) => notifier.value.contains(id);

  static Future<void> toggle(EntityId id) async {
    if (id.trim().isEmpty) return;
    final box = await _boxOrNull();
    if (box == null) return;
    final list = List<String>.of(notifier.value);
    if (!list.remove(id)) list.add(id);
    notifier.value = list;
    await box.put(_key, list);
  }
}

