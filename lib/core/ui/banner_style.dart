import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One selectable Home banner.
class BannerStyleOption {
  const BannerStyleOption({
    required this.id,
    required this.label,
    required this.blurb,
  });

  /// Persisted — never rename. Matches [BannerStyle.options].
  final EntityId id;
  final String label;

  /// One line under the card in the picker.
  final String blurb;
}

/// Which banner Home draws behind the floating header.
///
/// Shaped like [SplashStyle] next to it in Settings, and for the same reason:
/// the choice is persisted, so the ids are permanent once shipped.
///
/// Edge is the default; previously saved style ids keep their selection.
class BannerStyle {
  BannerStyle._();

  static const String boxName = 'app_prefs';
  static const String _key = 'homeBannerStyle';

  static const EntityId defaultId = EntityId(edgeId);
  static const EntityId panelsId = EntityId('panels');
  static const EdgeId edgeId = EdgeId('edge');

  /// [defaultId] first, so the picker leads with what a fresh install wears.
  static const List<BannerStyleOption> options = [
    BannerStyleOption(id: EntityId(edgeId), label: 'Edge', blurb: 'Full-width artwork'),
    BannerStyleOption(id: EntityId('card'), label: 'Card', blurb: 'Inset artwork card'),
    BannerStyleOption(id: panelsId, label: 'Panels', blurb: 'A manga spread'),
  ];

  /// Falls back to [defaultId] for anything unknown, so a build that drops an
  /// option can't leave Home with no banner to draw.
  /// The shared box, or null when it is closed or foreign-typed.
  ///
  /// `app_prefs` is shared with other pickers; if some other owner
  /// opened it with a concrete type, a plain Hive.box call crashes
  /// HiveError. Fail closed instead: reads fall back to [defaultId]
  /// and writes stay inert, leaving the foreign box untouched and
  /// never reopening it.
  static Box<dynamic>? get _boxOrNull {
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
      // Box<String> sah (siklus248): nilai banner memang String.
      final box = Hive.box<String>(boxName);
      if (box.runtimeType.toString().contains('<String>')) return box;
    } on HiveError {
      // Not String-typed either.
    }
    return null;
  }

  static EntityId get selectedId {
    final box = _boxOrNull;
    if (box == null) return defaultId;
    final Object? v;
    try {
      v = box.get(_key);
    } on HiveError {
      return defaultId;
    }
    if (v is String && options.any((o) => o.id == v)) return EntityId(v);
    return defaultId;
  }

  /// The live value Home listens to.
  ///
  /// The splash can afford to read its pref once at launch — it is only on
  /// screen at launch. This one is a tap and a back-press away from being
  /// looked at, so Home rebuilds on the change instead of waiting for a cold
  /// start and looking broken in between.
  ///
  /// Lazy on purpose: the first read happens when Home builds, by which point
  /// bootstrap has opened the box.
  static final ValueNotifier<String> current = ValueNotifier<String>(
    selectedId,
  );

  static Future<void> select(EntityId id) async {
    if (!options.any((o) => o.id == id)) return;
    final box = _boxOrNull;
    if (box == null) return;
    try {
      await box.put(_key, id);
    } on HiveError {
      return;
    }
    current.value = id;
  }
}

