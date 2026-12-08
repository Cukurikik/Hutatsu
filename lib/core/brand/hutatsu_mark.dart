import 'dart:ui';

/// The Hutatsu mark as drawable geometry, split into the two parts the
/// splash animates independently.
///
/// Generated from `assets/brand/hutatsu-mark.svg` (logo v2, installed
/// 8 Des 2026) with the SVG's own transform baked in, so these coordinates
/// already live in a {0, 0, 512, 512} box — a painter only has to scale that
/// to its size.
///
/// Kept as path data rather than pulling in an SVG package: the artwork uses
/// only M/L/C/Z, so [parseMarkPath] is short and there is nothing an SVG
/// renderer would add. Regenerate if the artwork changes.
///
/// This replaces `ZangetsuMark` (crescent/blade/slash, M/L/Z only). The
/// contract change is deliberate: the new artwork *requires* cubic curves,
/// so `C` is now supported and the old test asserting `C` throws was
/// replaced — see `test/core/brand/hutatsu_mark_test.dart`.
class HutatsuMark {
  HutatsuMark._();

  /// The box the raw coordinates are expressed in.
  static const double side = 512;

  /// The slash's axis, degrees, measured off the artwork: the slash runs
  /// from ~(118, 417) to ~(440, 230), i.e. atan2(-187, 322) ≈ -30.1°.
  /// The splash slides the slash in along this axis and wipes the other
  /// part perpendicular to it.
  static const double slashAngleDeg = -30.1;

  /// The play triangle's diagonal gradient, as in the SVG
  /// (`linearGradient x1=0 y1=0 x2=1 y2=1`, object bounding box of the
  /// triangle). The painter maps it onto [play]'s bounds, same as the SVG.
  static const Color playGradientStart = Color(0xFFFF8A5C);
  static const Color playGradientEnd = Color(0xFFFF2D55);

  /// The slash's fill in the SVG. Only readable on a light background — on
  /// the app's dark splash background (#0B0B0F) it is nearly invisible, so
  /// the splash resolves the slash colour from the theme instead (white on
  /// dark, this navy on light). See `HutatsuSplash`.
  static const Color slashDark = Color(0xFF1A1A2E);

  static const String _play =
      'M72,100 C72,70 104,52 130,65 L406,203 L72,397 Z';

  static const String _slash =
      'M118,417 L440,230 C466,246 464,270 434,285 L150,427 C136,434 124,429 '
      '118,417 Z';

  static Path? _p, _s;

  /// The play triangle — everything the splash reveals behind the cut.
  static Path get play => _p ??= parseMarkPath(_play);

  /// The slash, landing last.
  static Path get slash => _s ??= parseMarkPath(_slash);

  /// Minimal parser for the commands the artwork uses: M, L, C (cubic
  /// Bézier, `cubicTo`) and Z. Anything else is deliberately unsupported —
  /// it cannot occur here, and silently mis-drawing would be worse than
  /// failing loudly.
  ///
  /// Numbers may be comma- or space-separated, and a command may carry
  /// several coordinate groups (`M0,0 10,0` is a move then an implicit
  /// line-to; `C` takes groups of six). A `Z` directly followed by the next
  /// `M` (`...Z M...`) works, as does `Z` with no separator.
  static Path parseMarkPath(String d) {
    final path = Path()..fillType = PathFillType.evenOdd;
    final tokens = _tokenPattern.allMatches(d).map((m) => m.group(0)!);
    String? cmd;
    final args = <double>[];
    void flush() {
      if (cmd == null) return;
      switch (cmd) {
        case 'M':
          if (args.length < 2 || args.length.isOdd) {
            throw FormatException('M needs pairs of coordinates', d);
          }
          path.moveTo(args[0], args[1]);
          for (var i = 2; i < args.length; i += 2) {
            path.lineTo(args[i], args[i + 1]);
          }
        case 'L':
          if (args.isEmpty || args.length.isOdd) {
            throw FormatException('L needs pairs of coordinates', d);
          }
          for (var i = 0; i < args.length; i += 2) {
            path.lineTo(args[i], args[i + 1]);
          }
        case 'C':
          if (args.isEmpty || args.length % 6 != 0) {
            throw FormatException('C needs groups of six coordinates', d);
          }
          for (var i = 0; i < args.length; i += 6) {
            path.cubicTo(
              args[i],
              args[i + 1],
              args[i + 2],
              args[i + 3],
              args[i + 4],
              args[i + 5],
            );
          }
        case 'Z':
          if (args.isNotEmpty) {
            throw FormatException('Z takes no coordinates', d);
          }
          path.close();
        default:
          throw FormatException('unsupported path command', d);
      }
      args.clear();
    }

    for (final token in tokens) {
      final first = token[0];
      if (_isCommandLetter(first)) {
        flush();
        cmd = token;
        if (cmd == 'Z') {
          flush();
          cmd = null;
        }
      } else if (cmd == null) {
        throw FormatException('path starts with a number, not a command', d);
      } else {
        args.add(double.parse(token));
      }
    }
    flush();
    return path;
  }

  static bool _isCommandLetter(String c) =>
      c.codeUnitAt(0) >= 65 && c.codeUnitAt(0) <= 90 ||
      c.codeUnitAt(0) >= 97 && c.codeUnitAt(0) <= 122;

  /// Any letter or any number; commas and whitespace are separators and are
  /// skipped. Matching letters here (rather than only M/L/C/Z) is what makes
  /// an unsupported command fail loudly instead of being silently ignored.
  static final _tokenPattern = RegExp(
    r'[A-Za-z]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
  );
}
