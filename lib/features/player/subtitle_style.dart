import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/playback/playback_prefs.dart';

/// Subtitle outline-style presets for the Subtitle-style picker.
/// `(id, label)` — `id` is what's stored in [PlaybackPrefs.subtitleOutlineType].
const List<(String, String)> kSubtitleOutlineTypes = [
  ('none', 'None'),
  ('soft', 'Soft shadow'),
  ('outline', 'Outline'),
  ('bold', 'Bold outline'),
  ('shadow', 'Drop shadow'),
  ('glow', 'Glow'),
];

/// A ring of zero-blur shadows around a circle of [radius] — a cheap way to
/// draw a real text stroke in pure Flutter (no custom painter). Sample density
/// scales with radius so thick outlines stay smooth.
List<Shadow> _stroke(Color color, double radius) {
  if (radius <= 0) return const [];
  final n = math.max(12, (radius * 8).round());
  return [
    for (var i = 0; i < n; i++)
      Shadow(
        color: color,
        blurRadius: 0,
        offset: Offset(
          math.cos(2 * math.pi * i / n) * radius,
          math.sin(2 * math.pi * i / n) * radius,
        ),
      ),
  ];
}

/// The shadow list implementing a named outline preset.
List<Shadow> buildSubtitleShadows(String type, double width, Color outline) {
  switch (type) {
    case 'none':
      return const [];
    case 'outline':
      return _stroke(outline, width);
    case 'bold':
      return _stroke(outline, width * 1.8);
    case 'shadow':
      return [
        ..._stroke(outline, width * 0.6),
        Shadow(
          color: const Color(0xB3000000),
          offset: Offset(width, width),
          blurRadius: 2,
        ),
      ];
    case 'glow':
      return [
        ..._stroke(outline.withValues(alpha: 0.55), width * 0.5),
        Shadow(color: outline, blurRadius: 8 + width * 2),
      ];
    case 'soft':
    default:
      // Reproduces the legacy soft-shadow look (a soft dark halo) so the
      // default appearance is unchanged for existing users.
      return [
        Shadow(color: outline.withValues(alpha: 0.8), blurRadius: 4 + width),
      ];
  }
}

/// The same presets, expressed as libass numbers: border thickness, blur and
/// shadow offset (all in libass units, sent as mpv's `sub-border-size`,
/// `sub-blur` and `sub-shadow-offset`).
///
/// libass has no "glow" of its own — a glow IS a coloured border with the blur
/// turned up. Kept beside [buildSubtitleShadows] on purpose: these two are the
/// same six presets drawn by two different renderers, and they drifted once
/// already. mpv used to be sent one hardcoded border size, so every preset
/// looked identical there while the preview promised otherwise.
({double border, double blur, double shadow}) libassOutline(
  String type,
  double width,
) => switch (type) {
  'none' => (border: 0, blur: 0, shadow: 0),
  'outline' => (border: width, blur: 0, shadow: 0),
  'bold' => (border: width * 1.8, blur: 0, shadow: 0),
  'shadow' => (border: width * 0.6, blur: 0, shadow: width),
  'glow' => (border: width * 0.8, blur: 6 + width * 2, shadow: 0),
  // 'soft' and anything unknown: the legacy soft halo.
  _ => (border: width * 0.5, blur: 3 + width, shadow: 0),
};

/// Parse a `#RRGGBB`/`#RRGGBBAA` hex into a [Color], scaling alpha by [opacity].
Color parseSubtitleHex(String hex, {double opacity = 1.0}) {
  var h = hex.replaceFirst('#', '').toUpperCase();
  if (h.length == 6) h = '${h}FF';
  if (h.length != 8) return const Color(0xFFFFFFFF);
  final r = int.tryParse(h.substring(0, 2), radix: 16) ?? 255;
  final g = int.tryParse(h.substring(2, 4), radix: 16) ?? 255;
  final b = int.tryParse(h.substring(4, 6), radix: 16) ?? 255;
  final a = int.tryParse(h.substring(6, 8), radix: 16) ?? 255;
  final alpha = (a * opacity.clamp(0.0, 1.0)).round().clamp(0, 255);
  return Color.fromARGB(alpha, r, g, b);
}

/// The single place the subtitle [TextStyle] is built — used by BOTH the
/// media_kit overlay ([SubtitleViewConfiguration]) and the live preview, so
/// what you see in the preview is exactly what renders on the video.
TextStyle buildSubtitleTextStyle(PlaybackPrefs p, {required double fontSize}) {
  return TextStyle(
    height: 1.4,
    fontSize: fontSize,
    fontFamily: p.subtitleFont.isEmpty ? null : p.subtitleFont,
    fontWeight: FontWeight.w600,
    color: parseSubtitleHex(p.subtitleColorHex, opacity: p.subtitleTextOpacity),
    backgroundColor: Color.fromRGBO(
      0,
      0,
      0,
      p.subtitleBgOpacity.clamp(0.0, 1.0),
    ),
    shadows: buildSubtitleShadows(
      p.subtitleOutlineType,
      p.subtitleOutlineWidth,
      parseSubtitleHex(p.subtitleOutlineColorHex),
    ),
  );
}

/// Vertical alignment for a stored subtitle position (0 = top, 100 =
/// bottom). ONE mapping shared by the real overlay ([PositionedSubtitle])
/// and the style-sheet preview, so dragging the position slider moves the
/// preview sample exactly where the subtitle will sit on the video (UX13;
/// the preview used to stay centred whatever the slider said).
Alignment subtitlePositionAlignment(int position) =>
    Alignment(0, position.clamp(0, 100) / 50 - 1);

/// Fail-closed write gate for the subtitle-style sheet (UX13). Style prefs
/// are global (not per profile) and picking a font can download/write files,
/// so a Kids profile, incognito session, or not-yet-loaded identity must
/// never persist a change — the sheet still shows the current style in the
/// preview, it just cannot write. Read fresh before every mutation.
bool subtitleStyleWriteAllowed({
  required bool identityLoaded,
  required bool isKidsProfile,
  required bool incognito,
}) => identityLoaded && !isKidsProfile && !incognito;

/// Live preview frame for Pengaturan Gaya Subtitle (Player > Subtitle >
/// Gaya): a fake video surface whose sample uses the SAME
/// [buildSubtitleTextStyle] and [subtitlePositionAlignment] as the real
/// overlay, so size, colour, background and position all preview truthfully
/// while the controls below scroll.
class SubtitleStylePreview extends StatelessWidget {
  const SubtitleStylePreview({
    super.key,
    required this.prefs,
    required this.sampleText,
  });

  final PlaybackPrefs prefs;
  final String sampleText;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 132,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF33405E), Color(0xFF0E121B)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Align(
          alignment: subtitlePositionAlignment(prefs.subtitlePosition),
          child: Text(
            sampleText,
            textAlign: TextAlign.center,
            style: buildSubtitleTextStyle(
              prefs,
              fontSize: 22.0 * prefs.subtitleScale,
            ),
          ),
        ),
      ),
    );
  }
}

/// Positions the complete subtitle block within the available video surface.
class PositionedSubtitle extends StatelessWidget {
  const PositionedSubtitle({
    super.key,
    required this.text,
    required this.position,
    required this.style,
  });

  final String text;
  final int position;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, constraints) {
        // Keep the existing subtitle size relative to the video surface.
        final scale = math.sqrt(
          (constraints.maxWidth * constraints.maxHeight / (1920 * 1080)).clamp(
            0.0,
            1.0,
          ),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: subtitlePositionAlignment(position),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: style,
              textScaler: TextScaler.linear(scale),
            ),
          ),
        );
      },
    ),
  );
}
