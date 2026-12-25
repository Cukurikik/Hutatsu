import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// How a list/grid card enters. [rise] is the default — the fade + lift that
/// reads as motion without being showy; the other two are for people who want
/// either less movement or more.
enum ListAnimStyle {
  /// Fade in while lifting and scaling up slightly. The default.
  rise,

  /// Opacity only. The quietest option that's still an animation — for anyone
  /// who finds movement distracting but doesn't want cards snapping in.
  fade,

  /// Scale up from noticeably smaller, no travel. The showiest of the three.
  zoom,
}

/// List/grid entrance settings: whether cards animate in, and which way.
///
/// [listAnimations] and [style] are held in memory so [RevealItem] can read
/// them per-item for free; Hive is only touched at init and when the user
/// changes something.
class AnimationPrefs {
  static const String boxName = 'ui_prefs';
  static const String _key = 'listAnimations';
  static const String _styleKey = 'listAnimStyle';

  static bool _listAnimations = true;

  /// Incognito session override from the accessibility centre
  /// (UX18): memory only, never persisted. Null means no override.
  static bool? sessionReduceMotion;

  /// Live value read by every reveal. On by default; off means cards appear
  /// with no animation at all. A session reduce-motion override
  /// wins over the persisted value while it is set.
  static bool get listAnimations =>
      sessionReduceMotion == null ? _listAnimations : !sessionReduceMotion!;
  static set listAnimations(bool value) => _listAnimations = value;

  /// Which entrance to use when [listAnimations] is on.
  static ListAnimStyle style = ListAnimStyle.rise;

  /// Bumped when either setting changes, so the Appearance screen (and
  /// anything else that cares) can rebuild. Cards already revealed keep
  /// whatever they were revealed with — a change applies as you scroll on.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// The shared box, or null when it is foreign-typed.
  ///
  /// `ui_prefs` is shared with other pickers; if some other owner
  /// opened it with a concrete type, a plain Hive.box call crashes
  /// HiveError. Fail closed instead: reads fall back to defaults
  /// and writes stay inert, leaving the foreign box untouched and
  /// never reopening it. A closed box is opened safely first, as
  /// before, so a fresh install still persists.
  static Future<Box<dynamic>?> _openOrNull() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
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
      return null;
    }
  }

  static Future<void> init() async {
    final box = await _openOrNull();
    if (box == null) {
      listAnimations = true;
      style = ListAnimStyle.rise;
      return;
    }
    final Object? rawToggle;
    final Object? rawStyle;
    try {
      rawToggle = box.get(_key);
      rawStyle = box.get(_styleKey);
    } on HiveError {
      listAnimations = true;
      style = ListAnimStyle.rise;
      return;
    }
    listAnimations = rawToggle is bool ? rawToggle : true;
    style = _styleFromName(rawStyle is String ? rawStyle : null);
  }

  static Future<void> setListAnimations(bool value) async {
    // In-memory choice applies even when the shared box is
    // foreign-typed (write inert, zero-write); pin siklus126.
    sessionReduceMotion = null;
    _listAnimations = value;
    revision.value++;
    final box = await _openOrNull();
    if (box == null) return;
    try {
      await box.put(_key, value);
    } on HiveError {
      // Foreign-typed box: the in-memory choice still applies.
    }
  }

  static Future<void> setStyle(ListAnimStyle value) async {
    style = value;
    revision.value++;
    final box = await _openOrNull();
    if (box == null) return;
    try {
      await box.put(_styleKey, value.name);
    } on HiveError {
      // Foreign-typed box: the in-memory choice still applies.
    }
  }

  /// Unknown/absent name falls back to the default rather than throwing — an
  /// older install has no stored style, and a value written by a newer build
  /// shouldn't break an older one.
  @visibleForTesting
  static ListAnimStyle styleFromNameForTest(String? name) =>
      _styleFromName(name);

  static ListAnimStyle _styleFromName(String? name) => switch (name) {
        'fade' => ListAnimStyle.fade,
        'zoom' => ListAnimStyle.zoom,
        _ => ListAnimStyle.rise,
      };
}
