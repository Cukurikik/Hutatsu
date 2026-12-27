import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import 'package:hutatsu/core/collections/reconcile_order.dart';
import 'package:hive/hive.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// A tab the phone dock can show.
///
/// A STABLE identity, deliberately not a position. The shell used to key
/// everything off the slot number (`_index == 4` meant Settings, `== 1` meant
/// Schedule), which is fine while the five tabs are hardcoded and wrong the
/// moment the user can reorder or hide them.
enum DockTab {
  home('Home'),
  myList('My List'),
  downloads('Downloads'),
  history('History'),
  sources('Sources'),
  search('Search'),
  music('Music'),
  profile('Profile');

  const DockTab(this.label);

  /// What the dock prints under the icon.
  final String label;

  /// Profile is the only way into Settings — and Settings is where this very
  /// list is edited. Hiding it would strand the user with no way back, so it
  /// is pinned: always present, never reorderable off the end.
  bool get isPinned => this == DockTab.profile;
}

enum NavBarStyle { dock, liquid }

/// Which tabs the phone dock shows, and in what order.
///
/// Phone only — the TV rail ([RootShellTv]) has its own fixed list and is
/// untouched by this.
class NavPrefs extends ChangeNotifier {
  static const String boxName = 'nav_prefs';
  static const String _tabsKey = 'tabs';
  static const String _startKey = 'start';
  static const String _keepDockExpandedKey = 'keepDockExpanded';
  static const String _styleKey = 'style';
  static const String _glassTintKey = 'glassTint';
  static const String _glassQualityKey = 'glassQuality';
  static const String _glassBlurKey = 'glassBlur';
  static const String _glassVisibilityKey = 'glassVisibility';
  static const double defaultGlassTint = 0.82;
  static const GlassQuality defaultGlassQuality = GlassQuality.premium;

  /// The dock is a fixed-width capsule that fits five tabs; below three it
  /// looks empty and above five the labels start colliding.
  ///
  /// The cap is five: the reference dock holds Beranda, My List, Explore,
  /// Downloads, Profil with no centre button in the liquid style — the mode
  /// switcher lives in the separate hamburger menu there (in the dock style
  /// it keeps its centre button between the tabs, so that style still draws
  /// one more icon than there are tabs).
  static const int minTabs = 3;
  static const int maxTabs = 5;

  /// What the dock shipped with, and what a corrupt or empty value falls back
  /// to. Explore is the Search tab under its browsing name: it opens the
  /// existing SearchScreen. Sources is not here — it moved to the secondary
  /// (hamburger) menu, where it stays reachable in every mode. Music is a
  /// main-navigation tab beside the content modes (EA2): the Audio/Musik
  /// dashboard is a top-level destination, not hidden inside Echo sources.
  /// Downloads gave up its default slot for Music and stays reachable from
  /// the hamburger menu, the Home header and this tab picker. Schedule
  /// lives on the Home card row, and the mode switcher is not a [DockTab].
  static const List<DockTab> defaultTabs = [
    DockTab.home,
    DockTab.myList,
    DockTab.music,
    DockTab.search,
    DockTab.profile,
  ];

  /// The pre-EA2 default dock. A stored list exactly equal to it was
  /// never a user choice, so it upgrades to [defaultTabs] instead of
  /// stranding Music off the dock forever.
  static const List<String> _preMusicDefaultNames = [
    'home',
    'myList',
    'search',
    'downloads',
    'profile',
  ];

  /// Opens the box. Call once during app bootstrap before constructing.
  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  /// The user's dock, or [defaultTabs].
  ///
  /// Everything stored is re-validated on the way out rather than trusted: a
  /// value written by an older build can name a tab that no longer exists, and
  /// a half-written list could otherwise leave the app with a dock it can't
  /// navigate out of.
  List<DockTab> get tabs {
    final raw = _getOrNull(_tabsKey);
    if (raw is! List || raw.isEmpty) return defaultTabs;
    final rawNames = raw.whereType<String>().toList();
    if (rawNames.length == _preMusicDefaultNames.length &&
        rawNames.join(',') == _preMusicDefaultNames.join(',')) {
      return defaultTabs;
    }
    // Subset surface: stored names in stored order, stale names
    // dropped, duplicates first-wins, and a tab the user never
    // named does NOT auto-join the dock (omit). Pinned/cap/minimum
    // stay in _sanitize, exactly as before.
    final out = reconcileOrder(
      DockTab.values,
      raw.whereType<String>().toList(),
      (t) => t.name,
      newItems: NewItemPlacement.omit,
    );
    return _sanitize(out);
  }

  /// Re-notify after the box was written externally (LAN transfer
  /// settings commit), so the dock rebuilds with the new values.
  void refreshFromBox() => notifyListeners();

  Future<void> setTabs(List<DockTab> tabs) async {
    final clean = _sanitize(tabs);
    if (await _putOrFalse(_tabsKey, [for (final t in clean) t.name])) {
      notifyListeners();
    }
  }

  /// The tab the app lands on at launch.
  ///
  /// Validated against [tabs] on the way out rather than on the way in: a tab
  /// the user later hides would otherwise open a page the dock has no way back
  /// to. Falls back to the leftmost tab, which is where the app used to always
  /// start.
  DockTab get startTab {
    final shown = tabs;
    final saved = DockTab.values
        .where((t) => t.name == _getOrNull(_startKey))
        .firstOrNull;
    return saved != null && shown.contains(saved) ? saved : shown.first;
  }

  Future<void> setStartTab(DockTab tab) async {
    if (await _putOrFalse(_startKey, tab.name)) notifyListeners();
  }

  /// Whether the phone dock keeps its labels visible while scrolling.
  /// Fail-closed: only an explicit stored true counts. A foreign-typed,
  /// closed, or mistyped box reads false and is never written. The
  /// owner default-ON label policy (vc23956) is applied as a bootstrap
  /// seed ([seedDockLabelsDefaultOn] from the injector), not by making
  /// an unreadable box read true.
  bool get keepDockExpanded => _getOrNull(_keepDockExpandedKey) == true;

  /// Seeds labels-ON once at bootstrap when the user has never chosen:
  /// key absent in a readable box writes true; an explicit false, a
  /// mistyped value, and a foreign-typed/closed box are all left
  /// untouched (zero-write fail-closed).
  Future<void> seedDockLabelsDefaultOn() async {
    if (_getOrNull(_keepDockExpandedKey) != null) return;
    await _putOrFalse(_keepDockExpandedKey, true);
  }

  Future<void> setKeepDockExpanded(bool value) async {
    if (await _putOrFalse(_keepDockExpandedKey, value)) notifyListeners();
  }

  NavBarStyle get style =>
      NavBarStyle.values
          .where((value) => value.name == _getOrNull(_styleKey))
          .firstOrNull ??
      NavBarStyle.liquid;

  Future<void> setStyle(NavBarStyle value) async {
    if (await _putOrFalse(_styleKey, value.name)) notifyListeners();
  }

  /// White-to-black tint position for the phone's liquid tab bar and mode
  /// button. This remains local to the device.
  double get glassTint {
    final value = _getOrNull(_glassTintKey);
    return value is num
        ? value.toDouble().clamp(0.0, 1.0).toDouble()
        : defaultGlassTint;
  }

  Future<void> setGlassTint(double value) async {
    if (await _putOrFalse(_glassTintKey, value.clamp(0.0, 1.0).toDouble())) {
      notifyListeners();
    }
  }

  GlassQuality get glassQuality =>
      _getOrNull(_glassQualityKey) == GlassQuality.standard.name
      ? GlassQuality.standard
      : defaultGlassQuality;

  Future<void> setGlassQuality(GlassQuality value) async {
    if (await _putOrFalse(
      _glassQualityKey,
      value == GlassQuality.standard ? value.name : defaultGlassQuality.name,
    )) {
      notifyListeners();
    }
  }

  bool get glassBlurEnabled => _getOrNull(_glassBlurKey) != false;

  Future<void> setGlassBlurEnabled(bool value) async {
    if (await _putOrFalse(_glassBlurKey, value)) notifyListeners();
  }

  /// Local-only background strength for the liquid navbar; zero preserves its appearance.
  double get glassVisibility {
    final value = _getOrNull(_glassVisibilityKey);
    return value is num && value.isFinite
        ? value.toDouble().clamp(0.0, 1.0).toDouble()
        : 0;
  }

  Future<void> setGlassVisibility(double value) async {
    if (await _putOrFalse(
      _glassVisibilityKey,
      value.isFinite ? value.clamp(0.0, 1.0).toDouble() : 0.0,
    )) {
      notifyListeners();
    }
  }

  Future<void> reset() async {
    var changed = await _deleteOrFalse(_tabsKey);
    changed = await _deleteOrFalse(_startKey) || changed;
    changed = await _deleteOrFalse(_keepDockExpandedKey) || changed;
    changed = await _deleteOrFalse(_styleKey) || changed;
    changed = await _deleteOrFalse(_glassTintKey) || changed;
    changed = await _deleteOrFalse(_glassQualityKey) || changed;
    changed = await _deleteOrFalse(_glassBlurKey) || changed;
    changed = await _deleteOrFalse(_glassVisibilityKey) || changed;
    if (changed) notifyListeners();
  }

  bool get isDefault =>
      listEquals(tabs, defaultTabs) &&
      startTab == defaultTabs.first &&
      !keepDockExpanded &&
      style == NavBarStyle.liquid &&
      glassTint == defaultGlassTint &&
      glassQuality == defaultGlassQuality &&
      glassBlurEnabled &&
      glassVisibility == 0;

  /// The validation the getter and setter both apply, exposed so the
  /// invariants can be tested without opening a Hive box.
  @visibleForTesting
  static List<DockTab> sanitizeForTest(List<DockTab> tabs) => _sanitize(tabs);

  /// Forces every invariant the dock depends on: the pinned tab is present,
  /// no duplicates, and the count is inside [minTabs]..[maxTabs]. Anything
  /// that can't be satisfied falls back to [defaultTabs] rather than leaving a
  /// dock the user can't recover from.
  static List<DockTab> _sanitize(List<DockTab> tabs) {
    final out = dedupeBy(tabs, (t) => t);
    for (final pinned in DockTab.values.where((t) => t.isPinned)) {
      if (!out.contains(pinned)) out.add(pinned);
    }
    if (out.length > maxTabs) {
      // Drop from the end, but never the pinned tab.
      while (out.length > maxTabs) {
        final victim = out.lastWhere(
          (t) => !t.isPinned,
          orElse: () => out.last,
        );
        out.remove(victim);
      }
    }
    if (out.length < minTabs) return defaultTabs;
    return List.unmodifiable(out);
  }

  // A foreign-typed box (another store opened nav_prefs as
  // Box<int>/Box<bool>/...) must fail closed to the defaults
  // instead of throwing on Hive.box: only the
  // dynamic/Object?/Object shapes this store writes are read,
  // written, or deleted, anything else is left untouched
  // (zero-write, and setters do not notify).
  Object? _getOrNull(String key) {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final get in <Object? Function(String)>[
      (k) => Hive.box<dynamic>(boxName).get(k),
      (k) => Hive.box<Object?>(boxName).get(k),
      (k) => Hive.box<Object>(boxName).get(k),
    ]) {
      try {
        return get(key);
      } catch (_) {}
    }
    return null;
  }

  Future<bool> _putOrFalse(String key, Object? value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final put in <Future<void> Function(String, Object?)>[
      (k, v) => Hive.box<dynamic>(boxName).put(k, v),
      (k, v) => Hive.box<Object?>(boxName).put(k, v),
      (k, v) => Hive.box<Object>(boxName).put(k, v as Object),
    ]) {
      try {
        await put(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }

  Future<bool> _deleteOrFalse(String key) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final delete in <Future<void> Function(String)>[
      (k) => Hive.box<dynamic>(boxName).delete(k),
      (k) => Hive.box<Object?>(boxName).delete(k),
      (k) => Hive.box<Object>(boxName).delete(k),
    ]) {
      try {
        await delete(key);
        return true;
      } catch (_) {}
    }
    return false;
  }
}
