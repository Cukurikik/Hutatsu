// Synopsis, Details section and entrance helpers for the TV detail page.

import 'package:flutter/material.dart';

import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_keys.dart';
import '../../l10n/l10n.dart';

import 'detail_tv_backdrop.dart';

/// The short synopsis on the first screen: three lines, then a "Show more"
/// pill when the text is longer, which takes you to the Details section.
class TvDetailSynopsis extends StatelessWidget {
  const TvDetailSynopsis({super.key, required this.text, required this.onShowMore});

  /// The full synopsis; cut to three lines here.
  final String text;

  /// Opens the Details section with the whole text.
  final VoidCallback onShowMore;

  static const _style = TextStyle(
    color: Color(0xEBFFFFFF),
    fontSize: 14,
    height: 1.45,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: _style),
          maxLines: 3,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final cut = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: _style,
            ),
            if (cut) ...[
              const SizedBox(height: 10),
              TvFocusable(
                key: const ValueKey('tv-detail-more'),
                variant: TvFocusVariant.none,
                // Keeps the page at its top, like the buttons above.
                focusScrollAlignment: 1,
                focusScrollCurve: Curves.easeOutCubic,
                focusScrollDuration: const Duration(milliseconds: 420),
                onTap: onShowMore,
                semanticLabel: context.l10n.watchSeeMore,
                builder: (focused) => TweenAnimationBuilder<double>(
                  tween: Tween(end: focused ? 1 : 0),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, _) => Transform.scale(
                    scale: 1 + 0.05 * t,
                    alignment: AlignmentDirectional.centerStart.resolve(
                      Directionality.of(context),
                    ),
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: Color.lerp(
                          Colors.white.withValues(alpha: 0.12),
                          Colors.white,
                          t,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              context.l10n.watchSeeMore,
                              style: TextStyle(
                                color: Color.lerp(
                                  Colors.white,
                                  Colors.black,
                                  t,
                                ),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: Color.lerp(
                                Colors.white70,
                                Colors.black54,
                                t,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// The Details section at the bottom of the TV detail page: the whole
/// synopsis beside every fact known about the title. One D-pad stop, so the
/// page can scroll to it; "Show more" on the first screen focuses it. While
/// it has focus, Up / Down glide the page a little at a time so long text
/// can be read without jumping past any of it.
class TvDetailInfo extends StatefulWidget {
  const TvDetailInfo({
    super.key,
    required this.focusNode,
    required this.scroll,
    required this.synopsis,
    required this.facts,
    this.onUpOut,
  });

  /// The page's scroll, moved in small eased steps while this has focus.
  final ScrollController scroll;

  /// Focus of the section, asked for by "Show more".
  final FocusNode focusNode;

  /// The full synopsis.
  final String synopsis;

  /// Label and value pairs: source, status, year, studio and so on.
  final List<(String, String)> facts;

  /// Up at the section's top: returns true when it moved focus itself (back
  /// to the card focus came from), false to let the D-pad pick.
  final bool Function()? onUpOut;

  @override
  State<TvDetailInfo> createState() => TvDetailInfoState();
}

/// Steps the page while the Details section has focus.
class TvDetailInfoState extends State<TvDetailInfo> {
  /// How far one press moves the page.
  static const double _step = 150;

  /// Where the page is gliding to, so held keys build on one smooth glide.
  double? _target;

  /// Down / Up while focused: glide the page one step while there is more of
  /// the section to show that way. Up at the section's top lets focus move
  /// back to the rows above.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (!event.isDownOrRepeat) {
      return KeyEventResult.ignored;
    }
    final down = event.direction == TraversalDirection.down;
    final up = event.direction == TraversalDirection.up;
    if (!down && !up) return KeyEventResult.ignored;
    final ctrl = widget.scroll;
    final box = context.findRenderObject() as RenderBox?;
    if (!ctrl.hasClients || box == null || !box.attached) {
      return KeyEventResult.ignored;
    }
    final pos = ctrl.position;
    final top = box.localToGlobal(Offset.zero).dy;
    final from = _target ?? pos.pixels;
    final double to;
    if (down) {
      if (from >= pos.maxScrollExtent - 0.5) return KeyEventResult.handled;
      to = (from + _step).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    } else {
      // The section's top is already on screen: hand Up to the rows.
      if (top >= 40 && _target == null) {
        return widget.onUpOut?.call() == true
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      }
      to = (from - _step).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    }
    _target = to;
    pos
        .animateTo(
          to,
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
          if (_target == to) _target = null;
        });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final synopsis = widget.synopsis;
    final facts = widget.facts;
    if (synopsis.isEmpty && facts.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        kTvDetailEdge - 12,
        26,
        kTvDetailEdge,
        0,
      ),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: TvFocusable(
          key: const ValueKey('tv-detail-details'),
          focusNode: widget.focusNode,
          variant: TvFocusVariant.none,
          // Lands near the top of the screen so the whole section shows.
          focusScrollAlignment: 0.08,
          focusScrollCurve: Curves.easeOutCubic,
          focusScrollDuration: const Duration(milliseconds: 420),
          // Focus target for reading/scrolling only — OK does nothing,
          // so it must not announce itself as a button (F2).
          isButton: false,
          semanticLabel: l10n.details,
          builder: (focused) => AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: focused ? 0.08 : 0),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.details,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (synopsis.isNotEmpty)
                      Expanded(
                        flex: 3,
                        child: Text(
                          synopsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 14,
                            height: 1.55,
                          ),
                        ),
                      ),
                    if (synopsis.isNotEmpty && facts.isNotEmpty)
                      const SizedBox(width: 40),
                    if (facts.isNotEmpty)
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (label, value) in facts)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 96,
                                      child: Text(
                                        label,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.68,
                                          ),
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        value,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Builds [child] only once [delay] has passed on the animation clock. The
/// parts below the first screen mount a moment apart this way, each in a
/// frame of its own, instead of all in the one long frame the page loads in.
/// They start off screen, so nothing is seen popping in.
class TvLater extends StatefulWidget {
  const TvLater({super.key, required this.delay, required this.child});

  /// How long after this first appears the child is built.
  final Duration delay;

  /// What to build once the delay has passed.
  final Widget child;

  @override
  State<TvLater> createState() => TvLaterState();
}

/// Holds the delay clock and whether the child is built yet.
class TvLaterState extends State<TvLater>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: widget.delay,
  );
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _clock.forward().whenCompleteOrCancel(() {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ready ? widget.child : const SizedBox.shrink();
}

/// Rises and fades [child] in, [delay] after it first appears, so the first
/// screen's buttons and lines arrive one after another. Once in, it is a
/// plain child again with no extra layer to draw.
class TvRise extends StatefulWidget {
  const TvRise({super.key, required this.delay, required this.child});

  /// How long after appearing this starts to rise.
  final Duration delay;

  /// What rises in.
  final Widget child;

  @override
  State<TvRise> createState() => TvRiseState();
}

/// Runs the rise once, on first appearance.
class TvRiseState extends State<TvRise> with SingleTickerProviderStateMixin {
  static const _rise = Duration(milliseconds: 380);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.delay + _rise,
  )..forward();

  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(
      widget.delay.inMicroseconds / (widget.delay + _rise).inMicroseconds,
      1,
      curve: Curves.easeOutCubic,
    ),
  );

  late final Animation<Offset> _offset = Tween(
    begin: const Offset(0, 0.35),
    end: Offset.zero,
  ).animate(_t);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _t,
    child: SlideTransition(position: _offset, child: widget.child),
  );
}
