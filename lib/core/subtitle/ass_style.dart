/// Local, fail-closed parser for the style layer of an ASS/SSA subtitle
/// file (`[Script Info]` + `[V4+ Styles]` / `[V4 Styles]`).
///
/// This is the "gaya ASS" half of the subtitle work: the file's own styles
/// (font, size, colours, outline, shadow, alignment, margins) expressed as
/// plain Dart values the player can map onto either renderer, instead of
/// guessing. It never touches the network and never throws on hostile
/// input: oversized files, unknown sections and malformed lines simply
/// yield fewer (or no) styles.
///
/// ASS gotchas honoured here, because getting them wrong is silent:
/// * Colours are `&HAABBGGRR` — blue and red are swapped versus CSS, and
///   the alpha byte is inverted (`00` = fully opaque, `FF` = transparent).
/// * Field order comes from the section's own `Format:` line, never from
///   an assumed layout; a file may reorder or omit fields.
/// * `ScaledBorderAndShadow` decides whether outline/shadow widths scale
///   with the video height relative to `PlayResY`. libass defaults it to
///   yes when the key is absent, so absence means scaling here too.
/// * Alignment is the numpad layout 1–9 (1 = bottom-left, 5 = centre,
///   9 = top-right); anything outside that range falls back to 2
///   (bottom-centre, the ASS default).
library;

/// One named style from an ASS file, already converted to renderer-neutral
/// values. Colours are ARGB ints (`0xAARRGGBB`, alpha already un-inverted).
class AssStyle {
  const AssStyle({
    required this.name,
    required this.fontName,
    required this.fontSize,
    required this.primaryArgb,
    required this.secondaryArgb,
    required this.outlineArgb,
    required this.backArgb,
    required this.bold,
    required this.italic,
    required this.underline,
    required this.strikeOut,
    required this.scaleXPercent,
    required this.scaleYPercent,
    required this.spacing,
    required this.angleDegrees,
    required this.borderStyle,
    required this.outlineWidth,
    required this.shadowDepth,
    required this.alignment,
    required this.marginLeft,
    required this.marginRight,
    required this.marginVertical,
  });

  final String name;
  final String fontName;

  /// Font size in ASS script units (relative to [AssScript.playResY]).
  final double fontSize;
  final int primaryArgb;
  final int secondaryArgb;
  final int outlineArgb;
  final int backArgb;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikeOut;
  final double scaleXPercent;
  final double scaleYPercent;
  final double spacing;
  final double angleDegrees;

  /// 1 = outline + shadow, 3 = opaque box behind the text.
  final int borderStyle;
  final double outlineWidth;
  final double shadowDepth;

  /// Numpad alignment 1–9.
  final int alignment;
  final int marginLeft;
  final int marginRight;
  final int marginVertical;

  /// Horizontal anchor: -1 left, 0 centre, 1 right.
  int get anchorX => switch (alignment) {
    1 || 4 || 7 => -1,
    3 || 6 || 9 => 1,
    _ => 0,
  };

  /// Vertical anchor: -1 top, 0 middle, 1 bottom.
  int get anchorY => switch (alignment) {
    7 || 8 || 9 => -1,
    4 || 5 || 6 => 0,
    _ => 1,
  };

  bool get opaqueBox => borderStyle == 3;
}

/// The parsed style layer of one ASS file.
class AssScript {
  const AssScript({
    required this.playResX,
    required this.playResY,
    required this.scaledBorderAndShadow,
    required this.styles,
  });

  /// Script resolution the style numbers were authored against.
  /// Defaults follow libass when the keys are absent (384×288).
  final int playResX;
  final int playResY;
  final bool scaledBorderAndShadow;

  /// Styles by exact name; the first definition of a name wins, matching
  /// libass, so a later duplicate cannot silently restyle earlier cues.
  final Map<String, AssStyle> styles;

  static const empty = AssScript(
    playResX: 384,
    playResY: 288,
    scaledBorderAndShadow: true,
    styles: {},
  );

  bool get isEmpty => styles.isEmpty;

  /// Resolve the style a Dialogue event names, falling back to `Default`
  /// and then to the first defined style. Null when the file has none.
  AssStyle? resolve(String? styleName) {
    if (styles.isEmpty) return null;
    final named = styleName?.trim();
    if (named != null && named.isNotEmpty) {
      final hit = styles[named];
      if (hit != null) return hit;
    }
    return styles['Default'] ?? styles.values.first;
  }

  /// Outline/shadow widths for a video of [videoHeight] pixels.
  ///
  /// With `ScaledBorderAndShadow: yes` (or absent) the widths scale by
  /// `videoHeight / playResY`, so a border authored for 288p does not
  /// vanish on a 1080p encode. With `no` they are used verbatim.
  ({double outline, double shadow}) borderFor(
    AssStyle style, {
    required double videoHeight,
  }) {
    if (!scaledBorderAndShadow || videoHeight <= 0 || playResY <= 0) {
      return (outline: style.outlineWidth, shadow: style.shadowDepth);
    }
    final factor = videoHeight / playResY;
    return (
      outline: style.outlineWidth * factor,
      shadow: style.shadowDepth * factor,
    );
  }

  /// Font size as a fraction of the video height. ASS `Fontsize` is
  /// authored against [playResY]; libass renders it as the font's
  /// ascent+descent, not the em, so callers that measure text themselves
  /// should expect the glyphs to come out somewhat smaller than this.
  double fontSizeFraction(AssStyle style) =>
      playResY <= 0 ? 0 : (style.fontSize / playResY).clamp(0.0, 1.0);
}

const int _maxInputChars = 2 * 1024 * 1024;
const int _maxStyles = 64;

/// Parse the style layer of [content]. Fail-closed: empty, oversized or
/// non-ASS input returns [AssScript.empty]; malformed lines are skipped.
AssScript parseAssStyles(String content) {
  if (content.trim().isEmpty || content.length > _maxInputChars) {
    return AssScript.empty;
  }
  var playResX = 384;
  var playResY = 288;
  var scaled = true;
  final styles = <String, AssStyle>{};
  var section = '';
  List<String>? format;

  for (final rawLine in content.split('\n')) {
    final line = rawLine.replaceFirst('\uFEFF', '').trim();
    if (line.isEmpty || line.startsWith(';')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim().toLowerCase();
      format = null;
      continue;
    }
    final colon = line.indexOf(':');
    if (colon <= 0) continue;
    final key = line.substring(0, colon).trim().toLowerCase();
    final value = line.substring(colon + 1).trim();

    if (section == 'script info') {
      switch (key) {
        case 'playresx':
          playResX = _clampInt(value, 16, 16384) ?? playResX;
        case 'playresy':
          playResY = _clampInt(value, 16, 16384) ?? playResY;
        case 'scaledborderandshadow':
          scaled = value.toLowerCase() != 'no';
      }
      continue;
    }
    if (section != 'v4+ styles' && section != 'v4 styles') continue;
    if (key == 'format') {
      format = [
        for (final f in value.split(',')) f.trim().toLowerCase(),
      ];
      continue;
    }
    if (key != 'style' || format == null || styles.length >= _maxStyles) {
      continue;
    }
    final style = _parseStyle(value, format, legacy: section == 'v4 styles');
    if (style != null) styles.putIfAbsent(style.name, () => style);
  }

  if (styles.isEmpty) return AssScript.empty;
  return AssScript(
    playResX: playResX,
    playResY: playResY,
    scaledBorderAndShadow: scaled,
    styles: Map.unmodifiable(styles),
  );
}

AssStyle? _parseStyle(String value, List<String> format,
    {required bool legacy}) {
  // Font names may contain commas in the wild; ASS itself splits naively,
  // so a short row is malformed and skipped rather than guessed at.
  final fields = value.split(',');
  if (fields.length < format.length) return null;
  String field(String name) {
    var i = format.indexOf(name);
    if (i < 0 && name.endsWith('colour')) {
      i = format.indexOf(name.replaceAll('colour', 'color'));
    }
    return i < 0 || i >= fields.length ? '' : fields[i].trim();
  }

  final name = field('name');
  if (name.isEmpty || name.length > 128) return null;
  final fontName = field('fontname');
  return AssStyle(
    name: name,
    fontName: fontName.length > 128 ? fontName.substring(0, 128) : fontName,
    fontSize: _clampDouble(field('fontsize'), 1, 512) ?? 18,
    primaryArgb: assColorToArgb(field('primarycolour')) ?? 0xFFFFFFFF,
    secondaryArgb: assColorToArgb(field('secondarycolour')) ?? 0xFF0000FF,
    outlineArgb: assColorToArgb(field('outlinecolour')) ?? 0xFF000000,
    backArgb: assColorToArgb(field('backcolour')) ?? 0xFF000000,
    bold: _assBool(field('bold')),
    italic: _assBool(field('italic')),
    underline: _assBool(field('underline')),
    strikeOut: _assBool(field('strikeout')),
    scaleXPercent: _clampDouble(field('scalex'), 1, 1000) ?? 100,
    scaleYPercent: _clampDouble(field('scaley'), 1, 1000) ?? 100,
    spacing: _clampDouble(field('spacing'), -100, 100) ?? 0,
    angleDegrees: _clampDouble(field('angle'), -360, 360) ?? 0,
    borderStyle: _clampInt(field('borderstyle'), 1, 4) ?? 1,
    outlineWidth: _clampDouble(field('outline'), 0, 64) ?? 0,
    shadowDepth: _clampDouble(field('shadow'), 0, 64) ?? 0,
    alignment: _alignment(field('alignment'), legacy: legacy),
    marginLeft: _clampInt(field('marginl'), 0, 4096) ?? 0,
    marginRight: _clampInt(field('marginr'), 0, 4096) ?? 0,
    marginVertical: _clampInt(field('marginv'), 0, 4096) ?? 0,
  );
}

/// Convert an ASS colour (`&HAABBGGRR`, `&HBBGGRR`, or a bare decimal in
/// old SSA files) to an ARGB int. Alpha is inverted in ASS: `00` opaque.
/// Returns null for anything unparseable instead of inventing a colour.
int? assColorToArgb(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  int? value;
  if (s.toLowerCase().startsWith('&h')) {
    s = s.substring(2).replaceAll('&', '');
    if (s.isEmpty || s.length > 8) return null;
    value = int.tryParse(s, radix: 16);
  } else {
    value = int.tryParse(s);
    if (value != null && (value < 0 || value > 0xFFFFFFFF)) return null;
  }
  if (value == null) return null;
  final a = (value >> 24) & 0xFF;
  final b = (value >> 16) & 0xFF;
  final g = (value >> 8) & 0xFF;
  final r = value & 0xFF;
  return ((0xFF - a) << 24) | (r << 16) | (g << 8) | b;
}

bool _assBool(String raw) {
  final v = int.tryParse(raw.trim());
  return v != null && v != 0;
}

int _alignment(String raw, {required bool legacy}) {
  final v = int.tryParse(raw.trim());
  if (v == null) return 2;
  if (!legacy) return (v >= 1 && v <= 9) ? v : 2;
  // Legacy SSA ([V4 Styles]) numbers alignments differently:
  // 1-3 bottom, 5-7 top, 9-11 middle (left/centre/right within each).
  return switch (v) {
    1 || 2 || 3 => v,
    5 || 6 || 7 => v + 2,
    9 || 10 || 11 => v - 5,
    _ => 2,
  };
}

int? _clampInt(String raw, int lo, int hi) {
  final v = int.tryParse(raw.trim());
  return v?.clamp(lo, hi);
}

double? _clampDouble(String raw, double lo, double hi) {
  final v = double.tryParse(raw.trim());
  if (v == null || !v.isFinite) return null;
  return v.clamp(lo, hi);
}
