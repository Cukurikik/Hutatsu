import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app_mode.dart';
import '../di/injector.dart';
import 'dock_form.dart' show kDockTabletShortestSide;


/// Wide-screen helpers. Everything here is a no-op below [kTabletShortestSide],
/// so a phone gets the exact widgets, sizes and numbers it always had.
const double kTabletShortestSide = kDockTabletShortestSide;

/// Readable width for text-heavy pages (Detail) on a tablet.
const double kTabletContentWidth = 640;

/// True on tablets and unfolded foldables. Uses the SHORT side so a phone
/// turned sideways never counts as a tablet.
bool isTabletLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).shortestSide >= kTabletShortestSide &&
    // A TV has its own D-pad UI; a 1080p box must never pick up tablet sizing.
    !(sl.isRegistered<AppMode>() && sl<AppMode>().isTv);

/// Wide enough for a two-pane page (a 10" tablet, or any tablet sideways).
const double kTabletWideWidth = 840;

bool isWideTabletLayout(BuildContext context) =>
    isTabletLayout(context) &&
    MediaQuery.sizeOf(context).width >= kTabletWideWidth;

/// Content width of a wide-tablet page, centred; the gutter inside it is 32.
const double kWideContentWidth = 1040;

/// Where a wide-tablet page's left edge sits (centred column + 32 gutter), so
/// the title, buttons, tabs and content all line up on one edge.
double wideSideInset(BuildContext context) =>
    math.max(0.0, (MediaQuery.sizeOf(context).width - kWideContentWidth) / 2) +
    32;

/// Centres [child] in a readable column on a tablet; returns [child] itself,
/// untouched, on a phone.
Widget tabletColumn(
  BuildContext context,
  Widget child, {
  double maxWidth = kTabletContentWidth,
}) {
  if (!isTabletLayout(context)) return child;
  return Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Material 3 window size classes, defined once here so every screen
/// compares against the same tokens instead of inventing its own
/// breakpoints. Width only — never device type or orientation.
enum WindowSizeClass { compact, medium, expanded, large }

WindowSizeClass windowSizeClassForWidth(double width) {
  if (!width.isFinite || width < 600) return WindowSizeClass.compact;
  if (width < 840) return WindowSizeClass.medium;
  if (width < 1200) return WindowSizeClass.expanded;
  return WindowSizeClass.large;
}

/// Minimum readable pane widths at 100% text. At larger text scales the
/// minima grow (see [twoPaneLayoutFor]) so 200% font falls back to one
/// scrolling column instead of two cramped, overflowing panes — the
/// scaler itself is never clamped or ignored.
const double kTwoPaneMinPrimaryWidth = 320;
const double kTwoPaneMinSecondaryWidth = 360;

/// Material minimum touch target (dp) for icon-only controls.
const double kMinTouchTarget = 48;

/// The two-pane decision for one available [width]: whether two panes
/// fit, how wide each pane is, and the hinge gap between them (0 when
/// there is no separating hinge). Pure and deterministic so foldable,
/// tablet, font-scale and TV cases are unit-testable without a device.
class TwoPaneLayout {
  const TwoPaneLayout({
    required this.twoPane,
    required this.primaryWidth,
    required this.secondaryWidth,
    required this.hingeGap,
    required this.sizeClass,
  });

  final bool twoPane;
  final double primaryWidth;
  final double secondaryWidth;
  final double hingeGap;
  final WindowSizeClass sizeClass;
}

/// Decide one pane vs two for [width] logical pixels.
///
/// - A separating vertical hinge (foldable posture) splits the panes at
///   the hinge bounds so no content hides under the hinge; panes that
///   end up narrower than the minima fall back to a single column.
/// - Without a hinge, two panes need the expanded size class and both
///   minima; the primary pane takes 5/12 of the width, capped so the
///   secondary keeps its minimum.
/// - [textScale] above 1 grows the minima by up to 1.5x at 200%, so a
///   wide tablet stays two-pane at 200% while an 840dp foldable does
///   not squeeze text into unreadable columns.
/// - TV never gets two panes: the D-pad focus order of the existing
///   single-column TV layouts must not change under it.
/// - Invalid geometry (non-finite, non-positive) fails closed to a
///   single pane rather than guessing.
TwoPaneLayout twoPaneLayoutFor({
  required double width,
  Iterable<Rect> displayFeatureBounds = const [],
  double textScale = 1,
  bool isTv = false,
}) {
  final sizeClass = windowSizeClassForWidth(width);
  TwoPaneLayout single() => TwoPaneLayout(
    twoPane: false,
    primaryWidth: width.isFinite && width > 0 ? width : 0,
    secondaryWidth: 0,
    hingeGap: 0,
    sizeClass: sizeClass,
  );
  if (isTv || !width.isFinite || width <= 0) return single();
  final scale = textScale.isFinite ? textScale.clamp(0.5, 3.0) : 1.0;
  final growth = 1 + (math.min(scale, 2.0) - 1).clamp(0.0, 1.0) * 0.5;
  final minPrimary = kTwoPaneMinPrimaryWidth * growth;
  final minSecondary = kTwoPaneMinSecondaryWidth * growth;

  // Separating vertical hinge closest to the centre wins.
  Rect? hinge;
  for (final b in displayFeatureBounds) {
    final separating =
        b.left > 0 && b.right < width && b.height > b.width;
    if (!separating) continue;
    if (hinge == null ||
        (b.center.dx - width / 2).abs() <
            (hinge.center.dx - width / 2).abs()) {
      hinge = b;
    }
  }
  if (hinge != null) {
    final primary = hinge.left;
    final secondary = width - hinge.right;
    if (primary < minPrimary || secondary < minSecondary) return single();
    return TwoPaneLayout(
      twoPane: true,
      primaryWidth: primary,
      secondaryWidth: secondary,
      hingeGap: hinge.width,
      sizeClass: sizeClass,
    );
  }

  if (width < kTabletWideWidth) return single();
  if (width < minPrimary + minSecondary) return single();
  final primary = math.min(width * 5 / 12, width - minSecondary);
  if (primary < minPrimary) return single();
  return TwoPaneLayout(
    twoPane: true,
    primaryWidth: primary,
    secondaryWidth: width - primary,
    hingeGap: 0,
    sizeClass: sizeClass,
  );
}

/// List/detail-style two-pane surface for foldables and tablets.
///
/// [primary] and [secondary] are plain (non-scrolling) columns: in
/// two-pane mode each gets its own scrolling pane — split at a
/// separating hinge when the device reports one — and in single-pane
/// mode both stack in one scroll view, primary first, exactly as a
/// phone shows them today. Row order follows [Directionality], so in
/// RTL the primary pane sits at the start (right) edge and focus
/// traversal stays primary-then-secondary. TV always renders the
/// single column so D-pad order is untouched.
class AdaptiveTwoPane extends StatelessWidget {
  const AdaptiveTwoPane({
    super.key,
    required this.primary,
    required this.secondary,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 40),
    this.paneGap = 24,
  });

  final Widget primary;
  final Widget secondary;
  final EdgeInsets padding;
  final double paneGap;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : mq.size.width;
        final layout = twoPaneLayoutFor(
          width: width,
          displayFeatureBounds: mq.displayFeatures.map((f) => f.bounds),
          textScale: mq.textScaler.scale(1),
          isTv: sl.isRegistered<AppMode>() && sl<AppMode>().isTv,
        );
        if (!layout.twoPane) {
          return ListView(
            key: const PageStorageKey('adaptive-two-pane-single'),
            padding: padding,
            children: [primary, SizedBox(height: paneGap), secondary],
          );
        }
        // The hinge gap replaces the visual gap: panes end exactly at
        // the hinge edges instead of sliding underneath it.
        final gap = layout.hingeGap > 0 ? layout.hingeGap : paneGap;
        final primaryWidth = layout.hingeGap > 0
            ? layout.primaryWidth
            : layout.primaryWidth - gap / 2;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: primaryWidth,
              child: ListView(
                key: const PageStorageKey('adaptive-two-pane-primary'),
                padding: padding,
                children: [primary],
              ),
            ),
            SizedBox(width: gap),
            Expanded(
              child: ListView(
                key: const PageStorageKey('adaptive-two-pane-secondary'),
                padding: padding,
                children: [secondary],
              ),
            ),
          ],
        );
      },
    );
  }
}
