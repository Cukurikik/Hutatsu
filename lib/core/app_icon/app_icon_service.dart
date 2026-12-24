import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../platform/platform_info.dart';

/// One selectable home-screen icon.
class AppIconOption {
  const AppIconOption({
    required this.id,
    required this.label,
    required this.asset,
  });

  /// Matches the key in MainActivity.ICON_ALIASES. Persisted — never rename.
  final EntityId id;
  final String label;

  /// Preview shown in Settings (a bundled asset, not the launcher resource —
  /// mipmaps aren't reachable from Dart).
  final String asset;
}

/// Switches the launcher icon between the manifest's `<activity-alias>` entries.
///
/// Android bakes the launcher icon into the manifest at install time, so it
/// can't be swapped at runtime. The only supported approach is to declare one
/// alias per icon and enable exactly one — which is what the native side does.
///
/// Android-only. Everywhere else [supported] is false and the setting is hidden;
/// iOS has its own unrelated API and TV has no icon picker at all.
class AppIconService {
  static const _ch = MethodChannel('hutatsu/app_icon');
  static const String boxName = 'app_prefs';
  static const String _key = 'appIconId';

  /// The icon a fresh install shows — i.e. the alias that ships
  /// `android:enabled="true"`. Keep this in step with the manifest and with
  /// `MainActivity.currentIconAlias()`'s fallback — all three have to name
  /// the same icon, or the launcher shows one thing while Settings claims
  /// another.
  ///
  /// The `'default'` and `'classic'` ids still exist in the native alias map
  /// (persisted, never rename) but are no longer offered: since 9 Des 2026
  /// every alias shows the same torii artwork, so offering them would be
  /// three identical choices under different labels. Anyone who had picked
  /// one keeps the same artwork — [selectedId] falls back to [defaultId]
  /// for an id this build no longer ships.
  static const EntityId defaultId = EntityId('torii');

  /// The one mark Hutatsu ships. [defaultId] first — the picker leads with
  /// what a fresh install is actually wearing.
  static const List<AppIconOption> options = [
    AppIconOption(
      id: EntityId('torii'),
      label: 'Hutatsu',
      asset: 'assets/icon/preview_torii.png',
    ),
  ];

  /// Icon switching only exists on Android.
  ///
  /// A function rather than a plain getter so tests can reach the logic behind
  /// it — everything here is gated on this, so on a test host the whole service
  /// would otherwise be unreachable. Mirrors `StreamingPrefs.deviceRegion`.
  static bool Function() isSupported = _isSupported;
  static bool _isSupported() => PlatformInfo.system().isAndroid;

  @visibleForTesting
  static void resetSupportedForTest() => isSupported = _isSupported;

  bool get supported => isSupported();

  /// Null when the shared box is closed or was opened with a
  /// foreign type: a plain Hive.box call crashes HiveError
  /// there, and selectedId is read synchronously by Settings.
  Box<dynamic>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box(boxName);
    } on HiveError {
      return null;
    }
  }

  /// The selected icon id. Falls back to [defaultId] for anything unknown, so a
  /// build that drops an option can't leave the UI with no selection.
  EntityId get selectedId {
    final v = _boxOrNull?.get(_key);
    if (v is String && options.any((o) => o.id == v)) return EntityId(v);
    return defaultId;
  }

  /// Applies [id] and remembers it.
  ///
  /// Android usually kills the app here: disabling the component the current
  /// task was launched from tears that task down. Callers must warn first.
  /// The preference is written BEFORE the native call so the choice survives
  /// even when the process dies mid-switch.
  Future<void> select(EntityId id) async {
    if (!supported) return;
    if (!options.any((o) => o.id == id)) return;
    final box = _boxOrNull;
    if (box == null) return;
    await box.put(_key, id);
    await _ch.invokeMethod<bool>('set', {'id': id});
  }

  /// The alias actually enabled right now, straight from PackageManager.
  /// Null when it can't be read. Used to reconcile the pref with reality — a
  /// switch that was interrupted can leave the two disagreeing.
  Future<String?> nativeCurrent() async {
    if (!supported) return null;
    try {
      return await _ch.invokeMethod<String>('current');
    } catch (_) {
      return null;
    }
  }

  /// Icon ids older builds offered. Their aliases still ship (disabled,
  /// wearing the torii) so a home-screen shortcut is not orphaned, but
  /// they are no longer a choice: a pref or a live alias naming one is
  /// migrated to [defaultId] by [reconciledId] and by the native
  /// reconcile at startup (ronde R-B1). Removed with the aliases one
  /// release later.
  static const Set<String> legacyIds = {'crescent', 'default', 'classic'};

  /// [selectedId], corrected against what PackageManager actually has enabled,
  /// and the stored pref rewritten to match.
  ///
  /// The pref alone is not the truth. It can disagree with the launcher in ways
  /// the user never did anything to cause:
  ///
  ///  * a switch was interrupted — Android kills the app mid-switch by design,
  ///    and the pref is deliberately written first so the *intent* survives;
  ///  * an update changed which alias ships enabled, while the pref still names
  ///    the icon the previous build shipped.
  ///
  /// Either way Settings would show a tick next to an icon that is not on the
  /// home screen. PackageManager wins, because it is what the user can see.
  ///
  /// Returns [selectedId] unchanged when the native side can't be read, so a
  /// failure here never rewrites a good preference.
  Future<String> reconciledId() async {
    final actual = await nativeCurrent();
    // Migration (R-B1): a live legacy alias, or a pref still naming one,
    // is moved to the torii — pref rewritten and native alias set —
    // instead of merely reading back as the default while the old alias
    // stays enabled on the home screen.
    final box = _boxOrNull;
    if (legacyIds.contains(actual) || legacyIds.contains(box?.get(_key))) {
      await box?.put(_key, defaultId);
      if (supported) {
        try {
          await _ch.invokeMethod<bool>('set', {'id': defaultId});
        } catch (_) {
          // Native reconcile at next startup still forces the torii;
          // the pref already names it, so Settings stays truthful.
        }
      }
      return defaultId;
    }
    if (actual == null || !options.any((o) => o.id == actual)) {
      return selectedId;
    }
    if (box?.get(_key) != actual) await box?.put(_key, actual);
    return actual;
  }
}
