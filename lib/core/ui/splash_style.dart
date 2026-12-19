import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One selectable splash animation.
class SplashStyleOption {
  const SplashStyleOption({required this.id, required this.label});

  /// Persisted — never rename. Matches [SplashStyle.options].
  final EntityId id;
  final String label;
}

/// Which animation the splash plays.
///
/// Shaped like the launcher-icon picker next to it in Settings, and for the
/// same reason: the choice is persisted, so ids are permanent once shipped.
///
/// Unlike the icon picker there is no native side to disagree with — this is
/// read straight off the box at build time, so [selectedId] is the whole truth
/// and needs no reconciling.
class SplashStyle {
  SplashStyle._();

  static const String boxName = 'app_prefs';
  static const String _key = 'splashStyleId';

  /// Used when no splash choice has been saved.
  static const EntityId defaultId = hutatsuId;

  /// The Hutatsu mark animation (crescent + katana), the default.
  static const EntityId hutatsuId = EntityId('hutatsu');

  /// Id this same animation shipped under in earlier builds.
  ///
  /// The id was renamed, but installs that already saved it must keep their
  /// choice: a stored 'bankai' still reads back as [hutatsuId] (see
  /// [selectedId]) and a write of it lands as [hutatsuId] (see [select]).
  /// Never reuse 'bankai' for a different animation.
  static const EntityId _legacyBankaiId = EntityId('bankai');

  /// [defaultId] first, so the picker leads with what a fresh install wears.
  static const List<SplashStyleOption> options = [
    SplashStyleOption(id: hutatsuId, label: 'Hutatsu'),
    SplashStyleOption(id: EntityId('wordmark'), label: 'Wordmark'),
  ];

  /// Falls back to [defaultId] for anything unknown, so a build that drops an
  /// option can't leave the splash with nothing to play.
  ///
  /// MUST tolerate the box being closed. The splash is on screen *while*
  /// `initDependencies()` is still opening boxes, so this is read before the
  /// store exists — `Hive.box()` throws there, and a throw inside the splash's
  /// build is a blank screen on every cold start. Same guard `isOnboarded()`
  /// uses, for the same reason.
  static EntityId get selectedId {
    if (!Hive.isBoxOpen(boxName)) return defaultId;
    final v = Hive.box(boxName).get(_key);
    if (v is String) {
      // Migration (ronde 11, completed R-B1): the animation used to be
      // stored under the legacy id. Same animation, new id — the saved
      // choice survives the rename, and the stored value itself is
      // rewritten so no legacy id is left in the pref.
      if (v == _legacyBankaiId) {
        Hive.box(boxName).put(_key, hutatsuId).ignore();
        return hutatsuId;
      }
      if (options.any((o) => o.id == v)) return EntityId(v);
    }
    return defaultId;
  }

  static Future<void> select(EntityId id) async {
    // Accept the legacy id too: a stale caller still lands on the same
    // animation instead of silently doing nothing.
    final effectiveId = id == _legacyBankaiId ? hutatsuId : id;
    if (!options.any((o) => o.id == effectiveId)) return;
    if (!Hive.isBoxOpen(boxName)) return;
    await Hive.box(boxName).put(_key, effectiveId);
  }
}
