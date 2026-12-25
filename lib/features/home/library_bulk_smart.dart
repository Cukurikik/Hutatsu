import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../core/hive/safe_box.dart';
import '../../core/models/media_item.dart';
import '../../core/models/watch_status.dart';
import 'cubit/my_list_cubit.dart';

/// UX20 — bulk selection + rule-based smart lists for the Library
/// (My List, phone). Deliberately separate from user categories
/// ([CategoryStore] assignments are manual membership) and from tracker
/// custom lists: a smart list stores only a rule, and its contents are
/// always re-derived from the entries already on screen, so it can never
/// resurrect a title the library itself is not showing.
///
/// Gate (fail-closed): bulk actions and smart lists exist only while the
/// identity is loaded and incognito is off (gate umur dihapus total,
/// owner 20 Des). Anything else — including "we don't know yet" —
/// closes the gate: no smart tab, no selection, no bulk action, and the
/// store refuses reads/writes. Incognito therefore never persists a
/// smart list or a selection.

/// Pure gate decision, kept separate so tests pin every combination.
bool libraryBulkGateOpen({
  required bool identityLoaded,
  required bool incognito,
}) => identityLoaded && !incognito;

/// Strips control / bidi-override characters and caps length. Names and
/// genre rules are user text that ends up in tabs and dialogs; they must
/// never be able to spoof surrounding UI.
String sanitizeSmartListText(String raw, {int maxLength = 60}) {
  final cleaned = raw
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F-\u009F\u202A-\u202E\u2066-\u2069]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.length <= maxLength) return cleaned;
  return cleaned.substring(0, maxLength).trim();
}

/// One rule. Every set field must match (AND); unset fields match
/// everything. A rule with nothing set matches the whole (gated) library.
class SmartListRule {
  const SmartListRule({
    this.status,
    this.unwatchedOnly = false,
    this.minScore,
    this.genre,
  }) : assert(minScore == null || (minScore >= 0 && minScore <= 100));

  /// Exact library status, or null for any.
  final WatchStatus? status;

  /// "Belum ditonton": planned or saved without a status, and no watched
  /// progress recorded. Completed/watching/paused/dropped never match.
  final bool unwatchedOnly;

  /// Minimum community score on the 0..100 scale ([MediaItem.score] /
  /// tracker entry score). Unknown score never satisfies a minimum —
  /// guessing would put unrated titles into a "top rated" list.
  final int? minScore;

  /// Genre name, matched case-insensitively against [MediaItem.genres].
  final String? genre;

  bool matches(MyListEntry entry, {required bool gateOpen}) {
    if (!gateOpen) return false;
    if (status != null && entry.status != status) return false;
    if (unwatchedOnly) {
      final s = entry.status;
      if (s != null && s != WatchStatus.planning) return false;
      if ((entry.progress ?? 0) > 0) return false;
    }
    if (minScore != null) {
      final score = entry.score ?? entry.item.score?.toDouble();
      if (score == null || score < minScore!) return false;
    }
    final wanted = genre?.trim().toLowerCase();
    if (wanted != null && wanted.isNotEmpty) {
      final hit = entry.item.genres.any(
        (g) => g.trim().toLowerCase() == wanted,
      );
      if (!hit) return false;
    }
    return true;
  }

  Map<String, dynamic> toMap() => {
    if (status != null) 'status': status!.name,
    if (unwatchedOnly) 'unwatched': true,
    if (minScore != null) 'minScore': minScore,
    if (genre != null && genre!.isNotEmpty) 'genre': genre,
  };

  /// Strict parse: a malformed stored rule drops the whole list rather
  /// than silently widening it (e.g. a corrupt minScore must not turn a
  /// "top rated" list into "everything").
  static SmartListRule? fromMap(Object? raw) {
    if (raw == null) return const SmartListRule();
    if (raw is! Map) return null;
    WatchStatus? status;
    final rawStatus = raw['status'];
    if (rawStatus != null) {
      if (rawStatus is! String) return null;
      status = watchStatusFromName(rawStatus);
      if (status == null) return null;
    }
    final rawUnwatched = raw['unwatched'];
    if (rawUnwatched != null && rawUnwatched is! bool) return null;
    int? minScore;
    final rawScore = raw['minScore'];
    if (rawScore != null) {
      if (rawScore is! num) return null;
      minScore = rawScore.toInt();
      if (minScore < 0 || minScore > 100) return null;
    }
    String? genre;
    final rawGenre = raw['genre'];
    if (rawGenre != null) {
      if (rawGenre is! String) return null;
      genre = sanitizeSmartListText(rawGenre, maxLength: 40);
      if (genre.isEmpty) genre = null;
    }
    return SmartListRule(
      status: status,
      unwatchedOnly: rawUnwatched == true,
      minScore: minScore,
      genre: genre,
    );
  }
}

/// One saved smart list: a name plus its rule. Never stores titles.
class SmartList {
  const SmartList({required this.id, required this.name, required this.rule});

  final String id;
  final String name;
  final SmartListRule rule;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'rule': rule.toMap(),
  };

  static SmartList? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || name is! String) return null;
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(id)) return null;
    final cleanName = sanitizeSmartListText(name);
    if (cleanName.isEmpty) return null;
    final rule = SmartListRule.fromMap(raw['rule']);
    if (rule == null) return null;
    return SmartList(id: id, name: cleanName, rule: rule);
  }
}


class SmartListStore {
  SmartListStore({
    required String? Function() identity,
    required bool Function() gateOpen,
  }) : _identity = identity,
       _gateOpen = gateOpen;

  final String? Function() _identity;
  final bool Function() _gateOpen;

  static const String boxName = 'library_smart_lists';
  static const int maxLists = 50;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  /// Bumped on every change so the Library rebuilds its tabs.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static String keyForIdentity(String identity) =>
      'sl:${sha256.convert(utf8.encode(identity)).toString().substring(0, 32)}';

  String? get _key {
    final identity = _identity();
    if (identity == null || identity.isEmpty) return null;
    return keyForIdentity(identity);
  }


  /// menyentuh box asing dan tanpa membuka box dari sini.
  Object? _getOrNull(dynamic key) {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Object? Function(dynamic) Function()>[
      () => Hive.box<dynamic>(boxName).get,
      () => Hive.box<Object?>(boxName).get,
      () => Hive.box<Object>(boxName).get,
    ]) {
      try {
        return open()(key);
      } catch (_) {}
    }
    return null;
  }

  Future<bool> _putOrFalse(dynamic key, Object value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(dynamic, Object) Function()>[
      () => Hive.box<dynamic>(boxName).put,
      () => Hive.box<Object?>(boxName).put,
      () => Hive.box<Object>(boxName).put,
    ]) {
      try {
        await open()(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }

  Future<bool> _deleteOrFalse(dynamic key) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(dynamic) Function()>[
      () => Hive.box<dynamic>(boxName).delete,
      () => Hive.box<Object?>(boxName).delete,
      () => Hive.box<Object>(boxName).delete,
    ]) {
      try {
        await open()(key);
        return true;
      } catch (_) {}
    }
    return false;
  }


  /// Saved lists for the current identity, or empty while the gate is
  /// closed / identity unknown / box unavailable (fail-closed).
  List<SmartList> all() {
    if (!_gateOpen()) return const [];
    final key = _key;
    if (key == null || !Hive.isBoxOpen(boxName)) return const [];
    final raw = _getOrNull(key);
    if (raw is! List) return const [];
    final seen = <String>{};
    return [
      for (final entry in raw)
        if (SmartList.fromMap(entry) case final list?)
          if (seen.add(list.id)) list,
    ].take(maxLists).toList();
  }

  /// Creates a list; null when the gate is closed, the name is blank or
  /// already taken (case-insensitive), or the cap is reached.
  Future<SmartList?> create(String name, SmartListRule rule) async {
    if (!_gateOpen()) return null;
    final key = _key;
    if (key == null || !Hive.isBoxOpen(boxName)) return null;
    final cleanName = sanitizeSmartListText(name);
    if (cleanName.isEmpty) return null;
    final existing = all();
    if (existing.length >= maxLists) return null;
    if (existing.any((l) => l.name.toLowerCase() == cleanName.toLowerCase())) {
      return null;
    }
    final cleanRule = SmartListRule(
      status: rule.status,
      unwatchedOnly: rule.unwatchedOnly,
      minScore: rule.minScore,
      genre: rule.genre == null
          ? null
          : sanitizeSmartListText(rule.genre!, maxLength: 40),
    );
    final list = SmartList(
      id: _newId(),
      name: cleanName,
      rule: cleanRule.genre == null || cleanRule.genre!.isEmpty
          ? SmartListRule(
              status: cleanRule.status,
              unwatchedOnly: cleanRule.unwatchedOnly,
              minScore: cleanRule.minScore,
            )
          : cleanRule,
    );
    // Re-check the gate/identity after every await point above: create
    // is async, and a profile switch mid-write must not land this list
    // in the next profile's bucket.
    if (!_gateOpen() || _key != key) return null;
    if (!await _putOrFalse(
      key,
      [for (final l in [...existing, list]) l.toMap()],
    )) {
      return null;
    }
    revision.value++;
    return list;
  }

  Future<bool> delete(String id) async {
    if (!_gateOpen()) return false;
    final key = _key;
    if (key == null || !Hive.isBoxOpen(boxName)) return false;
    final existing = all();
    final kept = existing.where((l) => l.id != id).toList();
    if (kept.length == existing.length) return false;
    if (!_gateOpen() || _key != key) return false;
    final wrote = kept.isEmpty
        ? await _deleteOrFalse(key)
        : await _putOrFalse(key, [for (final l in kept) l.toMap()]);
    if (!wrote) return false;
    revision.value++;
    return true;
  }

  /// Purge hook: profile deletion removes that identity's lists even
  /// while another profile is active (gate-independent on purpose —
  /// deletion must not be blocked by the current session's gate).
  Future<void> forgetIdentity(String identity) async {
    if (!Hive.isBoxOpen(boxName) || identity.isEmpty) return;
    if (!await _deleteOrFalse(keyForIdentity(identity))) return;
    revision.value++;
  }

  Future<void> forgetProfile(String owner, String profileId) =>
      forgetIdentity('$owner:$profileId');

  String _newId() {
    final r = Random.secure();
    return List<int>.generate(
      12,
      (_) => r.nextInt(256),
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

/// Bulk-selection state: entry keys (`sourceId::id`) only — never titles,
/// so a selection held in memory cannot leak what was picked.
class BulkSelection {
  final Set<String> _keys = {};

  bool get isEmpty => _keys.isEmpty;
  int get count => _keys.length;
  Set<String> get keys => Set.unmodifiable(_keys);
  bool contains(String key) => _keys.contains(key);

  void toggle(String key) {
    if (!_keys.remove(key)) _keys.add(key);
  }

  /// Selects exactly the currently visible keys (union with what is
  /// already picked from another tab is *not* kept: "select all visible"
  /// must mean the visible set, nothing hidden rides along into a
  /// destructive bulk action).
  void selectAllVisible(Iterable<String> visibleKeys) {
    _keys
      ..clear()
      ..addAll(visibleKeys);
  }

  /// Drops keys no longer in the library (removed elsewhere, profile
  /// switch, gate close) so a stale pick can never be acted on.
  void pruneTo(Iterable<String> liveKeys) {
    final live = liveKeys.toSet();
    _keys.removeWhere((k) => !live.contains(k));
  }

  void clear() => _keys.clear();
}

/// The real titles behind one library card: a grouped series card stands
/// for every member, a plain card for itself. Bulk actions apply to
/// these, never to the synthesized group cover item.
List<MediaItem> bulkEntryItems(MyListEntry entry) =>
    entry is SeriesCardEntry ? entry.memberItems : [entry.item];
