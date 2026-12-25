import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../playback/playback_prefs.dart';
import '../privacy/incognito_mode.dart';
import '../theme/app_colors.dart';
import '../ui/animation_prefs.dart';

/// One editable accessibility draft (UX18).
///
/// The settings screen edits a draft only. Nothing in this class
/// writes anywhere: the live preview renders from the draft, and a
/// draft reaches the real seams (this store for font scale and
/// contrast, [AnimationPrefs] for motion, [PlaybackPrefs] for the
/// subtitle scale) only through [AccessibilityPrefs.applyPersisted]
/// or [AccessibilityPrefs.applySession] after the user confirms.
/// Cancelling therefore leaves zero persistent change by
/// construction, not by undo.
class AccessibilityDraft {
  const AccessibilityDraft({
    required this.fontScale,
    required this.highContrast,
    required this.reduceMotion,
    required this.subtitleScale,
  });

  /// App text multiplier on top of the system text scaler.
  final double fontScale;

  /// Stronger secondary/tertiary text and hairlines, plus
  /// `MediaQuery.highContrast` for widgets that read it.
  final bool highContrast;

  /// True means list entrances off and
  /// `MediaQuery.disableAnimations` on. Stored through the existing
  /// [AnimationPrefs.listAnimations] seam, inverted — there is no
  /// second motion store to drift from the Appearance toggle.
  final bool reduceMotion;

  /// The existing [PlaybackPrefs.subtitleScale]; the full subtitle
  /// style (font/colour/outline) stays in the player sheet.
  final double subtitleScale;

  static const double minFontScale = 0.85;
  static const double maxFontScale = 1.5;
  static const double minSubtitleScale = 0.8;
  static const double maxSubtitleScale = 1.6;

  AccessibilityDraft normalized() => AccessibilityDraft(
    fontScale: finiteScaleOrDefault(
      fontScale,
      minFontScale,
      maxFontScale,
    ),
    highContrast: highContrast,
    reduceMotion: reduceMotion,
    subtitleScale: finiteScaleOrDefault(
      subtitleScale,
      minSubtitleScale,
      maxSubtitleScale,
    ),
  );

  /// A non-finite scale (NaN/Infinity from a corrupt box, a
  /// restore, or a caller) fails closed to the default 1.0:
  /// `double.nan.clamp(min, max)` returns max in Dart, which
  /// would silently pin the largest text instead of resetting.
  /// Finite values keep the exact existing clamp.
  static double finiteScaleOrDefault(
    double value,
    double min,
    double max,
  ) => value.isFinite ? value.clamp(min, max) : 1.0;

  AccessibilityDraft copyWith({
    double? fontScale,
    bool? highContrast,
    bool? reduceMotion,
    double? subtitleScale,
  }) => AccessibilityDraft(
    fontScale: fontScale ?? this.fontScale,
    highContrast: highContrast ?? this.highContrast,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    subtitleScale: subtitleScale ?? this.subtitleScale,
  ).normalized();

  @override
  bool operator ==(Object other) =>
      other is AccessibilityDraft &&
      other.fontScale == fontScale &&
      other.highContrast == highContrast &&
      other.reduceMotion == reduceMotion &&
      other.subtitleScale == subtitleScale;

  @override
  int get hashCode =>
      Object.hash(fontScale, highContrast, reduceMotion, subtitleScale);
}

/// Why the accessibility centre is locked, in check order.
///
/// Incognito is deliberately not a block: it applies for the
/// session only and persists nothing (see
/// [AccessibilityPrefs.applySession]).
enum AccessibilityBlock {
  /// Profile identity has not loaded for the current user.
  identityNotLoaded,

}

AccessibilityBlock? accessibilityBlock({required bool identityLoaded}) {
  if (!identityLoaded) return AccessibilityBlock.identityNotLoaded;
  return null;
}

/// Persisted font-scale / high-contrast values plus the incognito
/// session override, in the same static shape as [AnimationPrefs]
/// and `AppFontPrefs` (read per frame for free, Hive only at init
/// and on a confirmed apply).
abstract final class AccessibilityPrefs {
  static const String boxName = 'accessibility_prefs';
  static const String _fontScaleKey = 'fontScale';
  static const String _highContrastKey = 'highContrast';

  static double _fontScale = 1.0;
  static bool _highContrast = false;

  /// Incognito apply: effective for this process only. Never
  /// written to Hive, [AnimationPrefs] or [PlaybackPrefs] storage;
  /// the motion/subtitle session seams are memory-only statics.
  static AccessibilityDraft? _session;

  /// Bumped on every effective change so the app root rebuilds
  /// (text scaler, contrast colours, disableAnimations).
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static double get fontScale => _session?.fontScale ?? _fontScale;
  static bool get highContrast => _session?.highContrast ?? _highContrast;
  static bool get reduceMotion => !AnimationPrefs.listAnimations;
  static bool get hasSessionOverride => _session != null;

  /// The values a new draft starts from: what is effective now,
  /// session override included.
  static AccessibilityDraft current(PlaybackPrefs playback) =>
      AccessibilityDraft(
        fontScale: fontScale,
        highContrast: highContrast,
        reduceMotion: reduceMotion,
        subtitleScale: playback.subtitleScale,
      ).normalized();

  static Future<WhitelistedBox?> _open() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
    return WhitelistedBox.openOrNull(boxName);
  }

  static bool _incognitoListenerAttached = false;

  static Future<void> init() async {
    // A session override ends with incognito: turning incognito
    // off reverts to the persisted values instead of silently
    // keeping session values that were never saved.
    if (!_incognitoListenerAttached) {
      _incognitoListenerAttached = true;
      IncognitoMode.notifier.addListener(() {
        if (!IncognitoMode.on && _session != null) {
          _clearSessionSeams();
          AppColors.highContrast = _highContrast;
          revision.value++;
        }
      });
    }
    final box = await _open();
    final storedScale = box?.get(_fontScaleKey);
    _fontScale = AccessibilityDraft.finiteScaleOrDefault(
      storedScale is num ? storedScale.toDouble() : 1.0,
      AccessibilityDraft.minFontScale,
      AccessibilityDraft.maxFontScale,
    );
    _highContrast = box?.get(_highContrastKey) == true;
    AppColors.highContrast = _highContrast;
  }

  /// Confirmed apply outside incognito: persist every seam.
  /// Callers must re-check [accessibilityBlock] at write time.
  static Future<void> applyPersisted(
    AccessibilityDraft draft,
    PlaybackPrefs playback,
  ) async {
    final value = draft.normalized();
    _clearSessionSeams();
    final box = await _open();
    await box?.put(_fontScaleKey, value.fontScale);
    await box?.put(_highContrastKey, value.highContrast);
    _fontScale = value.fontScale;
    _highContrast = value.highContrast;
    AppColors.highContrast = value.highContrast;
    await AnimationPrefs.setListAnimations(!value.reduceMotion);
    await playback.setSubtitleScale(value.subtitleScale);
    revision.value++;
  }

  /// Confirmed apply inside incognito: effective immediately,
  /// persisted nowhere. A later persisted apply (or an explicit
  /// subtitle-style / list-animation change in its own surface)
  /// replaces the session values seam by seam.
  static void applySession(AccessibilityDraft draft) {
    final value = draft.normalized();
    _session = value;
    AnimationPrefs.sessionReduceMotion = value.reduceMotion;
    PlaybackPrefs.sessionSubtitleScale = value.subtitleScale;
    AppColors.highContrast = value.highContrast;
    revision.value++;
  }

  static void _clearSessionSeams() {
    _session = null;
    AnimationPrefs.sessionReduceMotion = null;
    PlaybackPrefs.sessionSubtitleScale = null;
  }

  @visibleForTesting
  static void resetForTest() {
    _clearSessionSeams();
    _fontScale = 1.0;
    _highContrast = false;
    AppColors.highContrast = false;
  }
}
