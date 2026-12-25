import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Satu definisi akses box library: box yang sama bisa sudah
/// terbuka `Box<Map>` (jalur store) atau `Box<dynamic>` (jalur lain
/// membuka tanpa tipe) — `Hive.box<Map>` pada yang kedua throw
/// HiveError dan abort SELURUH build()/merge backup (akar sama
/// siklus77-91). Baca/tulis lewat tipe yang benar-benar terbuka;
/// nilai bukan Map di box dynamic dilewati fail-closed, tipe
/// lain tetap throw HiveError jujur.
class _LibraryMapBox {
  _LibraryMapBox._(this._keys, this._get, this._contains, this._put,
      this._delete);

  final Iterable<dynamic> Function() _keys;
  final Object? Function(String key) _get;
  final bool Function(String key) _contains;
  final Future<void> Function(String key, Map<dynamic, dynamic> value) _put;
  final Future<void> Function(String key) _delete;

  static _LibraryMapBox open(String name) {
    for (final open in <_LibraryMapBox Function()>[
      () {
        final box = Hive.box<Map>(name);
        return _LibraryMapBox._(
          () => box.keys,
          box.get,
          box.containsKey,
          (key, value) => box.put(key, value),
          box.delete,
        );
      },
      () {
        final box = Hive.box<dynamic>(name);
        return _LibraryMapBox._(
          () => box.keys,
          box.get,
          box.containsKey,
          (key, value) => box.put(key, value),
          box.delete,
        );
      },
      // Siklus118: box library terbuka Box<Object?> oleh
      // jalur lain membuat Map/dynamic mismatch HiveError
      // abort build()/merge backup walau Map terbaca.
      () {
        final box = Hive.box<Object?>(name);
        return _LibraryMapBox._(
          () => box.keys,
          box.get,
          box.containsKey,
          (key, value) => box.put(key, value),
          box.delete,
        );
      },
      // Siklus119: Box<Object> non-nullable sama akar
      // Object? siklus118 — ketiga opener mismatch
      // HiveError abort backup walau Map terbaca.
      () {
        final box = Hive.box<Object>(name);
        return _LibraryMapBox._(
          () => box.keys,
          box.get,
          box.containsKey,
          (key, value) => box.put(key, value),
          box.delete,
        );
      },
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    // Siklus122: box library terbuka tipe asing
    // (Box<String>/List/skalar jalur lain) sama akar
    // siklus118-121 — throw di sini abort SELURUH
    // build()/merge backup. Fail-closed: box kosong,
    // dump []/{} merge no-op, bagian lain tetap jalan.
    return _LibraryMapBox._(
      () => const [],
      (_) => null,
      (_) => false,
      (_, _) async {},
      (_) async {},
    );
  }

  Iterable<dynamic> get keys => _keys();
  Map? get(String key) {
    final value = _get(key);
    return value is Map ? value : null;
  }

  Object? getRaw(dynamic key) => key is String ? _get(key) : null;

  Map? getMap(dynamic key) {
    final value = getRaw(key);
    return value is Map ? value : null;
  }

  bool containsKey(String key) => _contains(key);
  Future<void> put(String key, Map<dynamic, dynamic> value) =>
      _put(key, value);
  Future<void> delete(String key) => _delete(key);
}

/// Backs up the user's library — My List, watch history, and manga/novel
/// reading progress — and merges it back in on restore. Never deletes:
/// My List and the reading boxes merge by union (existing entries win),
/// watch history keeps whichever side was updated more recently.
/// Fail-closed adapter over an already-open Hive box whose
/// value type is one of the shapes this backup can read and
/// write (Map/dynamic/Object?/Object, or dynamic/Object?/
/// Object for scalar-valued boxes). A foreign-typed or closed
/// box yields no adapter: reads are empty and merges write
/// nothing, leaving the foreign box untouched.
class _LibBox {
  _LibBox._(this.keys, this._get, this._put, this._delete, this._contains);

  static _LibBox of<T>(Box<T> box) => _LibBox._(
    box.keys.toList(),
    (key) => box.get(key),
    (key, value) => box.put(key, value as T),
    (key) => box.delete(key),
    (key) => box.containsKey(key),
  );

  final List<dynamic> keys;
  final Object? Function(dynamic key) _get;
  final Future<void> Function(dynamic key, Object? value) _put;
  final Future<void> Function(dynamic key) _delete;
  final bool Function(dynamic key) _contains;

  Object? getRaw(dynamic key) => _get(key);

  Map? getMap(dynamic key) {
    final value = _get(key);
    return value is Map ? value : null;
  }

  bool containsKey(dynamic key) => _contains(key);

  Future<void> put(dynamic key, Object? value) async {
    try {
      await _put(key, value);
    } catch (_) {
      // A value the box type cannot hold fails closed per entry.
    }
  }

  Future<void> delete(dynamic key) => _delete(key);
}

class LibraryBackup {
  LibraryBackup({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;

  /// The one profile a backup may read smart collections from and
  /// restore them into: the profile active right now, named by the
  /// caller — never a profile a backup file claims. The guest
  /// bucket is not a declared profile and is refused both ways.
  ProfileId get _activeProfileId =>
      ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  static const _myListBox = 'my_list';
  // Was 'history' — no box by that name is ever opened anywhere in the app,
  // so this silently backed up nothing. The real Continue Watching box is
  // 'watch_history' (see WatchHistory.boxName).
  static const _historyBox = 'watch_history';
  static const _readHistoryBox = 'read_history';
  static const _readPositionsBox = 'read_positions';
  static const _listStatusBox = 'list_status';
  static const _smartBox = SmartCollectionStore.boxName;

  static _LibBox? _boxFor(String name, {bool map = true}) {
    if (!Hive.isBoxOpen(name)) return null;
    final attempts = <_LibBox Function()>[
      if (map) () => _LibBox.of(Hive.box<Map>(name)),
      () => _LibBox.of(Hive.box<dynamic>(name)),
      () => _LibBox.of(Hive.box<Object?>(name)),
      () => _LibBox.of(Hive.box<Object>(name)),
    ];
    for (final attempt in attempts) {
      try {
        return attempt();
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Map<String, dynamic> build() => {
    'myList': _dump(_myListBox),
    'history': _dump(_historyBox),
    'profileMyList': _dumpProfileRows(_myListBox),
    'profileHistory': _dumpProfileRows(_historyBox),
    'readHistory': _dumpKeyed(_readHistoryBox, asMap: true),
    'readPositions': _dumpKeyed(_readPositionsBox, asMap: true),
    'listStatus': _dumpKeyed(_listStatusBox, asMap: false),
    // Smart collection definitions (ronde 70): ONLY the active
    // profile's bucket, under its exact profile-scoped Hive key
    // (the hashed form for long ids included). Restore re-validates
    // every definition through the store's import gates and refuses
    // any other key; a backup must not write into another profile.
    'smartCollections': _dumpSmartCollections(),
  };

  /// AY18: extension coverHeaders can carry Cookie/API keys and
  /// never ride a backup (same rule as LAN transfer); they stay in
  /// the local box on this device.
  static Map<String, Object?> _withoutCoverHeaders(Map row) =>
      Map<String, Object?>.from(row)
        ..remove('coverHeaders')
        ..remove('cover_headers');

  /// Deep copy of incoming backup [data] with every coverHeaders /
  /// cover_headers key removed, so a legacy or crafted backup cannot
  /// plant extension headers through any merge path.
  static Map<String, Object?> _stripIncoming(Map<String, Object?> data) {
    Object? clean(Object? node) {
      if (node is Map) {
        return <String, Object?>{
          for (final e in node.entries)
            if (e.key != 'coverHeaders' && e.key != 'cover_headers')
              e.key.toString(): clean(e.value),
        };
      }
      if (node is List) return [for (final v in node) clean(v)];
      return node;
    }

    return clean(data) as Map<String, Object?>;
  }

  List<Map<String, dynamic>> _dump(String box) {
    if (!Hive.isBoxOpen(box)) return const [];
    final b = _LibraryMapBox.open(box);
    return [
      for (final key in b.keys)
        if (!key.toString().startsWith('p:') && b.get(key) != null)
          _withoutCoverHeaders(b.get(key)!),
    ];
  }

  /// My List and watch-history records do not carry their Hive keys, unlike
  /// reading progress. Keep profile-scoped keys beside the legacy payload so
  /// restore cannot accidentally merge a private profile into the default.
  Map<String, dynamic> _dumpProfileRows(String box) {
    if (!Hive.isBoxOpen(box)) return const {};
    final b = _LibraryMapBox.open(box);
    return {
      for (final key in b.keys)
        if (key.toString().startsWith('p:') && b.get(key) != null)
          key.toString(): _withoutCoverHeaders(b.get(key)!),
    };
  }

  /// Dumps [box] as a `{hiveKey: value}` map instead of a values list — for
  /// boxes whose stored VALUE doesn't carry its own key back (read_positions'
  /// value is bare `{pos, total}`; list_status' value is a bare status-name
  /// string), unlike [_dump]'s boxes where the key is rebuilt from fields
  /// inside the value on merge. [asMap] must match how the box was actually
  /// opened elsewhere (Box<Map> vs the untyped Box list_status uses) — Hive
  /// throws if you reopen a box under a different type parameter.
  Map<String, dynamic> _dumpKeyed(String box, {required bool asMap}) {
    if (!Hive.isBoxOpen(box)) return const {};
    // Scalar boxes (list_status) may be Box<String>, which
    // _boxFor rejects; the typed readers below handle it.
    final b = _boxFor(box, map: asMap);
    if (asMap && b == null) return const {};
    if (asMap) {
      final b = _LibraryMapBox.open(box);
      return {
        for (final k in b.keys)
          if (b.getRaw(k) == null)
            k.toString(): <String, dynamic>{}
          else if (b.getMap(k) != null)
            k.toString(): Map<String, dynamic>.from(b.getMap(k)!),
      };
    }
    // list_status bisa terbuka Box<dynamic> (store),
    // Box<String>, atau Box<Object?>/Box<Object> (jalur
    // lain, pola library siklus118/119): opener yang
    // salah throw dan abort backup. Baca lewat tipe
    // yang benar-benar terbuka; tipe asing = {}
    // fail-closed, bukan abort seluruh build().
    for (final read in <Map<String, dynamic> Function()>[
      () {
        final b = Hive.box<dynamic>(box);
        return {for (final k in b.keys) k.toString(): b.get(k)};
      },
      () {
        final b = Hive.box<String>(box);
        return {for (final k in b.keys) k.toString(): b.get(k)};
      },
      () {
        final b = Hive.box<Object?>(box);
        return {for (final k in b.keys) k.toString(): b.get(k)};
      },
      () {
        final b = Hive.box<Object>(box);
        return {for (final k in b.keys) k.toString(): b.get(k)};
      },
    ]) {
      try {
        return read();
      } on HiveError {
        continue;
      }
    }
    return const {};
  }

  Map<String, dynamic> _dumpSmartCollections() {
    final profileId = _activeProfileId;
    if (profileId == kGuestProfileId || !Hive.isBoxOpen(_smartBox)) {
      return const {};
    }
    final key = profileScopedKey(
      profileId,
      SmartCollectionStore.payloadKey,
    );
    final smart = _boxFor(_smartBox, map: true);
    if (smart == null) return const {};
    final value = smart.getRaw(key);
    return value == null ? const {} : {key: value};
  }

  /// Merges the backup in. Returns the smart-collection import
  /// report so the caller can show what landed and what was
  /// refused — refusals are never silently swallowed.
  Future<SmartImportReport> merge(Map<String, Object?> rawData) async {
    final data = _stripIncoming(rawData);
    if (Hive.isBoxOpen(_myListBox)) {
      final box = _LibraryMapBox.open(_myListBox);
      for (final raw in (data['myList'] as List? ?? const [])) {
        final m = Map<String, dynamic>.from(raw as Map);
        final sourceId = m['sourceId'];
        final itemId = m['id'];
        if (sourceId is String && itemId is String) {
          await _restoreMyListRow(box, m, sourceId, itemId, prefix: '');
        } else {
          final key = hiveKey('${m['sourceId']}::${m['id']}');
          if (!box.containsKey(key)) {
            await box.put(key, m); // union, never overwrite
          }
        }
      }
    }
    if (Hive.isBoxOpen(_historyBox)) {
      final box = _LibraryMapBox.open(_historyBox);
      for (final raw in (data['history'] as List? ?? const [])) {
        final h = Map<String, dynamic>.from(raw as Map);
        final key = hiveKey('${h['sourceId']}::${h['showId']}');
        final cur = box.getMap(key);
        final curUpdated = cur?['updatedAt'];
        final curTs = curUpdated is num ? curUpdated.toInt() : -1;
        final newTs = (h['updatedAt'] as num? ?? 0).toInt();
        if (newTs > curTs) await box.put(key, h); // keep-newer, never delete
      }
    }
    await _mergeProfileRows(
      _myListBox,
      data['profileMyList'],
      isMyList: true,
    );
    await _mergeProfileRows(
      _historyBox,
      data['profileHistory'],
      keepNewer: true,
    );
    await _mergeKeyed(_readHistoryBox, data['readHistory'], asMap: true);
    await _mergeKeyed(_readPositionsBox, data['readPositions'], asMap: true);
    await _mergeKeyed(_listStatusBox, data['listStatus'], asMap: false);
    return _mergeSmartCollections(data['smartCollections']);
  }

  /// Restores smart collection definitions into the ACTIVE
  /// profile only, through [SmartCollectionStore.importInto] so
  /// caps, validation, id collisions and duplicate names get the
  /// same treatment as any import. A key naming any other profile
  /// — victim, guest, ghost, or a forged prefix — is refused and
  /// counted per collection in the returned report; it is never
  /// written. The active key is compared exactly, so the hashed
  /// scoped key of a long profile id round-trips. Existing
  /// definitions are never deleted; an old backup without the
  /// field restores normally (absence is not deletion).
  Future<SmartImportReport> _mergeSmartCollections(Object? raw) async {
    var report = const SmartImportReport();
    if (raw == null) return report;
    if (raw is! Map) {
      return const SmartImportReport(skippedInvalid: 1);
    }
    final profileId = _activeProfileId;
    final expectedKey = profileId == kGuestProfileId
        ? null
        : profileScopedKey(profileId, SmartCollectionStore.payloadKey);
    final store = SmartCollectionStore();
    for (final entry in raw.entries) {
      final payload = entry.value;
      // Per refused collection, but a refused bucket counts at
      // least once even when its list is empty.
      final count = payload is Map && payload['collections'] is List
          ? ((payload['collections'] as List).length).clamp(1, 1 << 30)
          : 1;
      if (entry.key.toString() != expectedKey || payload is! Map) {
        report += SmartImportReport(skippedInvalid: count);
        continue;
      }
      final v = payload['v'];
      if (v is! num ||
          !v.isFinite ||
          v != SmartCollectionStore.payloadVersion) {
        report += SmartImportReport(skippedInvalid: count);
        continue;
      }
      if (!Hive.isBoxOpen(_smartBox)) {
        report += SmartImportReport(skippedInvalid: count);
        continue;
      }
      report += await store.importInto(profileId, payload['collections']);
    }
    return report;
  }

  Future<void> _mergeProfileRows(
    String boxName,
    Object? raw, {
    bool keepNewer = false,
    bool isMyList = false,
  }) async {
    if (!Hive.isBoxOpen(boxName) || raw is! Map) return;
    final box = _LibraryMapBox.open(boxName);
    for (final entry in raw.entries) {
      final key = hiveKey(entry.key.toString());
      final value = entry.value;
      if (value is! Map) continue;
      final row = Map<String, dynamic>.from(value);
      if (isMyList && row['sourceId'] is String && row['id'] is String) {
        // The profile prefix rides in the dumped key
        // (`p:<profile>::<row key>`); counterpart spellings
        // are derived inside that same bucket.
        final entryKey = entry.key.toString();
        var prefix = '';
        if (entryKey.startsWith('p:')) {
          final separator = entryKey.indexOf('::');
          if (separator > 0) prefix = entryKey.substring(0, separator + 2);
        }
        await _restoreMyListRow(
          box,
          row,
          row['sourceId'] as String,
          row['id'] as String,
          prefix: prefix,
          incomingKey: key,
        );
        continue;
      }
      final current = box.getMap(key);
      if (current != null) {
        if (!keepNewer) {
          // My List rows: existing wins whole, except a release year
          // the existing row lacks and the backup proves.
          if (boxName == _myListBox) await _fillReleaseYear(box, key, row);
          continue;
        }
        final currentMs = (current['updatedAt'] as num? ?? -1).toInt();
        final incomingMs = (row['updatedAt'] as num? ?? 0).toInt();
        if (incomingMs <= currentMs) continue;
      }
      await box.put(key, row);
    }
  }

  /// Fill-if-unknown release year on restore: the existing row wins
  /// whole (union merge), but a year it never recorded and the
  /// backup carries is patched in — only that key, so corrupt or
  /// future fields on the existing row survive, and an invalid
  /// backup year fills nothing. A stored valid year is never
  /// replaced, matching every other year path.
  Future<void> _fillReleaseYear(
    _LibraryMapBox box,
    String key,
    Map<String, dynamic> incoming,
  ) async {
    final year = parseReleaseYearValue(incoming['releaseYear']);
    if (year == null) return;
    final current = box.getMap(key);
    if (current == null) return;
    if (parseReleaseYearValue(current['releaseYear']) != null) return;
    await box.put(key, Map<dynamic, dynamic>.from(current)
      ..['releaseYear'] = year);
  }

  static bool _rowMatches(Map? raw, String sourceId, String itemId) =>
      raw != null && raw['sourceId'] == sourceId && raw['id'] == itemId;

  static int? _validYear(Object? value) {
    final year = switch (value) {
      int n => n,
      double d when d.isFinite && d == d.truncateToDouble() => d.toInt(),
      String text when RegExp(r'^\d{4}$').hasMatch(text.trim()) =>
        int.parse(text.trim()),
      _ => null,
    };
    return (year != null && year >= 1900 && year <= 2100) ? year : null;
  }

  /// Cloud-shaped smart-field validation, mirroring
  /// MyListStore's cloud validators: a corrupt value reads as
  /// no evidence, never as evidence a merge may keep or a
  /// valid value it may clobber.
  static String? _validText(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  static int? _validScore(Object? value) {
    if (value is! num || !value.isFinite || value != value.truncate()) {
      return null;
    }
    final score = value.toInt();
    return (score >= 0 && score <= 100) ? score : null;
  }

  static List<String>? _validGenres(Object? value) {
    Object? raw = value;
    if (raw is String) {
      try {
        raw = jsonDecode(raw);
      } catch (_) {
        return null;
      }
    }
    if (raw is! List) return null;
    final genres = <String>[
      for (final genre in raw)
        if (genre is String && genre.trim().isNotEmpty) genre.trim(),
    ];
    return genres.isEmpty ? null : genres;
  }

  /// Smart evidence from [secondary] folded into [primary]:
  /// a valid year the primary lacks, adult OR, and the other
  /// smart fields only where the primary states no valid
  /// value — each judged by the cloud validators above, so
  /// an invalid primary value yields to valid secondary
  /// evidence and invalid secondary evidence never clobbers
  /// a valid primary value.
  static Map<String, dynamic> _mergeEvidence(
    Map primary,
    Map? secondary,
  ) {
    final out = Map<String, dynamic>.from(primary);
    if (secondary == null) return out;
    out['releaseYear'] =
        _validYear(out['releaseYear']) ??
        _validYear(secondary['releaseYear']) ??
        out['releaseYear'];
    if (secondary['isAdult'] == true) out['isAdult'] = true;
    out['imdbId'] =
        _validText(out['imdbId']) ??
        _validText(secondary['imdbId']) ??
        out['imdbId'];
    out['genres'] =
        _validGenres(out['genres']) ??
        _validGenres(secondary['genres']) ??
        out['genres'];
    out['score'] =
        _validScore(out['score']) ??
        _validScore(secondary['score']) ??
        out['score'];
    out['savedFrom'] =
        _validText(out['savedFrom']) ??
        _validText(secondary['savedFrom']) ??
        out['savedFrom'];
    return out;
  }

  String _scopedKey(String prefix, String rawKey) =>
      '$prefix${hiveKey(rawKey, maxBytes: 255 - utf8.encode(prefix).length)}';

  String _legacyRowKey(String prefix, String sourceId, String itemId) =>
      _scopedKey(prefix, '$sourceId::$itemId');

  String _exactRowKey(String prefix, String sourceId, String itemId) =>
      _scopedKey(
        prefix,
        'ml1:${sourceId.length}:$sourceId:${itemId.length}:$itemId',
      );

  /// Move a mismatched occupant off [key] to its own exact
  /// key in the same bucket before a restore put lands there,
  /// mirroring MyListStore: an exact duplicate at its home
  /// absorbs its evidence, cycles/identity-less rows
  /// quarantine, nothing is overwritten.
  Future<void> _relocateOccupant(
    _LibraryMapBox box,
    String key,
    String sourceId,
    String itemId,
    String prefix, [
    Set<String>? visited,
  ]) async {
    final raw = box.getMap(key);
    if (raw == null || _rowMatches(raw, sourceId, itemId)) return;
    Future<void> quarantine() async {
      var n = 0;
      while (true) {
        final quarantineKey = _scopedKey(
          prefix,
          'mq1:${key.length}:$key:$n',
        );
        if (quarantineKey != key && !box.containsKey(quarantineKey)) {
          await box.put(quarantineKey, raw);
          await box.delete(key);
          return;
        }
        n++;
      }
    }

    final occupantSource = raw['sourceId'];
    final occupantId = raw['id'];
    if (occupantSource is! String || occupantId is! String) {
      await quarantine();
      return;
    }
    final home = _exactRowKey(prefix, occupantSource, occupantId);
    final seen = visited ?? <String>{};
    if (home == key || seen.contains(home)) {
      await quarantine();
      return;
    }
    seen.add(key);
    await _relocateOccupant(
      box,
      home,
      occupantSource,
      occupantId,
      prefix,
      seen,
    );
    final legacy = _legacyRowKey(prefix, occupantSource, occupantId);
    final legacyRaw = (legacy == key || legacy == home)
        ? null
        : box.getMap(legacy);
    final hasLegacyDuplicate = _rowMatches(
      legacyRaw,
      occupantSource,
      occupantId,
    );
    final homeRaw = box.getMap(home);
    if (homeRaw == null) {
      await box.put(
        home,
        hasLegacyDuplicate
            ? _mergeEvidence(raw, legacyRaw)
            : Map<String, dynamic>.from(raw),
      );
    } else if (_rowMatches(homeRaw, occupantSource, occupantId)) {
      var merged = _mergeEvidence(homeRaw, raw);
      if (hasLegacyDuplicate) merged = _mergeEvidence(merged, legacyRaw);
      await box.put(home, merged);
    } else {
      await quarantine();
      return;
    }
    // Delete old keys only while they still hold this exact
    // row: cross-spelling relocation can swap a different
    // title onto either key meanwhile.
    if (hasLegacyDuplicate &&
        _rowMatches(box.getMap(legacy), occupantSource, occupantId)) {
      await box.delete(legacy);
    }
    if (_rowMatches(box.getMap(key), occupantSource, occupantId)) {
      await box.delete(key);
    }
  }

  /// Land [row] at its exact home, relocating a foreign
  /// occupant there first and merging into an exact row
  /// already home. False when the occupant could not move.
  Future<bool> _landExactRestore(
    _LibraryMapBox box,
    Map<String, dynamic> row,
    String sourceId,
    String itemId,
    String prefix,
    String exactKey,
  ) async {
    await _relocateOccupant(box, exactKey, sourceId, itemId, prefix);
    final occupant = box.getMap(exactKey);
    if (occupant == null) {
      await box.put(exactKey, row);
      return true;
    }
    if (_rowMatches(occupant, sourceId, itemId)) {
      await box.put(exactKey, _mergeEvidence(occupant, row));
      return true;
    }
    return false;
  }

  /// Restore one My List row by exact identity, whichever
  /// spelling(s) already hold it: evidence merges into the
  /// anti-forge row and a legacy duplicate collapses into it,
  /// instead of the union check on one spelling adding a
  /// second copy or dropping the incoming evidence. A fresh
  /// row keeps the spelling it arrived under (the legacy join
  /// for the default bucket, the dumped key for a profile),
  /// unless that spelling is occupied by the forge twin —
  /// then it lands on the exact key so neither title is lost.
  Future<void> _restoreMyListRow(
    _LibraryMapBox box,
    Map<String, dynamic> row,
    String sourceId,
    String itemId, {
    required String prefix,
    String? incomingKey,
  }) async {
    final legacyKey = _legacyRowKey(prefix, sourceId, itemId);
    final exactKey = _exactRowKey(prefix, sourceId, itemId);
    final exactRaw = box.getMap(exactKey);
    final legacyRaw = box.getMap(legacyKey);
    final exactExists = _rowMatches(exactRaw, sourceId, itemId);
    final legacyExists = _rowMatches(legacyRaw, sourceId, itemId);
    if (exactExists) {
      var merged = _mergeEvidence(exactRaw!, row);
      if (legacyExists) merged = _mergeEvidence(merged, legacyRaw);
      await box.put(exactKey, merged);
      if (legacyExists &&
          legacyKey != exactKey &&
          _rowMatches(box.getMap(legacyKey), sourceId, itemId)) {
        await box.delete(legacyKey);
      }
      return;
    }
    if (legacyExists) {
      final merged = _mergeEvidence(legacyRaw!, row);
      if (await _landExactRestore(
        box,
        merged,
        sourceId,
        itemId,
        prefix,
        exactKey,
      )) {
        if (legacyKey != exactKey &&
            _rowMatches(box.getMap(legacyKey), sourceId, itemId)) {
          await box.delete(legacyKey);
        }
      } else {
        await box.put(legacyKey, merged); // could not move; keep merged
      }
      return;
    }
    if (incomingKey != null) {
      if (incomingKey == legacyKey && legacyRaw != null) {
        // Forge twin under the legacy spelling: exact key.
        await _landExactRestore(box, row, sourceId, itemId, prefix, exactKey);
        return;
      }
      if (incomingKey != legacyKey && incomingKey != exactKey) {
        final incomingRaw = box.getMap(incomingKey);
        if (incomingRaw != null) {
          // A foreign row occupies the dumped key: it keeps
          // that key, and the restored row lands at its exact
          // home instead of being dropped. The same exact row
          // already there is union — existing wins.
          if (!_rowMatches(incomingRaw, sourceId, itemId)) {
            await _landExactRestore(
              box,
              row,
              sourceId,
              itemId,
              prefix,
              exactKey,
            );
          }
          return;
        }
        // An unoccupied foreign spelling is preserved only
        // inside its own profile bucket; a key outside it
        // (hashed whole, forged prefix) lands at exact home.
        if (prefix.isNotEmpty && !incomingKey.startsWith(prefix)) {
          await _landExactRestore(
            box,
            row,
            sourceId,
            itemId,
            prefix,
            exactKey,
          );
          return;
        }
        await box.put(incomingKey, row);
        return;
      }
      if (box.containsKey(incomingKey)) {
        if (incomingKey == exactKey) {
          await _landExactRestore(
            box,
            row,
            sourceId,
            itemId,
            prefix,
            exactKey,
          );
        }
        return; // union, existing wins
      }
      await box.put(incomingKey, row);
      return;
    }
    if (legacyRaw == null) {
      await box.put(legacyKey, row); // union, never overwrite
      return;
    }
    // Forge twin under the legacy spelling: exact key.
    await _landExactRestore(box, row, sourceId, itemId, prefix, exactKey);
  }

  /// Union-merges a `{hiveKey: value}` map (as dumped by [_dumpKeyed]) into
  /// [box]: adds only keys not already present, never overwrites the current
  /// session's data. No-op when the box is closed or [raw] is missing/not a
  /// Map — covers both an old backup that lacks the key and a malformed one.
  Future<void> _mergeKeyed(
    String box,
    Object? raw, {
    required bool asMap,
  }) async {
    if (raw is! Map || !Hive.isBoxOpen(box)) return;
    final b = _boxFor(box, map: asMap);
    if (asMap && b == null) return;
    if (asMap) {
      final b = _LibraryMapBox.open(box);
      for (final e in raw.entries) {
        final key = hiveKey(e.key.toString());
        if (b.containsKey(key)) continue;
        final v = e.value;
        if (v is Map) await b.put(key, Map<String, dynamic>.from(v));
      }
      return;
    }
    // Sama akar _dumpKeyed: tulis lewat tipe yang terbuka
    // (dynamic/String/Object?/Object); nilai bukan String
    // ke box bertipe String/Object dilewati fail-closed,
    // tipe asing = no-op, bukan abort seluruh merge.
    for (final write in <Future<void> Function()>[
      () async {
        final b = Hive.box<dynamic>(box);
        for (final e in raw.entries) {
          final key = hiveKey(e.key.toString());
          if (!b.containsKey(key)) await b.put(key, e.value);
        }
      },
      () async {
        final b = Hive.box<String>(box);
        for (final e in raw.entries) {
          final key = hiveKey(e.key.toString());
          if (!b.containsKey(key) && e.value is String) {
            await b.put(key, e.value as String);
          }
        }
      },
      () async {
        final b = Hive.box<Object?>(box);
        for (final e in raw.entries) {
          final key = hiveKey(e.key.toString());
          if (!b.containsKey(key) && e.value is String) {
            await b.put(key, e.value as String);
          }
        }
      },
      () async {
        final b = Hive.box<Object>(box);
        for (final e in raw.entries) {
          final key = hiveKey(e.key.toString());
          if (!b.containsKey(key) && e.value is String) {
            await b.put(key, e.value as String);
          }
        }
      },
    ]) {
      try {
        await write();
        return;
      } on HiveError {
        continue;
      }
    }
  }
}
