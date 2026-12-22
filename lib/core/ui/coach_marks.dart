import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// One contextual coach mark: a one-time hint shown where a feature lives,
/// not in the first-run onboarding pages. [id] is stable forever — renaming
/// it would re-show the hint to everyone who already dismissed it.
class CoachMarkDef {
  const CoachMarkDef(this.id, {required this.kidsSafe});

  final String id;

  /// True only when the hint text is generic feature guidance with no title,
  /// catalogue or account content. Anything else stays hidden on a Kids
  /// profile (fail-closed).
  final bool kidsSafe;
}

/// Registry of every coach mark in the app. Add a mark here first, then wire
/// a `CoachMarkBanner` at the surface it explains.
abstract final class CoachMarkRegistry {
  static const settingsSearch = CoachMarkDef('settingsSearch', kidsSafe: true);
  static const downloadsLibrary = CoachMarkDef(
    'downloadsLibrary',
    kidsSafe: true,
  );

  static const all = <CoachMarkDef>[settingsSearch, downloadsLibrary];

  static CoachMarkDef? byId(String id) {
    for (final def in all) {
      if (def.id == id) return def;
    }
    return null;
  }
}

/// Seen-state for coach marks: once per feature per profile, with one global
/// switch to turn every hint off (Appearance > Behaviour).
///
/// Persisted in the shared `ui_prefs` Hive box like [AnimationPrefs]. While
/// incognito is on, dismissing a hint is session-only: nothing is written,
/// matching the incognito promise to stop recording.
abstract final class CoachMarks {
  static const String boxName = 'ui_prefs';
  static const String _enabledKey = 'coachMarksEnabled';
  static String _seenKey(String profileId) => 'coachSeen:$profileId';

  static bool enabled = true;
  static final Map<String, Set<String>> _seenByProfile = {};
  static final Set<String> _sessionDismissed = {};

  /// Bumped on any change so visible banners and the settings row rebuild.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<Box> _open() async =>
      Hive.isBoxOpen(boxName) ? Hive.box(boxName) : await openBoxSafely(boxName);

  static Future<void> init() async {
    final box = await _open();
    enabled = box.get(_enabledKey, defaultValue: true) as bool;
    _seenByProfile.clear();
    for (final key in box.keys) {
      if (key is String && key.startsWith('coachSeen:')) {
        final raw = box.get(key);
        if (raw is List) {
          _seenByProfile[key.substring('coachSeen:'.length)] = {
            for (final v in raw)
              if (v is String) v,
          };
        }
      }
    }
  }

  /// Fail-closed: unknown ids, an empty profile id, a disabled switch, an
  /// already-seen mark, or a non-kids-safe mark on a Kids profile all hide.
  static bool shouldShow(
    CoachMarkDef def, {
    required String profileId,
    required bool isKids,
  }) {
    if (!enabled || profileId.isEmpty) return false;
    if (CoachMarkRegistry.byId(def.id) == null) return false;
    if (isKids && !def.kidsSafe) return false;
    if (_sessionDismissed.contains('${def.id}:$profileId')) return false;
    return !(_seenByProfile[profileId]?.contains(def.id) ?? false);
  }

  static Future<void> dismiss(
    CoachMarkDef def, {
    required String profileId,
    required bool incognito,
  }) async {
    if (profileId.isEmpty) return;
    _sessionDismissed.add('${def.id}:$profileId');
    revision.value++;
    if (incognito) return; // session-only: record nothing
    final seen = _seenByProfile.putIfAbsent(profileId, () => <String>{});
    if (!seen.add(def.id)) return;
    await (await _open()).put(_seenKey(profileId), seen.toList());
  }

  static Future<void> setEnabled(bool value) async {
    enabled = value;
    revision.value++;
    await (await _open()).put(_enabledKey, value);
  }

  /// AY16: a deleted profile's seen-state dies with it — the
  /// persisted `coachSeen:<id>` key (also covered by the orphan
  /// sweep registry) and the in-memory caches, so a recycled
  /// profile id never inherits dismissed hints.
  static Future<void> forgetProfile(String profileId) async {
    if (profileId.isEmpty) return;
    _seenByProfile.remove(profileId);
    _sessionDismissed.removeWhere((e) => e.endsWith(':$profileId'));
    revision.value++;
    if (Hive.isBoxOpen(boxName)) {
      await (await _open()).delete(_seenKey(profileId));
    }
  }

  @visibleForTesting
  static void debugResetForTest() {
    enabled = true;
    _seenByProfile.clear();
    _sessionDismissed.clear();
    revision.value++;
  }
}
