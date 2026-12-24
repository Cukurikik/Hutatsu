import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';

/// Recent search terms, newest-first, stored locally per profile (T9).
/// Device-only: never synced, and typing suggestions are derived from
/// this list alone — no query leaves the device until the user
/// explicitly runs a search.
///
/// Privacy gates, all fail-closed:
/// - Per profile: each profile reads/writes only its own bucket
///   ([profileScopedKey]); the default profile keeps the legacy
///   `queries` key, so existing history survives untouched.
/// - Incognito is session-only for history: while it is on, nothing is
///   recorded AND the stored list is not shown (idle chips, TV recent,
///   type-ahead all read through [recent]/[suggestionsFor]).
/// - Kids identity: when [kidsIdentity] reports true — a Kids profile,
///   or identity not loaded yet (the injector defaults unknown to
///   true) — nothing is recorded or shown. Explicit [remove]/[clear]
///   still work while sealed: deleting your own history is always
///   allowed.
class SearchHistory {
  SearchHistory({
    ProfileId Function()? currentProfileId,
    bool Function()? kidsIdentity,
    bool Function()? canRecord,
  }) : _currentProfileId = currentProfileId,
       _kidsIdentity = kidsIdentity,
       _canRecord = canRecord;

  final ProfileId Function()? _currentProfileId;
  final bool Function()? _kidsIdentity;
  final bool Function()? _canRecord;

  static const String boxName = 'search_history';
  static const String _legacyKey = 'queries';
  static const int _max = 12;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  // Siklus92 RB2 lime: box terbuka tipe asing fail-closed.
  // Hive.box polos crash HiveError saat box sudah terbuka
  // sebagai tipe lain; baca kosong, tulis/hapus inert, box
  // asing utuh. Box tertutup tetap null tanpa reopen.
  Box? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box(boxName);
    } on HiveError {
      return null;
    }
  }

  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;

  String get _key => profileScopedKey(_profileId, _legacyKey);

  /// Sealed = record nothing, show nothing (incognito or Kids/unknown
  /// identity). Deletion stays available.
  bool get _sealed =>
      IncognitoMode.on ||
      (_kidsIdentity?.call() ?? false) ||
      !(_canRecord?.call() ?? true);

  List<String> _stored() {
    // Box not opened yet (boot race / test seam): fail closed with an
    // empty history instead of throwing HiveError into search.
    final box = _boxOrNull;
    if (box == null) return const [];
    final raw = box.get(_key);
    if (raw is! List) return const [];
    // Siklus83 RB2 lime: entri junk fail-closed. Stringify '$e'
    // dulu menampilkan null/angka/bool/list/map sebagai chip
    // riwayat palsu ('null' bisa diketuk jadi pencarian),
    // whitespace lolos jadi chip blank, dan duplikat beda
    // kapital / daftar >12 melanggar invarian add(). Hanya
    // String trim non-kosong yang riwayat; dedupe
    // case-insensitive simpan pertama (terbaru), cap _max.
    final seen = <String>{};
    final out = <String>[];
    for (final e in raw) {
      if (e is! String) continue;
      final q = e.trim();
      if (q.isEmpty || !seen.add(q.toLowerCase())) continue;
      out.add(q);
      if (out.length >= _max) break;
    }
    return out;
  }

  List<String> recent() => _sealed ? const [] : _stored();

  /// Local type-ahead suggestions for [query]: this profile's past
  /// searches only, prefix matches first then substring matches, each
  /// newest-first, exact query excluded. Purely local — no server is
  /// asked while typing (T9).
  List<String> suggestionsFor(String query, {int limit = 8}) {
    if (_sealed || limit <= 0) return const [];
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final prefix = <String>[];
    final contains = <String>[];
    for (final entry in _stored()) {
      final lower = entry.toLowerCase();
      if (lower == q) continue;
      if (lower.startsWith(q)) {
        prefix.add(entry);
      } else if (lower.contains(q)) {
        contains.add(entry);
      }
    }
    return [...prefix, ...contains].take(limit).toList();
  }

  Future<void> add(String query) async {
    if (_sealed) return;
    final box = _boxOrNull;
    if (box == null) return;
    final q = query.trim();
    if (q.isEmpty) return;
    final list = _stored().toList();
    // De-dupe case-insensitively, move the new term to the front.
    list.removeWhere((e) => e.toLowerCase() == q.toLowerCase());
    list.insert(0, q);
    if (list.length > _max) list.removeRange(_max, list.length);
    await box.put(_key, list);
  }

  Future<void> remove(String query) async {
    final box = _boxOrNull;
    if (box == null) return;
    final list = _stored().toList()
      ..removeWhere((e) => e.toLowerCase() == query.trim().toLowerCase());
    await box.put(_key, list);
  }

  /// Deletes this profile's history only; other profiles' buckets are
  /// untouched.
  Future<void> clear() async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.delete(_key);
  }
}
