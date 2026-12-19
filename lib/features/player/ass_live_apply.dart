import 'dart:io';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/subtitle/ass_style.dart';
import 'subtitle_style.dart' show subtitleStyleWriteAllowed;

/// Live adoption of an ASS/SSA file's own style layer.
///
/// The parser ([parseAssStyles]) existed with tests but nothing in the
/// player consumed it: applying an .ass subtitle (online search or file
/// picker) loaded the track, yet the Flutter overlay and the native
/// phone player kept whatever style prefs were already saved, so the
/// file's colours/outline/position never showed unless libass happened
/// to be rendering. This maps the file's primary (`Default`) style onto
/// the shared subtitle-style prefs and lets the caller push those prefs
/// to the live renderer immediately ([applyAssStyleLive]'s `onApplied`):
/// mpv via `PlayerCubit.applySubtitleStyle`, native phone via the
/// `updateSubtitleStyle` channel. No reopen needed.
///
/// Deliberately NOT adopted: the font family. An ASS file names fonts
/// the device usually does not have; writing an unknown family into
/// prefs would break the overlay/libass matching for every later
/// subtitle. The user's chosen font stays.
///
/// Writes go through the same fail-closed gate as the style sheet
/// (UX13): Kids profile, incognito, or a not-yet-loaded identity means
/// no prefs are written and nothing is pushed live.

/// Subtitle-style prefs values derived from one ASS style.
class AssLiveStyle {
  const AssLiveStyle({
    required this.colorHex,
    required this.textOpacity,
    required this.outlineColorHex,
    required this.outlineWidth,
    required this.outlineType,
    required this.bgOpacity,
    required this.position,
    required this.scale,
  });

  /// `#RRGGBBAA` text colour (alpha kept in the hex, opacity separate).
  final String colorHex;
  final double textOpacity;

  /// `#RRGGBBAA` outline colour.
  final String outlineColorHex;

  /// Outline thickness in the prefs' 0–8 range.
  final double outlineWidth;

  /// One of the outline preset ids (`none`/`outline`/`shadow`/…).
  final String outlineType;

  /// Opaque-box background opacity 0–1 (0 when the style has no box).
  final double bgOpacity;

  /// Vertical position 0 (top) – 100 (bottom).
  final int position;

  /// Font-size multiplier around the player's default.
  final double scale;
}

String _hexRgba(int argb) {
  String two(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  final a = (argb >> 24) & 0xFF;
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  return '#${two(r)}${two(g)}${two(b)}${two(a)}';
}

double _alphaOf(int argb) => ((argb >> 24) & 0xFF) / 255.0;

/// Map [script]'s primary style to prefs values, or null when the file
/// carries no usable style. Pure and fail-closed: every number is
/// clamped into the range the prefs/renderers already accept.
AssLiveStyle? assLiveStyleFromScript(AssScript script) {
  final style = script.resolve('Default');
  if (style == null) return null;

  // Outline widths are authored in script units. Normalise through a
  // 720p reference (borderFor honours ScaledBorderAndShadow), then into
  // the prefs' 0–8 slider range: a classic 2-unit outline at PlayResY
  // 288 lands on the default width 2.0.
  final border = script.borderFor(style, videoHeight: 720);
  final outlineWidth = (border.outline / 2.5).clamp(0.0, 8.0).toDouble();

  final String outlineType;
  final double bgOpacity;
  if (style.opaqueBox) {
    // BorderStyle 3: opaque box behind the text, no outline. The prefs
    // box is black-only, so only its opacity carries over; a fully
    // transparent BackColour still means "boxed", hence the floor.
    outlineType = 'none';
    final alpha = _alphaOf(style.backArgb);
    bgOpacity = (alpha <= 0 ? 0.75 : alpha).clamp(0.0, 1.0).toDouble();
  } else if (style.outlineWidth <= 0 && style.shadowDepth > 0) {
    outlineType = 'shadow';
    bgOpacity = 0.0;
  } else if (style.outlineWidth <= 0) {
    outlineType = 'none';
    bgOpacity = 0.0;
  } else {
    outlineType = 'outline';
    bgOpacity = 0.0;
  }

  // Numpad alignment → vertical position, nudged by the authored
  // vertical margin so a raised bottom style stays raised.
  final marginFrac = script.playResY <= 0
      ? 0.0
      : (style.marginVertical / script.playResY).clamp(0.0, 0.25);
  final position = switch (style.anchorY) {
    -1 => (5 + marginFrac * 100).round(),
    0 => 50,
    _ => (95 - marginFrac * 100).round(),
  }.clamp(0, 100);

  // ASS font sizes are a fraction of script height; ~6% is the player's
  // default look, so scale relative to that and keep it sane.
  final fraction = script.fontSizeFraction(style);
  final scale = fraction <= 0
      ? 1.0
      : (fraction / 0.06).clamp(0.7, 1.6).toDouble();

  return AssLiveStyle(
    colorHex: _hexRgba(style.primaryArgb),
    // A fully transparent primary colour would make subtitles vanish;
    // the prefs floor (0.1) keeps them barely-there instead.
    textOpacity: _alphaOf(style.primaryArgb).clamp(0.1, 1.0).toDouble(),
    outlineColorHex: _hexRgba(style.outlineArgb),
    outlineWidth: outlineWidth,
    outlineType: outlineType,
    bgOpacity: bgOpacity,
    position: position,
    scale: scale,
  );
}

/// Fresh fail-closed write gate, same rule as the style sheet (UX13).
bool assStyleWriteAllowedNow() {
  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  return subtitleStyleWriteAllowed(
    identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
    isKidsProfile: profiles?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
  );
}

/// Whether [path] names an ASS/SSA subtitle file.
bool isAssSubtitlePath(String path) {
  final lower = path.toLowerCase();
  return lower.endsWith('.ass') || lower.endsWith('.ssa');
}

/// Adopt the style layer of the ASS/SSA file at [path] into [prefs] and
/// push it to the live renderer via [onApplied]. Returns true only when
/// a style was actually adopted and pushed.
///
/// Fail-closed throughout: non-ASS path, missing/oversized/unreadable
/// file, no styles, or a closed [writeAllowed] gate (checked before the
/// read AND again after it, so a profile/incognito flip mid-read cannot
/// leak a write) all return false with zero prefs written. Never
/// throws; the subtitle track itself is the caller's job and must load
/// regardless of this result.
Future<bool> applyAssStyleLive({
  required String path,
  required PlaybackPrefs prefs,
  required bool Function() writeAllowed,
  Future<void> Function()? onApplied,
}) async {
  if (!isAssSubtitlePath(path)) return false;
  if (!writeAllowed()) return false;
  final AssLiveStyle? live;
  try {
    final file = File(path);
    // The parser caps input at 2 MiB; check length first so a huge
    // file is never read into memory just to be rejected.
    if (await file.length() > 2 * 1024 * 1024) return false;
    live = assLiveStyleFromScript(parseAssStyles(await file.readAsString()));
  } catch (_) {
    return false;
  }
  if (live == null) return false;
  if (!writeAllowed()) return false;
  await prefs.setSubtitleColorHex(live.colorHex);
  await prefs.setSubtitleTextOpacity(live.textOpacity);
  await prefs.setSubtitleOutlineColorHex(live.outlineColorHex);
  await prefs.setSubtitleOutlineWidth(live.outlineWidth);
  await prefs.setSubtitleOutlineType(live.outlineType);
  await prefs.setSubtitleBgOpacity(live.bgOpacity);
  await prefs.setSubtitlePosition(live.position);
  await prefs.setSubtitleScale(live.scale);
  await onApplied?.call();
  return true;
}
