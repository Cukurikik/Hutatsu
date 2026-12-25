import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Per-series reading overrides for the manga reader — the "this title
/// always reads this way, regardless of my global default" escape hatch.
/// Same shape as [ReaderPrefs]: a tiny untyped Hive box, opened once during
/// bootstrap, read anywhere via `sl<ReaderOverrideStore>()`.
///
/// Each series (`sourceId:showId`) gets one Hive entry holding a small map
/// of whichever of {mode, fit} the user actually overrode — nothing entered
/// means nothing stored. An empty box makes [effectiveMode]/[effectiveFit]
/// fall straight through to the global [ReaderPrefs], so a fresh install (or
/// any title never touched here) reads exactly as it did before per-series
/// overrides existed.
class ReaderOverrideStore {
  static const String boxName = 'reader_overrides';

  /// Opens the overrides box. Call once during app bootstrap before
  /// constructing, same as [ReaderPrefs.init].
  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  /// Null when the box is closed or was opened with a foreign
  /// type: a plain Hive.box call crashes HiveError there, and
  /// override reads happen synchronously while building the
  /// reader. Fail closed — no override, global prefs apply,
  /// setters inert — instead of crashing the reading surface.
  Box? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Box Function()>[
      () => Hive.box<dynamic>(boxName),
      () => Hive.box<Object?>(boxName),
      () => Hive.box<Object>(boxName),
      () => Hive.box<Map>(boxName),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return null;
  }

  String _key(SourceId sourceId, ShowId showId) =>
      hiveKey('$sourceId:$showId');

  static const Set<String> _modes = {'ltr', 'rtl', 'vertical'};
  static const Set<String> _fits = {
    'contain',
    'width',
    'height',
    'original',
    'smart',
  };

  Map<String, dynamic> _entry(SourceId sourceId, ShowId showId) {
    final raw = _boxOrNull?.get(_key(sourceId, showId));
    if (raw is! Map) return {};
    // Junk entries may carry non-String keys; Map.from would
    // throw on those, so keep only the String-keyed fields.
    return {
      if (_valid(raw['mode'], _modes) != null) 'mode': raw['mode'],
      if (_valid(raw['fit'], _fits) != null) 'fit': raw['fit'],
    };
  }

  String? _valid(Object? raw, Set<String> allowed) =>
      raw is String && allowed.contains(raw) ? raw : null;

  /// Writes (or, when [value] is null, deletes) one field of a series'
  /// override entry. Drops the whole entry once it holds nothing, so a title
  /// with every override cleared leaves no trace in the box.
  Future<void> _putField(
    SourceId sourceId,
    ShowId showId,
    String field,
    String? value,
  ) async {
    final box = _boxOrNull;
    if (box == null) return;
    final entry = _entry(sourceId, showId);
    if (value == null) {
      entry.remove(field);
    } else {
      entry[field] = value;
    }
    if (entry.isEmpty) return box.delete(_key(sourceId, showId));
    return box.put(_key(sourceId, showId), entry);
  }

  /// This series' reading-direction override: 'ltr' | 'rtl' | 'vertical' —
  /// the same values `ReaderPrefs.direction` uses — or null when the title
  /// just follows the global default.
  String? modeOverride(SourceId sourceId, ShowId showId) =>
      _valid(_entry(sourceId, showId)['mode'], _modes);

  Future<void> setModeOverride(SourceId sourceId, ShowId showId, String? value) =>
      _putField(sourceId, showId, 'mode', _valid(value, _modes));

  /// This series' fit override — same value set as `ReaderPrefs.fitMode` —
  /// or null when it follows the global default.
  String? fitOverride(SourceId sourceId, ShowId showId) =>
      _valid(_entry(sourceId, showId)['fit'], _fits);

  Future<void> setFitOverride(SourceId sourceId, ShowId showId, String? value) =>
      _putField(sourceId, showId, 'fit', _valid(value, _fits));

  /// The direction this series actually reads with: its own override if
  /// set, else the global default.
  String effectiveMode(SourceId sourceId, ShowId showId, ReaderPrefs prefs) =>
      modeOverride(sourceId, showId) ?? prefs.direction;

  /// The fit this series actually renders with: its own override if set,
  /// else the global default.
  String effectiveFit(SourceId sourceId, ShowId showId, ReaderPrefs prefs) =>
      fitOverride(sourceId, showId) ?? prefs.fitMode;
}

