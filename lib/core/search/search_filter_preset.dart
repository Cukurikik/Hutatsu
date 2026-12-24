import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../types/id_url_types.dart';
import '../zmode/metadata_filters.dart';
import 'search_facets.dart';

/// AY31: named search-filter presets, per profile.
///
/// Filter state used to be global (`SearchPrefs` had no profile
/// scope until AY13), so one profile's genre/sort choices leaked
/// into every other profile on the device, and there was no way to
/// keep a named preset at all. Presets live in their own Hive box
/// under [profileScopedKey]; identity fails closed — a blank/invalid
/// profile id or incognito writes nothing and reads nothing, so an
/// incognito session leaves no preset trace and cannot see the
/// profile's saved presets either.
///
/// AY13 name/cap hardening: preset names match trimmed and
/// case-insensitively (saving 'AKSI' overwrites 'Aksi' instead of
/// stacking a twin the load path then cannot tell apart), stored
/// names are trimmed on read, and the write path reads ALL stored
/// presets before rewriting the map — before this, a legacy/corrupt
/// map over [maxPresetsPerProfile] was truncated on read and the
/// next save/delete silently dropped every preset past the cap.
class SearchFilterPresetStore {
  SearchFilterPresetStore({bool Function()? incognito})
    : _incognito = incognito ?? (() => IncognitoMode.on);

  final bool Function() _incognito;

  static const String boxName = 'search_filter_presets';
  static const String _legacyKey = 'presets';
  static const int maxPresetsPerProfile = 24;
  static const int maxNameLength = 48;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  /// True once the box is open (boot opens it; the sheet's lazy
  /// init is only a fallback for surfaces built before boot).
  bool get isReady => Hive.isBoxOpen(boxName);

  // A foreign-typed search_filter_presets box (opened
  // Box<int>/Box<String> by a bad restore or another build) must
  // fail closed — reads empty, writes false zero-write — instead
  // of crashing the search sheet with HiveError on a plain
  // Hive.box call. The foreign box is left untouched and never
  // reopened here; boot/init owns opening. Compatible typings
  // (dynamic/Object?/Object/Map) read and write the same Map
  // payload exactly as before.
  Box<dynamic>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Foreign-typed: fall through to the whitelist.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Not Object?-typed either.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      // Not Object-typed either.
    }
    try {
      return Hive.box<Map<dynamic, dynamic>>(boxName);
    } on HiveError {
      return null;
    }
  }

  bool _sealed(ProfileId profileId) =>
      _incognito() || !isValidProfileId(profileId.value.trim()) ||
      profileId.value.trim() != profileId.value;

  static String _nameKey(String name) => name.trim().toLowerCase();

  /// Every stored preset for [key], names trimmed, first spelling
  /// of a case-insensitive duplicate kept. No cap truncation here:
  /// the cap gates NEW saves, it never deletes what is stored.
  Map<String, T> _readAll<T>(
    ProfileId profileId,
    String key,
    T? Function(Object? raw) decode,
  ) {
    if (_sealed(profileId)) return const {};
    final box = _boxOrNull;
    if (box == null) return const {};
    final Object? raw;
    try {
      raw = box.get(profileScopedKey(profileId, key));
    } on HiveError {
      return const {};
    }
    if (raw is! Map) return const {};
    final out = <String, T>{};
    final seen = <String>{};
    for (final entry in raw.entries) {
      final name = entry.key;
      if (name is! String || name.trim().isEmpty) continue;
      if (!seen.add(_nameKey(name))) continue;
      final value = decode(entry.value);
      if (value == null) continue;
      out[name.trim()] = value;
    }
    return out;
  }

  Map<String, SearchFacets> _read(ProfileId profileId) =>
      _readAll(profileId, _legacyKey, SearchFacets.fromMap);

  /// Preset names saved for [profileId], sorted. Empty when sealed.
  List<String> names(ProfileId profileId) =>
      _read(profileId).keys.toList()..sort();

  SearchFacets? load(ProfileId profileId, String name) {
    final key = _nameKey(name);
    for (final e in _read(profileId).entries) {
      if (_nameKey(e.key) == key) return e.value;
    }
    return null;
  }

  Future<bool> _save<T>(
    ProfileId profileId,
    String key,
    String name,
    T value,
    Map<String, T> presets,
    Object? Function(T value) encode,
  ) async {
    final trimmed = name.trim();
    if (_sealed(profileId) ||
        trimmed.isEmpty ||
        trimmed.length > maxNameLength) {
      return false;
    }
    final box = _boxOrNull;
    if (box == null) return false;
    final next = Map<String, T>.of(presets);
    final existing = next.keys
        .where((k) => _nameKey(k) == _nameKey(trimmed))
        .firstOrNull;
    if (existing == null && next.length >= maxPresetsPerProfile) {
      return false;
    }
    // Overwrite keeps the first spelling, so the chip does not
    // rename itself under the user's finger.
    next[existing ?? trimmed] = value;
    try {
      await box.put(profileScopedKey(profileId, key), {
        for (final e in next.entries) e.key: encode(e.value),
      });
    } on HiveError {
      return false;
    }
    return true;
  }

  Future<bool> _delete<T>(
    ProfileId profileId,
    String key,
    String name,
    Map<String, T> presets,
    Object? Function(T value) encode,
  ) async {
    if (_sealed(profileId)) return false;
    final box = _boxOrNull;
    if (box == null) return false;
    final next = Map<String, T>.of(presets);
    final existing = next.keys
        .where((k) => _nameKey(k) == _nameKey(name))
        .firstOrNull;
    if (existing == null) return false;
    next.remove(existing);
    try {
      await box.put(profileScopedKey(profileId, key), {
        for (final e in next.entries) e.key: encode(e.value),
      });
    } on HiveError {
      return false;
    }
    return true;
  }

  /// Saves [facets] as preset [name] for [profileId]. False — and
  /// nothing written — when sealed, the name is unusable, or the
  /// profile already holds [maxPresetsPerProfile] other presets.
  Future<bool> save(
    ProfileId profileId,
    String name,
    SearchFacets facets,
  ) => _save(
    profileId,
    _legacyKey,
    name,
    facets,
    _read(profileId),
    (f) => f.toMap(),
  );

  Future<bool> delete(ProfileId profileId, String name) => _delete(
    profileId,
    _legacyKey,
    name,
    _read(profileId),
    (f) => f.toMap(),
  );

  // AY12: metadata-filter presets for the TV Filters page, same
  // box, same per-profile fail-closed gate, separate key so the
  // phone facet presets and TV meta presets never collide. The
  // value is MetaFilters' own JSON, so operator/excluded genres
  // ride the one serialization the search bloc already carries.
  static const String _metaKey = 'meta_presets';

  Map<String, MetaFilters> _readMeta(ProfileId profileId) => _readAll(
    profileId,
    _metaKey,
    (raw) => MetaFilters.fromJson(raw is String ? raw : null),
  );

  List<String> metaNames(ProfileId profileId) =>
      _readMeta(profileId).keys.toList()..sort();

  MetaFilters? metaLoad(ProfileId profileId, String name) {
    final key = _nameKey(name);
    for (final e in _readMeta(profileId).entries) {
      if (_nameKey(e.key) == key) return e.value;
    }
    return null;
  }

  Future<bool> metaSave(
    ProfileId profileId,
    String name,
    MetaFilters filters,
  ) => _save(
    profileId,
    _metaKey,
    name,
    filters,
    _readMeta(profileId),
    (f) => f.toJson(),
  );

  Future<bool> metaDelete(ProfileId profileId, String name) => _delete(
    profileId,
    _metaKey,
    name,
    _readMeta(profileId),
    (f) => f.toJson(),
  );
}
