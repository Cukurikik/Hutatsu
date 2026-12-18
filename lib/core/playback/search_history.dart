import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../privacy/incognito_mode.dart';

/// Recent search terms, newest-first, stored locally. Lightweight and
/// device-only (no cloud sync needed for search history).
class SearchHistory {
  /// [canRecord] is the live privacy gate wired in DI: false for a kids
  /// profile, the isolated guest bucket, or an identity that has not
  /// finished loading — fail-closed, re-evaluated on EVERY add/read so a
  /// profile switch re-gates immediately. Null (tests, direct construction)
  /// keeps the historical incognito-only behaviour; production always
  /// passes the gate.
  SearchHistory({bool Function()? canRecord}) : _canRecord = canRecord;

  final bool Function()? _canRecord;

  bool get _allowed => !IncognitoMode.on && (_canRecord?.call() ?? true);

  static const String boxName = 'search_history';
  static const String _key = 'queries';
  static const int _max = 12;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  Box get _box => Hive.box(boxName);

  List<String> recent() {
    // Hidden, not deleted: a kids/guest/incognito session must not SEE the
    // adult profile's queries, and they return when that profile does.
    if (!_allowed) return const [];
    final raw = _box.get(_key);
    if (raw is List) {
      return raw.map((e) => '$e').where((e) => e.isNotEmpty).toList();
    }
    return const [];
  }

  Future<void> add(String query) async {
    if (!_allowed) return; // incognito/kids/guest/unloaded: don't record
    final q = query.trim();
    if (q.isEmpty) return;
    // recent() can return a `const []` (unmodifiable) when there's no history
    // yet; .toList() guarantees a growable copy so the mutations below don't
    // throw "Cannot remove from an unmodifiable list".
    final list = recent().toList();
    // De-dupe case-insensitively, move the new term to the front.
    list.removeWhere((e) => e.toLowerCase() == q.toLowerCase());
    list.insert(0, q);
    if (list.length > _max) list.removeRange(_max, list.length);
    await _box.put(_key, list);
  }

  Future<void> remove(String query) async {
    // Reads the RAW list, not recent(): recent() is privacy-gated to []
    // for kids/guest/incognito, and removing from that would wipe the
    // stored history instead of removing one entry.
    final raw = _box.get(_key);
    final list = raw is List
        ? raw.map((e) => '$e').where((e) => e.isNotEmpty).toList()
        : <String>[];
    list.removeWhere((e) => e.toLowerCase() == query.trim().toLowerCase());
    await _box.put(_key, list);
  }

  Future<void> clear() async => _box.delete(_key);
}
