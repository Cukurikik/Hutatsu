import "package:flutter/widgets.dart";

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
