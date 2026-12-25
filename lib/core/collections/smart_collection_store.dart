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

  /// Refused for a reason the user should hear about (corrupt,
  /// foreign-profile, or over the cap) — duplicates are not refusals.
  int get refused => skippedInvalid + skippedOverCap;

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
/// from a newer version (or with a corrupt version value) is left
/// untouched and reads as empty-plus-[hasUnreadablePayload] rather
/// than being dropped or crashing; a corrupt collection inside a
/// known version is skipped on read but PRESERVED verbatim on the
/// next write — neighbours, duplicates and over-cap entries are
/// never silently erased by an unrelated save.
class SmartCollectionStore {
  SmartCollectionStore({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;

  ProfileId get _profileId =>
      ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  /// Scope of the current reads, for derived UI caches.
  ProfileId get profileId => _profileId;

  static const String boxName = 'smart_collections';

  /// Legacy (default-profile) payload key; other profiles scope it
  /// via profileScopedKey. Public so backup can name the exact
  /// active-profile key instead of trusting keys from a file.
  static const String payloadKey = '__smart_collections__';
  static const int payloadVersion = 1;

  String _scopedKey([ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, payloadKey);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  /// Siklus93: box bisa terbuka bertipe lain oleh jalur lain
  /// (`Box<Map>`/`Box<String>`); Hive.box polos lama throw HiveError
  /// di _read dan seluruh smart collections crash. Adapter satu
  /// definisi ini membaca/menulis lewat tipe yang benar-benar
  /// terbuka; tipe asing lain = null (fail-closed, payload tidak
  /// ditimpa), `Box<String>` hanya terbaca sebagai payload asing
  /// unreadable dan tulisnya ditolak.
  _SmartCollectionBox? get _box {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return _SmartCollectionBox.dynamicBox(Hive.box<dynamic>(boxName));
    } on HiveError {
      // Bukan Box<dynamic>; coba tipe berikutnya.
    }
    try {
      return _SmartCollectionBox.mapBox(Hive.box<Map>(boxName));
    } on HiveError {
      // Bukan Box<Map>; coba tipe berikutnya.
    }
    try {
      // Siklus109 jarum108: Box<Object> juga bisa membawa
      // payload Map bentuk alami; tanpa attempt ini null dan
      // payload unreadable palsu, save ditolak (pola
      // provider_settings/list_categories Box<Object>
      // siklus107/108). Tipe skalar tidak bisa membawa Map,
      // tetap null jujur.
      return _SmartCollectionBox.objectBox(Hive.box<Object>(boxName));
    } on HiveError {
      // Bukan Box<Object>; coba tipe berikutnya.
    }
    try {
      // Siklus242: Box<Object?> juga bisa membawa payload Map
      // bentuk alami; tanpa attempt ini null dan payload
      // unreadable palsu, save ditolak (jarum siklus109
      // Box<Object>). Tipe skalar tetap null jujur.
      return _SmartCollectionBox.nullableObjectBox(
        Hive.box<Object?>(boxName),
      );
    } on HiveError {
      // Bukan Box<Object?>; coba tipe berikutnya.
    }
    try {
      return _SmartCollectionBox.stringBox(Hive.box<String>(boxName));
    } on HiveError {
      return null;
    }
  }

  /// Bumped once per save/delete/reorder/import so My List rebuilds.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// True when the active profile's payload exists but cannot be
  /// read by this build (newer version or wrong shape). The UI can
  /// say so honestly instead of showing a bare empty list, and
  /// writes refuse to overwrite it (see [save]).
  bool get hasUnreadablePayload => _read(_profileId).unreadable;

  /// One read for screens that need collections + payload health
  /// together, instead of parsing the payload per getter in build.
  ({List<SmartCollection> collections, bool unreadable, bool corrupt})
  snapshot() {
    final read = _read(_profileId);
    return (
      collections: read.collections,
      unreadable: read.unreadable,
      corrupt: read.preservedRaw.isNotEmpty,
    );
  }

  /// True when the payload reads, but holds entries this build
  /// cannot parse (or duplicates / over-cap extras). They are kept
  /// verbatim on writes; the UI says so instead of hiding them.
  bool get hasCorruptEntries => _read(_profileId).preservedRaw.isNotEmpty;

  ({
    List<SmartCollection> collections,
    bool unreadable,
    List<Object?> preservedRaw,
  })
  _read(ProfileId profileId) {
    if (!Hive.isBoxOpen(boxName)) {
      return (collections: const [], unreadable: false, preservedRaw: const []);
    }
    final box = _box;
    if (box == null) {
      return (collections: const [], unreadable: true, preservedRaw: const []);
    }
    final raw = box.get(_scopedKey(profileId));
    if (raw == null) {
      return (collections: const [], unreadable: false, preservedRaw: const []);
    }
    if (raw is! Map) {
      return (collections: const [], unreadable: true, preservedRaw: const []);
    }
    final v = raw['v'];
    // Exact version only: NaN/Infinity must not reach toInt()
    // (it throws), and 1.9 is not version 1.
    if (v is! num || !v.isFinite || v != payloadVersion) {
      return (collections: const [], unreadable: true, preservedRaw: const []);
    }
    final list = raw['collections'];
    if (list is! List) {
      return (collections: const [], unreadable: true, preservedRaw: const []);
    }
    final out = <SmartCollection>[];
    final preserved = <Object?>[];
    final seenIds = <String>{};
    for (final entry in list) {
      final c = SmartCollection.fromMap(entry);
      if (c == null ||
          !seenIds.add(c.id) ||
          out.length >= SmartCollectionCaps.maxCollectionsPerProfile) {
        // Corrupt, duplicate or over-cap: invisible, but preserved
        // verbatim so the next write cannot erase it silently.
        preserved.add(entry);
        continue;
      }
      out.add(c);
    }
    out.sort((a, b) {
      final p = a.position.compareTo(b.position);
      if (p != 0) return p;
      final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return n != 0 ? n : a.id.compareTo(b.id);
    });
    return (collections: out, unreadable: false, preservedRaw: preserved);
  }

  /// The active profile's collections, in display order.
  List<SmartCollection> all() => _read(_profileId).collections;

  List<SmartCollection> allFor(ProfileId profileId) =>
      _read(profileId).collections;

  /// Writes [collections] plus the preserved raw entries from the
  /// read that produced them. Returns false (never throws) when the
  /// box is closed or Hive refuses the write.
  Future<bool> _writeAll(
    List<SmartCollection> collections,
    ProfileId profileId,
    List<Object?> preservedRaw,
  ) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    final box = _box;
    if (box == null) return false;
    try {
      final ok = await box.put(_scopedKey(profileId), {
        'v': payloadVersion,
        'collections': [
          for (final c in collections) c.toMap(),
          ...preservedRaw,
        ],
      });
      if (!ok) return false;
    } on HiveError {
      return false;
    }
    revision.value++;
    return true;
  }

  /// Ids of the profile's manual categories, read raw from their
  /// box (no CategoryStore import: that drags the cloud client in).
  /// A smart collection must never reuse one — tabs are namespaced,
  /// but the contract is a fresh id on collision.
  Set<String> _manualCategoryIds(ProfileId profileId) {
    if (!Hive.isBoxOpen('list_categories')) return const {};
    final key = profileScopedKey(profileId, '__categories__');
    // Siklus94: box bisa terbuka bertipe lain oleh jalur lain
    // (mis. Box<List>); Hive.box polos lama throw, catch senyap
    // mengembalikan {} dan id kategori manual dipakai ulang.
    // Baca lewat tipe yang benar-benar terbuka, satu loop;
    // tipe asing lain = tidak terbaca ({} jujur, bukan crash).
    Object? raw;
    var read = false;
    for (final attempt in <Object? Function()>[
      () => Hive.box<dynamic>('list_categories').get(key),
      () => Hive.box<List>('list_categories').get(key),
      () => Hive.box<Map>('list_categories').get(key),
      () => Hive.box<String>('list_categories').get(key),
      // Siklus108 jarum107: Box<Object> juga bisa membawa List
      // kategori manual bentuk alami; tanpa attempt ini {}
      // senyap dan id manual dipakai ulang (pola
      // provider_settings Box<Object> siklus107). Tipe skalar
      // tidak bisa membawa List, tetap {} jujur.
      () => Hive.box<Object>('list_categories').get(key),
      // Siklus242: Box<Object?> juga bisa membawa List kategori
      // manual bentuk alami; tanpa attempt ini {} senyap dan id
      // manual dipakai ulang (jarum siklus108 Box<Object>).
      () => Hive.box<Object?>('list_categories').get(key),
    ]) {
      try {
        raw = attempt();
        read = true;
        break;
      } on HiveError {
        // Bukan tipe ini; coba tipe berikutnya.
      }
    }
    if (!read || raw is! List) return const {};
    return {
      for (final e in raw)
        if (e is Map && e['id'] is String) e['id'] as String,
    };
  }

  /// [fresh] order first, then previously known keys [fresh] does
  /// not mention (members of another mode, say), capped. Returns
  /// the merged order and how many keys the cap dropped, so the
  /// truncation is a reported number, not a silent cut.
  static (List<String>, int) _mergeMemberOrder(
    List<String> fresh,
    List<String> previous, {
    bool dropInvalidKeys = false,
  }) {
    final seen = <String>{};
    final merged = <String>[];
    var droppedInvalid = 0;
    for (final k in [...fresh, ...previous]) {
      if (!seen.add(k)) continue;
      // The automatic remember path drops unusable keys (counted)
      // instead of writing a payload fromMap would refuse, which
      // made the whole collection vanish (N1). The save path keeps
      // them so validate() refuses the draft honestly (L6).
      if (dropInvalidKeys && !SmartCollection.isValidMemberOrderKey(k)) {
        droppedInvalid++;
        continue;
      }
      merged.add(k);
    }
    if (merged.length <= SmartCollectionCaps.maxMemberOrderKeys) {
      return (merged, droppedInvalid);
    }
    return (
      merged.take(SmartCollectionCaps.maxMemberOrderKeys).toList(),
      droppedInvalid +
          merged.length -
          SmartCollectionCaps.maxMemberOrderKeys,
    );
  }

  /// Creates or updates one collection for the active profile.
  /// Returns the saved collection, or null when refused: invalid
  /// definition, duplicate name (case-insensitive), over the
  /// per-profile cap, or an unreadable payload that must not be
  /// overwritten. A new collection (empty id) gets a fresh UUID;
  /// renaming keeps the id, so tab order and member order survive.
  Future<SmartCollection?> save(SmartCollection draft) async {
    if (!Hive.isBoxOpen(boxName)) return null;
    final profileId = _profileId;
    final read = _read(profileId);
    if (read.unreadable) return null;
    final existing = read.collections;
    final prior = existing.where((c) => c.id == draft.id).firstOrNull;
    final isNew = draft.id.isEmpty || prior == null;
    if (isNew &&
        existing.length >= SmartCollectionCaps.maxCollectionsPerProfile) {
      return null;
    }
    final name = draft.name.trim();
    if (existing.any(
      (c) =>
          c.id != draft.id &&
          SmartCollection.nameKey(c.name) == SmartCollection.nameKey(name),
    )) {
      return null;
    }
    // A fresh id when the draft's id is empty or collides with a
    // manual category id; editing an existing collection keeps its
    // id even if it predates that rule.
    final id = draft.id.isEmpty ||
            (isNew && _manualCategoryIds(profileId).contains(draft.id))
        ? _uuidV4()
        : draft.id;
    final (memberOrder, _) = _mergeMemberOrder(
      draft.memberOrder,
      prior?.memberOrder ?? const [],
    );
    final saved = SmartCollection(
      id: id,
      name: name,
      position: isNew
          ? (existing.isEmpty
                ? 0
                : min(
                    existing.last.position + 1,
                    SmartCollectionCaps.maxPosition,
                  ))
          : draft.position,
      kind: draft.kind,
      operator: draft.operator,
      rules: draft.rules,
      memberOrder: memberOrder,
    );
    if (saved.validate() != null) return null;
    final ok = await _writeAll([
      for (final c in existing)
        if (c.id == saved.id) saved else c,
      if (isNew) saved,
    ], profileId, read.preservedRaw);
    return ok ? saved : null;
  }

  /// Deletes one collection. Titles, categories and assignments are
  /// untouched — only the definition goes. Preserved entries with
  /// the SAME id (a duplicate twin kept verbatim) go too: deleting
  /// a collection must not resurrect its twin in its place (N2).
  /// Returns false when nothing was deleted — closed box,
  /// unreadable payload, unknown id, or a refused write — so the
  /// editor can say so instead of popping as success (N3).
  Future<bool> delete(String id) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    final profileId = _profileId;
    final read = _read(profileId);
    if (read.unreadable) return false;
    final kept = read.collections.where((c) => c.id != id).toList();
    final keptPreserved = [
      for (final e in read.preservedRaw)
        if (!(e is Map && e['id'] == id)) e,
    ];
    if (kept.length == read.collections.length &&
        keptPreserved.length == read.preservedRaw.length) {
      return false;
    }
    return _writeAll(kept, profileId, keptPreserved);
  }

  /// Persists a new display order via reconcileOrder: named ids in
  /// the given order, unnamed keep relative order at the end, stale
  /// and duplicate ids collapse. Positions rewrite 0..n-1.
  Future<void> reorder(List<String> orderedIds) async {
    if (!Hive.isBoxOpen(boxName)) return;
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
    ], profileId, read.preservedRaw);
  }

  /// Records the current member keys of a collection so known
  /// members keep their relative order as the library changes.
  /// No-op (and no revision bump) when nothing changed.
  /// Merges [keys] into the stored order: [keys] lead in their
  /// given order, previously known keys they do not mention (a
  /// kind:null collection's members in another mode, say) keep
  /// their relative order after them instead of being erased by a
  /// one-mode snapshot. Keys the collection gate would refuse
  /// (empty, over-long, bidi/control chars — a title id can carry
  /// all three) are dropped and counted, never written: writing
  /// one would make the collection itself read back corrupt (N1).
  /// Returns how many keys were dropped (invalid or over the cap;
  /// 0 normally); a closed box / unreadable payload / unknown id /
  /// refused write drops all of [keys] and says so.
  Future<int> rememberMemberOrder(String id, List<String> keys) async {
    if (!Hive.isBoxOpen(boxName)) return keys.length;
    final profileId = _profileId;
    final read = _read(profileId);
    if (read.unreadable) return keys.length;
    var found = false;
    var dropped = 0;
    var changed = false;
    final out = <SmartCollection>[];
    for (final c in read.collections) {
      if (c.id == id) {
        found = true;
        final (merged, d) = _mergeMemberOrder(
          keys,
          c.memberOrder,
          dropInvalidKeys: true,
        );
        dropped = d;
        if (!_sameKeys(c.memberOrder, merged)) {
          final updated = c.copyWith(memberOrder: merged);
          // Belt and braces: never write what fromMap would refuse.
          if (updated.validate() != null) return keys.length;
          changed = true;
          out.add(updated);
        } else {
          out.add(c);
        }
      } else {
        out.add(c);
      }
    }
    if (!found) return keys.length;
    if (changed && !await _writeAll(out, profileId, read.preservedRaw)) {
      return keys.length;
    }
    return dropped;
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
    if (!Hive.isBoxOpen(boxName)) {
      return SmartImportReport(skippedInvalid: rawCollections.length);
    }
    final read = _read(profileId);
    if (read.unreadable) {
      return SmartImportReport(skippedInvalid: rawCollections.length);
    }
    final existing = [...read.collections];
    final manualIds = _manualCategoryIds(profileId);
    var imported = 0;
    var duplicate = 0;
    var invalid = 0;
    var overCap = 0;
    var renamed = 0;
    var changed = false;
    for (final raw in rawCollections) {
      final parsed = SmartCollection.fromMap(raw);
      if (parsed == null) {
        invalid++;
        continue;
      }
      final sameIdIndex = existing.indexWhere((c) => c.id == parsed.id);
      final sameId = sameIdIndex < 0 ? null : existing[sameIdIndex];
      if (sameId != null &&
          sameId.name == parsed.name &&
          sameId.operator == parsed.operator &&
          sameId.kind == parsed.kind &&
          _sameRules(sameId.rules, parsed.rules)) {
        if (_sameKeys(sameId.memberOrder, parsed.memberOrder)) {
          duplicate++;
        } else {
          // Same collection, fresher member order: a restore must
          // be able to update the order, not just no-op forever.
          existing[sameIdIndex] = sameId.copyWith(
            memberOrder: parsed.memberOrder,
          );
          imported++;
          changed = true;
        }
        continue;
      }
      if (existing.length >= SmartCollectionCaps.maxCollectionsPerProfile) {
        overCap++;
        continue;
      }
      var name = parsed.name.trim();
      if (existing.any(
        (c) =>
            SmartCollection.nameKey(c.name) ==
            SmartCollection.nameKey(name),
      )) {
        var suffix = 2;
        var candidate = '$name ($suffix)';
        while (existing.any(
          (c) =>
              SmartCollection.nameKey(c.name) ==
              SmartCollection.nameKey(candidate),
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
        // Colliding id (another smart collection with different
        // content, or a manual category): fresh id, old untouched.
        id: sameId == null && !manualIds.contains(parsed.id)
            ? parsed.id
            : _uuidV4(),
        name: name,
        position: existing.isEmpty
            ? 0
            : min(
                existing.last.position + 1,
                SmartCollectionCaps.maxPosition,
              ),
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
      changed = true;
    }
    if (changed) {
      final ok = await _writeAll(existing, profileId, read.preservedRaw);
      if (!ok) {
        return SmartImportReport(
          skippedDuplicate: duplicate,
          skippedInvalid: invalid + imported,
          skippedOverCap: overCap,
        );
      }
    }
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
    // The default bucket is the account's own; a stray call must
    // not erase it, and forgetting a profile that never had
    // definitions is a no-op (no revision bump, no rebuild storm).
    if (profileId == kDefaultProfileId) return;
    if (!Hive.isBoxOpen(boxName)) return;
    final box = _box;
    if (box == null) return;
    final key = _scopedKey(profileId);
    if (!box.containsKey(key)) return;
    try {
      await box.delete(key);
    } on HiveError {
      return;
    }
    revision.value++;
  }
}

/// Adapter tipe box smart_collections (siklus93). Payload selalu
/// Map; `Box<String>` tidak pernah ditimpa payload Map.
class _SmartCollectionBox {
  _SmartCollectionBox._(this._get, this._put, this._containsKey, this._delete);

  factory _SmartCollectionBox.dynamicBox(Box<dynamic> box) =>
      _SmartCollectionBox._(
        box.get,
        (key, value) async {
          await box.put(key, value);
          return true;
        },
        box.containsKey,
        box.delete,
      );

  factory _SmartCollectionBox.mapBox(Box<Map> box) => _SmartCollectionBox._(
    box.get,
    (key, value) async {
      await box.put(key, value);
      return true;
    },
    box.containsKey,
    box.delete,
  );

  factory _SmartCollectionBox.objectBox(Box<Object> box) =>
      _SmartCollectionBox._(
        box.get,
        (key, value) async {
          await box.put(key, value);
          return true;
        },
        box.containsKey,
        box.delete,
      );

  factory _SmartCollectionBox.nullableObjectBox(Box<Object?> box) =>
      _SmartCollectionBox._(
        box.get,
        (key, value) async {
          await box.put(key, value);
          return true;
        },
        box.containsKey,
        box.delete,
      );

  factory _SmartCollectionBox.stringBox(Box<String> box) =>
      _SmartCollectionBox._(
        box.get,
        (key, value) async => false,
        box.containsKey,
        box.delete,
      );

  final Object? Function(String key) _get;
  final Future<bool> Function(String key, Map<String, Object?> value) _put;
  final bool Function(String key) _containsKey;
  final Future<void> Function(String key) _delete;

  Object? get(String key) => _get(key);
  Future<bool> put(String key, Map<String, Object?> value) =>
      _put(key, value);
  bool containsKey(String key) => _containsKey(key);
  Future<void> delete(String key) => _delete(key);
}
