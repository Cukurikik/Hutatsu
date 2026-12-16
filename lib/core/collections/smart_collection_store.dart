import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../profiles/profile_scope.dart';
import 'reconcile_order.dart';
import 'smart_collection.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Result of an import/restore merge: what landed, what was refused
/// and why, in counts the UI/backup report can state honestly.
/// Import never silently truncates: over-cap and corrupt items are
/// counted here, not dropped without a word.
final class SmartImportReport {
  const SmartImportReport({
    this.imported = 0,
    this.skippedDuplicate = 0,
    this.skippedInvalid = 0,
    this.skippedOverCap = 0,
    this.renamed = 0,
  });

  final int imported;

  /// Same id AND same content already present (idempotent re-import).
  final int skippedDuplicate;

  /// Corrupt payload, unknown enum/operator, invalid range, unsafe
  /// or over-long name/value.
  final int skippedInvalid;

  /// Valid but beyond the per-profile collection cap.
  final int skippedOverCap;

  /// Name collided with an existing collection; imported under a
  /// suffixed name instead of overwriting or vanishing.
  final int renamed;

  SmartImportReport operator +(SmartImportReport other) => SmartImportReport(
    imported: imported + other.imported,
    skippedDuplicate: skippedDuplicate + other.skippedDuplicate,
    skippedInvalid: skippedInvalid + other.skippedInvalid,
    skippedOverCap: skippedOverCap + other.skippedOverCap,
    renamed: renamed + other.renamed,
  );
}

String _uuidV4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int i, int j) =>
      b.sublist(i, j).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

/// Per-profile store for smart collection definitions (ronde 70).
///
/// Local only, by design and stated in the UI: definitions live in
/// their own Hive box under a profile-scoped key (default profile =
/// legacy unprefixed key, others `p:<id>::...`, the same scheme as
/// every other store). Nothing here is sent to the category cloud
/// tables — they have no rule column and a smuggled field would
/// fail their upsert.
///
/// Payload is versioned: `{'v': 1, 'collections': [...]}`. A payload
/// from a newer version is left untouched and reads as empty-plus-
/// [hasUnreadablePayload] rather than being dropped or crashing;
/// a corrupt collection inside a known version is skipped while
/// its neighbours survive.
class SmartCollectionStore {
  SmartCollectionStore({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;

  ProfileId get _profileId =>
      ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  /// Scope of the current reads, for derived UI caches.
  ProfileId get profileId => _profileId;

  static const String boxName = 'smart_collections';
  static const String _key = '__smart_collections__';
  static const int payloadVersion = 1;

  String _scopedKey([ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, _key);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box get _box => Hive.box(boxName);

  /// Bumped once per save/delete/reorder/import so My List rebuilds.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// True when the active profile's payload exists but cannot be
  /// read by this build (newer version or wrong shape). The UI can
  /// say so honestly instead of showing a bare empty list, and
  /// writes refuse to overwrite it (see [save]).
  bool get hasUnreadablePayload => _read(_profileId).unreadable;

  ({List<SmartCollection> collections, bool unreadable}) _read(
    ProfileId profileId,
  ) {
    if (!Hive.isBoxOpen(boxName)) {
      return (collections: const [], unreadable: false);
    }
    final raw = _box.get(_scopedKey(profileId));
    if (raw == null) return (collections: const [], unreadable: false);
    if (raw is! Map) return (collections: const [], unreadable: true);
    final v = raw['v'];
    if (v is! num || v.toInt() != payloadVersion) {
      return (collections: const [], unreadable: true);
    }
    final list = raw['collections'];
    if (list is! List) return (collections: const [], unreadable: true);
    final out = <SmartCollection>[];
    final seenIds = <String>{};
    for (final entry in list) {
      final c = SmartCollection.fromMap(entry);
      if (c == null) continue;
      if (!seenIds.add(c.id)) continue;
      out.add(c);
      if (out.length >= SmartCollectionCaps.maxCollectionsPerProfile) break;
    }
    out.sort((a, b) {
      final p = a.position.compareTo(b.position);
      if (p != 0) return p;
      final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return n != 0 ? n : a.id.compareTo(b.id);
    });
    return (collections: out, unreadable: false);
  }

  /// The active profile's collections, in display order.
  List<SmartCollection> all() => _read(_profileId).collections;

  List<SmartCollection> allFor(ProfileId profileId) =>
      _read(profileId).collections;

  Future<void> _writeAll(
    List<SmartCollection> collections,
    ProfileId profileId,
  ) async {
    await _box.put(_scopedKey(profileId), {
      'v': payloadVersion,
      'collections': [for (final c in collections) c.toMap()],
    });
    revision.value++;
  }

  /// Creates or updates one collection for the active profile.
  /// Returns the saved collection, or null when refused: invalid
  /// definition, duplicate name (case-insensitive), over the
  /// per-profile cap, or an unreadable payload that must not be
  /// overwritten. A new collection (empty id) gets a fresh UUID;
  /// renaming keeps the id, so tab order and member order survive.
  Future<SmartCollection?> save(SmartCollection draft) async {
    final profileId = _profileId;
    final read = _read(profileId);
    if (read.unreadable) return null;
    final existing = read.collections;
    final isNew = draft.id.isEmpty || !existing.any((c) => c.id == draft.id);
    if (isNew &&
        existing.length >= SmartCollectionCaps.maxCollectionsPerProfile) {
      return null;
    }
    final name = draft.name.trim();
    if (existing.any(
      (c) => c.id != draft.id && c.name.toLowerCase() == name.toLowerCase(),
    )) {
      return null;
    }
    final saved = SmartCollection(
      id: draft.id.isEmpty ? _uuidV4() : draft.id,
      name: name,
      position: isNew
          ? (existing.isEmpty ? 0 : existing.last.position + 1)
          : draft.position,
      kind: draft.kind,
      operator: draft.operator,
      rules: draft.rules,
      memberOrder: draft.memberOrder.take(
        SmartCollectionCaps.maxMemberOrderKeys,
      ).toList(),
    );
    if (saved.validate() != null) return null;
    await _writeAll([
      for (final c in existing)
        if (c.id == saved.id) saved else c,
      if (isNew) saved,
    ], profileId);
    return saved;
  }

  /// Deletes one collection. Titles, categories and assignments are
  /// untouched — only the definition goes.
  Future<void> delete(String id) async {
    final profileId = _profileId;
    final read = _read(profileId);
    if (read.unreadable) return;
    final kept = read.collections.where((c) => c.id != id).toList();
    if (kept.length == read.collections.length) return;
    await _writeAll(kept, profileId);
  }

  /// Persists a new display order via reconcileOrder: named ids in
  /// the given order, unnamed keep relative order at the end, stale
  /// and duplicate ids collapse. Positions rewrite 0..n-1.
  Future<void> reorder(List<String> orderedIds) async {
    final profileId = _profileId;
    final read = _read(profileId);
    if (read.unreadable) return;
    final reconciled = reconcileOrder(
      read.collections,
      orderedIds,
      (c) => c.id,
    );
    await _writeAll([
      for (var i = 0; i < reconciled.length; i++)
        reconciled[i].copyWith(position: i),
    ], profileId);
  }

  /// Records the current member keys of a collection so known
  /// members keep their relative order as the library changes.
  /// No-op (and no revision bump) when nothing changed.
  Future<void> rememberMemberOrder(String id, List<String> keys) async {
    final profileId = _profileId;
    final read = _read(profileId);
    if (read.unreadable) return;
    final capped = keys
        .take(SmartCollectionCaps.maxMemberOrderKeys)
        .toList();
    var changed = false;
    final out = <SmartCollection>[];
    for (final c in read.collections) {
      if (c.id == id && !_sameKeys(c.memberOrder, capped)) {
        changed = true;
        out.add(c.copyWith(memberOrder: capped));
      } else {
        out.add(c);
      }
    }
    if (changed) await _writeAll(out, profileId);
  }

  static bool _sameKeys(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Merges imported definitions into [profileId]'s bucket — and
  /// only that bucket. The payload carries no profile field to
  /// trust; the caller names the destination. Caps, validation and
  /// name rules are the same gates the editor uses. An id that
  /// collides with different content is re-issued, never overwritten;
  /// an identical re-import is a counted no-op. Existing
  /// collections are never deleted by an import.
  Future<SmartImportReport> importInto(
    ProfileId profileId,
    Object? rawCollections,
  ) async {
    if (rawCollections is! List) {
      return const SmartImportReport(skippedInvalid: 1);
    }
    final read = _read(profileId);
    if (read.unreadable) {
      return SmartImportReport(skippedInvalid: rawCollections.length);
    }
    final existing = [...read.collections];
    var imported = 0;
    var duplicate = 0;
    var invalid = 0;
    var overCap = 0;
    var renamed = 0;
    for (final raw in rawCollections) {
      final parsed = SmartCollection.fromMap(raw);
      if (parsed == null) {
        invalid++;
        continue;
      }
      final sameId = existing.where((c) => c.id == parsed.id).firstOrNull;
      if (sameId != null &&
          sameId.name == parsed.name &&
          sameId.operator == parsed.operator &&
          sameId.kind == parsed.kind &&
          _sameRules(sameId.rules, parsed.rules)) {
        duplicate++;
        continue;
      }
      if (existing.length >= SmartCollectionCaps.maxCollectionsPerProfile) {
        overCap++;
        continue;
      }
      var name = parsed.name.trim();
      if (existing.any((c) => c.name.toLowerCase() == name.toLowerCase())) {
        var suffix = 2;
        var candidate = '$name ($suffix)';
        while (existing.any(
          (c) => c.name.toLowerCase() == candidate.toLowerCase(),
        )) {
          suffix++;
          candidate = '$name ($suffix)';
        }
        if (candidate.length > SmartCollectionCaps.maxNameLength) {
          invalid++;
          continue;
        }
        name = candidate;
        renamed++;
      }
      final landed = SmartCollection(
        // Colliding id with different content: fresh id, old
        // collection untouched.
        id: sameId == null ? parsed.id : _uuidV4(),
        name: name,
        position: existing.isEmpty ? 0 : existing.last.position + 1,
        kind: parsed.kind,
        operator: parsed.operator,
        rules: parsed.rules,
        memberOrder: parsed.memberOrder,
      );
      if (landed.validate() != null) {
        invalid++;
        continue;
      }
      existing.add(landed);
      imported++;
    }
    if (imported > 0) await _writeAll(existing, profileId);
    return SmartImportReport(
      imported: imported,
      skippedDuplicate: duplicate,
      skippedInvalid: invalid,
      skippedOverCap: overCap,
      renamed: renamed,
    );
  }

  static bool _sameRules(List<SmartRule> a, List<SmartRule> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Removes a deleted profile's definitions so its bucket cannot
  /// resurrect under a reused id. Other profiles are untouched.
  Future<void> forgetProfile(ProfileId profileId) async {
    if (!Hive.isBoxOpen(boxName)) return;
    await _box.delete(_scopedKey(profileId));
    revision.value++;
  }
}
