// Detail scroll rhythm (UR4): one place for the measurements and small
// widgets that decide how the Detail page scrolls — when the episode
// navigation (season + range/group chips) stays pinned over a long list,
// whether a synopsis is long enough to earn an expand toggle, and the
// edge fade that tells a horizontal rail (actions, tabs, cast, seasons,
// relations, range chips) there is more sideways.
//
// Pure policy + presentation only: no catalogue, auth, logo or audio
// behaviour lives here, and nothing fetches.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Shared measurements for the Detail scroll surfaces.
abstract final class DetailScrollRhythm {
  /// Lines a collapsed synopsis shows before "Read more".
  static const int synopsisCollapsedLines = 4;

  /// Width of the fading edge on a horizontal rail that can scroll
  /// further in that direction.
  static const double railFadeWidth = 24;

  /// How far ahead of the viewport the episode list pre-builds rows, so
  /// a fast fling through a long season does not outrun row building.
  /// About eight rich rows; the default (250) is under three.
  static const double episodeCacheExtent = 800;

  /// A list at least this long earns a pinned season/range bar: below
  /// it the bar scrolling away costs less than the viewport it would
  /// permanently occupy.
  static const int pinnedNavMinEpisodes = 25;

  /// Short viewports (landscape phones, split screen) keep the whole
  /// height for episodes; the navigation scrolls away there.
  static const double pinnedNavMinViewportHeight = 560;

  /// One range/group chip row (48dp hit height, see RangeChips).
  static const double chipRowHeight = 48;
}

/// Whether the episode navigation stays pinned over the list.
bool detailEpisodeNavPinned({
  required int total,
  required double viewportHeight,
}) =>
    total >= DetailScrollRhythm.pinnedNavMinEpisodes &&
    viewportHeight >= DetailScrollRhythm.pinnedNavMinViewportHeight;

/// Exact height of the pinned navigation: the episodes header (8 top
/// padding, a row at least 48 tall, 14 bottom padding) plus one 48dp
/// row per chip rail under it. The header row grows past 48 only when
/// the season pill's headline text does (17pt, 1.2 line height, 20dp
/// of pill padding), so the extent follows the text scaler instead of
/// clipping large-text layouts or leaving a gap at normal size.
double detailEpisodeNavExtent({
  required TextScaler textScaler,
  required int chipRows,
  bool hasSeasonPill = true,
}) {
  // +2: real font metrics round the line box up a hair past the
  // nominal 1.2 height (0.2px of overflow at 2x text without it).
  // Without a season pill (single-season / chapters) the row is the
  // plain headline label beside 48dp circles — no pill padding, so
  // no phantom gap under the bar at large text sizes.
  final headline = textScaler.scale(17) * 1.2 + 2;
  final row = math.max(48.0, hasSeasonPill ? headline + 20 : headline);
  return 8 + row + 14 + chipRows * DetailScrollRhythm.chipRowHeight;
}

/// Whether [text] actually overflows the collapsed synopsis at
/// [maxWidth]. A short synopsis gets no "Read more" toggle at all —
/// a button that expands nothing is a dead control.
bool detailSynopsisOverflows({
  required String text,
  required TextStyle style,
  required double maxWidth,
  required TextDirection direction,
  required TextScaler scaler,
}) {
  if (text.trim().isEmpty || maxWidth <= 0) return false;
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: DetailScrollRhythm.synopsisCollapsedLines,
    textDirection: direction,
    textScaler: scaler,
  )..layout(maxWidth: maxWidth);
  final cut = painter.didExceedMaxLines;
  painter.dispose();
  return cut;
}

/// Fades the edge(s) of a horizontal scrollable that can still scroll
/// that way, so a cut-off action/cast card/chip reads as "more this
/// way" instead of a layout accident. An edge with nothing beyond it
/// stays fully opaque, and a rail that fits entirely never fades.
class DetailHorizontalFade extends StatefulWidget {
  const DetailHorizontalFade({super.key, required this.child});

  final Widget child;

  @override
  State<DetailHorizontalFade> createState() => _DetailHorizontalFadeState();
}

class _DetailHorizontalFadeState extends State<DetailHorizontalFade> {
  final GlobalKey _childKey = GlobalKey();
  ScrollPosition? _position;
  bool _canScrollBack = false;
  bool _canScrollForward = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  @override
  void didUpdateWidget(DetailHorizontalFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  @override
  void dispose() {
    _position?.removeListener(_sync);
    super.dispose();
  }

  /// Finds the scrollable inside [child] (the rails own their
  /// controllers, or have none) and listens to its position, so the
  /// fade is right on the first frame, before any scroll notification.
  void _attach() {
    if (!mounted) return;
    final context = _childKey.currentContext;
    if (context == null) return;
    ScrollableState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        found = element.state as ScrollableState;
        return;
      }
      element.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    final position = found?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_sync);
      _position = position;
      _position?.addListener(_sync);
    }
    _sync();
  }

  void _sync() {
    final position = _position;
    if (!mounted || position == null || !position.hasPixels) return;
    _apply(
      back: position.pixels > position.minScrollExtent + 0.5,
      forward: position.pixels < position.maxScrollExtent - 0.5,
    );
  }

  void _apply({required bool back, required bool forward}) {
    if (back == _canScrollBack && forward == _canScrollForward) return;
    setState(() {
      _canScrollBack = back;
      _canScrollForward = forward;
    });
  }

  bool _onNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.horizontal) return false;
    final metrics = notification.metrics;
    _apply(
      back: metrics.pixels > metrics.minScrollExtent + 0.5,
      forward: metrics.pixels < metrics.maxScrollExtent - 0.5,
    );
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // In RTL the start of the rail is the right edge, so "can scroll
    // back" fades the right and "can scroll forward" the left.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final fadeLeft = rtl ? _canScrollForward : _canScrollBack;
    final fadeRight = rtl ? _canScrollBack : _canScrollForward;
    return NotificationListener<ScrollNotification>(
      onNotification: _onNotification,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final fade = width.isFinite && width > 0
              ? (DetailScrollRhythm.railFadeWidth / width).clamp(0.0, 0.5)
              : 0.0;
          return ShaderMask(
            // The key names the fade state: which edges still have
            // rail beyond them. Tests (and debugging) read it directly
            // instead of sampling pixels.
            key: ValueKey('detail-rail-fade-$fadeLeft-$fadeRight'),
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => LinearGradient(
              colors: [
                fadeLeft ? Colors.transparent : Colors.black,
                Colors.black,
                Colors.black,
                fadeRight ? Colors.transparent : Colors.black,
              ],
              stops: [0, fade, 1 - fade, 1],
            ).createShader(bounds),
            child: KeyedSubtree(key: _childKey, child: widget.child),
          );
        },
      ),
    );
  }
}

/// The pinned episode navigation bar: opaque page background (rows
/// scroll under it, never through it) and a hairline that only appears
/// once content actually slides beneath.
class DetailPinnedNavDelegate extends SliverPersistentHeaderDelegate {
  const DetailPinnedNavDelegate({required this.child, required this.extent});

  final Widget child;
  final double extent;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Material(
    color: AppColors.bg,
    elevation: 0,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: overlapsContent
            ? Border(bottom: BorderSide(color: AppColors.hairline))
            : null,
      ),
      child: SizedBox(height: extent, child: child),
    ),
  );

  @override
  bool shouldRebuild(covariant DetailPinnedNavDelegate oldDelegate) =>
      child != oldDelegate.child || extent != oldDelegate.extent;
}
