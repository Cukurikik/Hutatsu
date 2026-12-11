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

  Box get _box => Hive.box(boxName);

  String _key(SourceId sourceId, ShowId showId) =>
      hiveKey('$sourceId:$showId');

  Map<String, dynamic> _entry(SourceId sourceId, ShowId showId) {
    final raw = _box.get(_key(sourceId, showId));
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return {};
  }

  /// Writes (or, when [value] is null, deletes) one field of a series'
  /// override entry. Drops the whole entry once it holds nothing, so a title
  /// with every override cleared leaves no trace in the box.
  Future<void> _putField(
    SourceId sourceId,
    ShowId showId,
    String field,
    String? value,
  ) {
    final entry = _entry(sourceId, showId);
    if (value == null) {
      entry.remove(field);
    } else {
      entry[field] = value;
    }
    if (entry.isEmpty) return _box.delete(_key(sourceId, showId));
    return _box.put(_key(sourceId, showId), entry);
  }

  /// This series' reading-direction override: 'ltr' | 'rtl' | 'vertical' —
  /// the same values `ReaderPrefs.direction` uses — or null when the title
  /// just follows the global default.
  String? modeOverride(SourceId sourceId, ShowId showId) =>
      _entry(sourceId, showId)['mode'] as String?;

  Future<void> setModeOverride(SourceId sourceId, ShowId showId, String? value) =>
      _putField(sourceId, showId, 'mode', value);

  /// This series' fit override — same value set as `ReaderPrefs.fitMode` —
  /// or null when it follows the global default.
  String? fitOverride(SourceId sourceId, ShowId showId) =>
      _entry(sourceId, showId)['fit'] as String?;

  Future<void> setFitOverride(SourceId sourceId, ShowId showId, String? value) =>
      _putField(sourceId, showId, 'fit', value);

  /// The direction this series actually reads with: its own override if
  /// set, else the global default.
  String effectiveMode(SourceId sourceId, ShowId showId, ReaderPrefs prefs) =>
      modeOverride(sourceId, showId) ?? prefs.direction;

  /// The fit this series actually renders with: its own override if set,
  /// else the global default.
  String effectiveFit(SourceId sourceId, ShowId showId, ReaderPrefs prefs) =>
      fitOverride(sourceId, showId) ?? prefs.fitMode;
}
