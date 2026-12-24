import 'package:flutter/foundation.dart' show TargetPlatform;

/// UR16 — safe area + iOS edge-gesture policy, shared by Reader and Player.
///
/// The audit behind this file: chrome bars already sit inside `SafeArea`
/// (reader top/bottom pills, novel bars, player bars), so notch and home
/// indicator were covered there. Three gaps remained:
///
/// 1. The player's opaque drag layer was inset from the top and bottom
///    (notification shade / home bar) but ran to the LEFT edge, where it
///    competed with the iOS swipe-back gesture for the same horizontal
///    drag that swipe-seeks. Who won depended on arena timing.
/// 2. Floating controls positioned with fixed offsets (manga translation
///    pill, player outro Next button, reader auto-scroll button) ignored
///    the side/bottom safe insets, so in landscape they could park under
///    the notch or on the home indicator.
/// 3. The player bars deliberately skip the horizontal `SafeArea` inset
///    (one-sided Android cutout would shunt the bar sideways), which on
///    iOS landscape left the top bar's 32dp margin inside the notch zone.
///
/// Edge ownership decision, per surface:
/// - Player: the route's swipe-back owns the left edge band. Swipe-seek
///   and brightness/volume are continuous drags; starting them a band in
///   from the edge loses nothing.
/// - Paged readers (manga/novel): page-turn owns the edge, the way book
///   apps behave — a page swipe starting at the very edge must turn the
///   page, not leave the chapter. Back stays on the chrome pill, which
///   is inside `SafeArea`. Reserving a band here would also mean a
///   permanent blank strip beside every page in portrait.
/// - Scrolling readers (webtoon/novel scroll): no horizontal content
///   gesture exists, so swipe-back reaches the route unopposed; nothing
///   to reserve.
///
/// Android is unchanged everywhere: predictive-back is a system gesture
/// the framework already arbitrates, and the existing cutout rationale
/// for the player bars stands.

/// Width of the edge strip Cupertino's back gesture listens on.
const double kIosSwipeBackEdgeWidth = 20;

/// Never reserve more than this for swipe-back, however large an inset a
/// device reports — the drag layer must stay usable on narrow screens.
const double kIosSwipeBackEdgeCap = 48;

double _finiteNonNegative(double value) =>
    value.isFinite && value > 0 ? value : 0;

/// Left-edge width the player's drag layer must leave to swipe-back.
///
/// Zero off iOS. On iOS at least [kIosSwipeBackEdgeWidth], widened to the
/// reported system gesture inset when that is larger, capped at
/// [kIosSwipeBackEdgeCap].
double swipeBackReservedWidth({
  required TargetPlatform platform,
  required double systemGestureLeft,
}) {
  if (platform != TargetPlatform.iOS) return 0;
  final wanted = _finiteNonNegative(systemGestureLeft);
  final width = wanted > kIosSwipeBackEdgeWidth
      ? wanted
      : kIosSwipeBackEdgeWidth;
  return width > kIosSwipeBackEdgeCap ? kIosSwipeBackEdgeCap : width;
}

/// Who owns a horizontal drag that starts at the left screen edge.
enum EdgeSwipeOwner { routeSwipeBack, contentPageTurn }

/// Surfaces UR16 arbitrates between swipe-back and content gestures.
enum EdgeSwipeSurface { player, readerPaged, readerScroll }

/// The UR16 decision table. Scrolling readers return
/// [EdgeSwipeOwner.routeSwipeBack] because no content gesture claims the
/// drag — not because anything is reserved for it.
EdgeSwipeOwner edgeSwipeOwner(EdgeSwipeSurface surface) => switch (surface) {
  EdgeSwipeSurface.player => EdgeSwipeOwner.routeSwipeBack,
  EdgeSwipeSurface.readerPaged => EdgeSwipeOwner.contentPageTurn,
  EdgeSwipeSurface.readerScroll => EdgeSwipeOwner.routeSwipeBack,
};

/// Offset for a floating control parked [base] dp from an edge, pushed
/// clear of that edge's safe-area [padding] (notch / home indicator).
double floatingEdgeOffset({required double base, required double padding}) =>
    _finiteNonNegative(base) + _finiteNonNegative(padding);

/// Horizontal margin for a full-width chrome bar.
///
/// Off iOS the [base] margin stands (the one-sided Android cutout must
/// not shunt the bar). On iOS the margin grows symmetrically to clear
/// the larger side inset, so landscape notch clearance never makes the
/// two ends' margins disagree.
double symmetricChromePadding({
  required TargetPlatform platform,
  required double base,
  required double paddingLeft,
  required double paddingRight,
}) {
  final safeBase = _finiteNonNegative(base);
  if (platform != TargetPlatform.iOS) return safeBase;
  final left = _finiteNonNegative(paddingLeft);
  final right = _finiteNonNegative(paddingRight);
  final inset = left > right ? left : right;
  return inset > safeBase ? inset : safeBase;
}

/// Clamp a draggable floating button's top-left corner inside the safe
/// area, so it can never be parked under the notch, status bar, or home
/// indicator and stranded there.
///
/// [fractionX]/[fractionY] are the stored 0–1 position; [padding] values
/// are the safe-area insets; [gap] is breathing room kept inside them.
/// When the safe area is smaller than the button, the button pins to the
/// safe area's start edge rather than inverting the clamp.
({double left, double top}) clampFloatingPosition({
  required double fractionX,
  required double fractionY,
  required double screenWidth,
  required double screenHeight,
  required double size,
  required double paddingLeft,
  required double paddingTop,
  required double paddingRight,
  required double paddingBottom,
  double gap = 8,
}) {
  // Every numeric input is sanitized the same way: a junk base, gap,
  // size or screen dimension must never leak NaN/negative geometry
  // into Positioned/Padding, where it asserts in layout.
  final safeGap = _finiteNonNegative(gap);
  final safeSize = _finiteNonNegative(size);
  final safeWidth = _finiteNonNegative(screenWidth);
  final safeHeight = _finiteNonNegative(screenHeight);
  final minLeft = _finiteNonNegative(paddingLeft) + safeGap;
  final minTop = _finiteNonNegative(paddingTop) + safeGap;
  var maxLeft =
      safeWidth - _finiteNonNegative(paddingRight) - safeGap - safeSize;
  var maxTop =
      safeHeight - _finiteNonNegative(paddingBottom) - safeGap - safeSize;
  if (maxLeft < minLeft) maxLeft = minLeft;
  if (maxTop < minTop) maxTop = minTop;
  final fx = fractionX.isFinite ? fractionX.clamp(0.0, 1.0) : 0.0;
  final fy = fractionY.isFinite ? fractionY.clamp(0.0, 1.0) : 0.0;
  return (
    left: (fx * safeWidth).clamp(minLeft, maxLeft),
    top: (fy * safeHeight).clamp(minTop, maxTop),
  );
}
