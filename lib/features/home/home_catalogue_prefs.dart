import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// What Home is showing: a metadata catalogue, an installed source, or the
/// Stremio addon catalogue.
enum HomeCatalogueKind { metadata, source, stremio }

/// Home-only catalogue choice. It does not change the app's active source or
/// the source used for playback and downloads.
///
/// The picked source is remembered SEPARATELY PER MODE: anime and manga have
/// disjoint source lists, so one shared slot meant every mode switch resolved
/// a fallback (active-or-first) and persisted it over the user's real pick —
/// flipping to manga and back silently forgot the anime source. `sourceIdFor`
/// / `setSourceIdFor` key the slot by mode; the old single key is kept purely
/// as a one-time migration read for installs that predate the split.
class HomeCataloguePrefs {
  HomeCataloguePrefs._();

  static const boxName = 'app_prefs';
  static const _modeKey = 'homeCatalogueMode';
  static const _sourceIdKey = 'homeCatalogueSourceId';
  static ValueNotifier<bool>? _sourceSelection;

  /// Bumped on every catalogue write. Unlike [sourceSelection] (source vs
  /// metadata only) this also fires when Source ↔ Stremio changes, so Home
  /// reloads the rows it should actually be showing.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);


  /// Adapter baca fail-closed: box bersama `app_prefs` yang terbuka
  /// dengan tipe asing (mis. `Box<List>`) atau tertutup tidak boleh throw
  /// dan membatalkan Home; baca jatuh ke metadata/null. Whitelist
  /// dynamic/Object?/Object saja, tanpa menyentuh box asing dan tanpa
  /// membuka box bersama dari sini (dibuka saat boot).
  static Object? _getOrNull(String key) {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Object? Function(String) Function()>[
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

  /// Pasangan tulis [_getOrNull]: whitelist dynamic/Object?/Object
  /// saja; tipe asing/tertutup fail-closed (false, zero write).
  static Future<bool> _putOrFalse(String key, Object value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String, Object) Function()>[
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

  static Future<bool> _deleteOrFalse(String key) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String) Function()>[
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

  static String _savedKind() {
    final value = _getOrNull(_modeKey);
    return value is String && value.isNotEmpty ? value : 'metadata';
  }

  static HomeCatalogueKind get catalogueKind {
    switch (_savedKind()) {
      case 'source':
        return HomeCatalogueKind.source;
      case 'stremio':
        return HomeCatalogueKind.stremio;
      default:
        return HomeCatalogueKind.metadata;
    }
  }

  /// True when Home shows a installed-source catalogue (the pre-Stremio
  /// behaviour). Stremio has its own value and must not be mistaken for it.
  static bool get sourceSelected => catalogueKind == HomeCatalogueKind.source;

  static bool get stremioSelected => catalogueKind == HomeCatalogueKind.stremio;

  /// True for any non-metadata Home (source catalogue or Stremio).
  static bool get catalogueShown => catalogueKind != HomeCatalogueKind.metadata;

  static ValueNotifier<bool> get sourceSelection {
    final selected = sourceSelected;
    final notifier = _sourceSelection ??= ValueNotifier(selected);
    if (notifier.value != selected) notifier.value = selected;
    return notifier;
  }

  static String _keyFor(ContentMode mode) => '$_sourceIdKey.${mode.name}';

  /// The saved source for [mode], falling back to the pre-split single slot
  /// once (then the next write for [mode] takes over permanently).
  ///
  /// Stremio stays selected even if the previous content mode was reading.
  /// Per-mode source choices remain saved for when source catalogue is selected.
  static String? sourceIdFor(ContentMode mode) {
    if (stremioSelected) return 'stremio';
    final id = _getOrNull(_keyFor(mode));
    if (id is String && id.isNotEmpty) return id;
    return sourceId;
  }

  /// Legacy single slot: pre-split installs only. New code uses [sourceIdFor].
  static SourceId? get sourceId {
    final id = _getOrNull(_sourceIdKey);
    return SourceId.fromNullable(id is String && id.isNotEmpty ? id : null);
  }

  static Future<void> setCatalogue(
    ContentMode mode,
    HomeCatalogueKind kind,
  ) async {
    if (await _putOrFalse(_modeKey, kind.name)) _changed();
  }

  static Future<void> setSourceSelected(bool selected) async {
    if (await _putOrFalse(_modeKey, selected ? 'source' : 'metadata')) {
      _changed();
    }
  }

  static Future<void> setSourceIdFor(ContentMode mode, EntityId id) async {
    if (id.isEmpty) return;
    if (id == 'stremio') {
      if (await _putOrFalse(_modeKey, 'stremio')) _changed();
      return;
    }
    if (!await _putSourceId(mode, id)) return;
    if (stremioSelected) {
      await _putOrFalse(_modeKey, 'source');
    }
    _changed();
  }

  /// Legacy single-slot write (pre-split installs). Prefer [setSourceIdFor].
  static Future<void> setSourceId(EntityId id) async {
    if (id.isEmpty) return;
    await _putOrFalse(_sourceIdKey, id);
  }

  static Future<bool> _putSourceId(ContentMode mode, EntityId id) async {
    if (!await _putOrFalse(_keyFor(mode), id)) return false;
    // The split supersedes the shared slot; drop it so a stale value can
    // never shadow a per-mode pick again.
    await _deleteOrFalse(_sourceIdKey);
    return true;
  }

  static void _changed() {
    _sourceSelection?.value = sourceSelected;
    revision.value++;
  }
}

