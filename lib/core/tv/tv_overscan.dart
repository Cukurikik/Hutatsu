/// Overscan-safe layout for TV (Audit Skills A4).
///
/// Many TVs crop a border of the picture. The 10-foot rule is to
/// keep primary content inside roughly 5% of each edge (48dp
/// sides / 27dp top-bottom on the 960x540 design canvas);
/// backgrounds may bleed to the edge, focus rings and text may
/// not.
///
/// The model is fail-safe, not fail-open: an unreported or absurd
/// overscan fraction falls back to the standard 5%, never to
/// zero, so content is never placed where an unknown TV might
/// crop it. A positively reported fraction is honoured but
/// clamped to at most 10% per edge — beyond that the report is
/// treated as broken, not as a layout instruction.
library;

import 'package:flutter/widgets.dart';

/// Standard title-safe fraction per edge.
const double kTvOverscanDefaultFraction = 0.05;

/// Hard cap per edge; larger reports are clamped, not obeyed.
const double kTvOverscanMaxFraction = 0.10;

class TvOverscan {
  const TvOverscan._(this.fraction);

  /// Sanitises a reported fraction. Null/NaN/infinite/negative
  /// reports mean "unknown" and yield the standard margin.
  factory TvOverscan.fromReported(double? reported) {
    if (reported == null ||
        reported.isNaN ||
        reported.isInfinite ||
        reported < 0) {
      return const TvOverscan._(kTvOverscanDefaultFraction);
    }
    return TvOverscan._(
      reported > kTvOverscanMaxFraction
          ? kTvOverscanMaxFraction
          : reported,
    );
  }

  static const TvOverscan standard =
      TvOverscan._(kTvOverscanDefaultFraction);

  /// Fraction of width (left/right) and height (top/bottom)
  /// reserved per edge.
  final double fraction;

  /// Insets for a surface of [size]. A degenerate size yields
  /// zero rather than negative or NaN padding.
  EdgeInsets insetsFor(Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return EdgeInsets.zero;
    }
    final horizontal = size.width * fraction;
    final vertical = size.height * fraction;
    return EdgeInsets.fromLTRB(horizontal, vertical, horizontal, vertical);
  }

  /// Whether [rect] lies fully inside the title-safe area of a
  /// [size] surface. Touching the safe boundary counts as inside.
  bool containsRect(Rect rect, Size size) {
    final insets = insetsFor(size);
    return rect.left >= insets.left &&
        rect.top >= insets.top &&
        rect.right <= size.width - insets.right &&
        rect.bottom <= size.height - insets.bottom;
  }
}

/// Pads [child] into the title-safe area. Apply to primary
/// content only; full-bleed backgrounds stay outside it.
class TvOverscanSafe extends StatelessWidget {
  const TvOverscanSafe({
    super.key,
    required this.child,
    this.overscan = TvOverscan.standard,
  });

  final Widget child;
  final TvOverscan overscan;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Padding(padding: overscan.insetsFor(size), child: child);
  }
}

/// Overscan-safe inset for TV surfaces.
///
/// Many TVs still crop the outer ~5% of the picture (overscan), so TV
/// chrome must keep interactive content inside that margin. This is the
/// single source for the fraction; screens that already pad themselves
/// keep their padding, new TV surfaces use [tvOverscanInsets].
const double tvOverscanFraction = 0.05;

/// Insets that keep content inside the overscan-safe area of [size].
/// Horizontal uses width, vertical uses height (the crop is proportional
/// per axis). Degenerate sizes yield zero insets, never negative.
EdgeInsets tvOverscanInsets(Size size) {
  if (!size.width.isFinite || !size.height.isFinite) return EdgeInsets.zero;
  final h = size.width > 0 ? size.width * tvOverscanFraction : 0.0;
  final v = size.height > 0 ? size.height * tvOverscanFraction : 0.0;
  return EdgeInsets.fromLTRB(h, v, h, v);
}

/// Whether [rect] lies fully inside the overscan-safe area of [size].
bool tvRectIsOverscanSafe(Rect rect, Size size) {
  final safe = tvOverscanInsets(size);
  return rect.left >= safe.left &&
      rect.top >= safe.top &&
      rect.right <= size.width - safe.right &&
      rect.bottom <= size.height - safe.bottom;
}
