import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_colors.dart';

/// T5: one shared skeleton material for every loading placeholder.
///
/// Before this, RowSkeleton, SkeletonGrid and the Detail shimmer each owned
/// a copy of the animation plumbing with drifting durations/radii, none of
/// them honoured reduced motion, and screen readers got silence (or a
/// spinner with no label). [SkeletonPulse] is now the single owner: one
/// controller per skeleton surface, the same 1200 ms ease-in-out pulse,
/// a static placeholder when the platform asks for reduced motion
/// (`MediaQuery.disableAnimations`), and one localised "Loading…" semantic
/// label with the decorative bones excluded from the semantics tree.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.builder, this.semanticsLabel});

  /// Builds the placeholder bones in the current pulse [Color].
  final Widget Function(BuildContext context, Color color) builder;

  /// Screen-reader label; defaults to the localised "Loading…".
  final String? semanticsLabel;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced == _reducedMotion && (_ctrl.isAnimating || reduced)) return;
    _reducedMotion = reduced;
    if (reduced) {
      _ctrl.stop();
      _ctrl.value = 0.5; // static mid-pulse tone, still clearly a placeholder
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Live (not decorative) on purpose (siklus68): a
    // loading episode should be announced once. The
    // label is stable across pulse rebuilds (default
    // localised "Loading..."), so rebuild churn does
    // not re-announce; a changed semanticsLabel is a
    // new episode and updates the single node. Bones
    // stay excluded so only this node speaks.
    return Semantics(
      container: true,
      label: widget.semanticsLabel ?? context.l10n.loading,
      liveRegion: true,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _anim,
            builder: (context, _) => widget.builder(
              context,
              AppColors.surface2.withValues(alpha: 0.3 + 0.25 * _anim.value),
            ),
          ),
        ),
      ),
    );
  }
}

/// One flat placeholder bone in the shared skeleton material.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    required this.color,
    this.width,
    this.height,
    this.radius = 12,
  });

  final Color color;
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: SizedBox(
      width: width,
      height: height,
      child: ColoredBox(color: color),
    ),
  );
}

/// List-shaped loading placeholder (thumbnail + two text lines per row) for
/// screens whose loaded state is a vertical list — the shape History,
/// Downloads and profile pages take. Needs a bounded height, like the list
/// it stands in for; rows beyond the viewport are simply not built.
class SkeletonList extends StatelessWidget {
  const SkeletonList({
    super.key,
    this.rows = 6,
    this.thumbWidth = 56,
    this.thumbHeight = 80,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 16),
  });

  final int rows;
  final double thumbWidth;
  final double thumbHeight;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return SkeletonPulse(
      builder: (context, color) => ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: padding,
        itemCount: rows,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(
                color: color,
                width: thumbWidth,
                height: thumbHeight,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    FractionallySizedBox(
                      widthFactor: index.isEven ? 0.72 : 0.55,
                      child: SkeletonBox(color: color, height: 16, radius: 6),
                    ),
                    const SizedBox(height: 10),
                    FractionallySizedBox(
                      widthFactor: index.isEven ? 0.45 : 0.62,
                      child: SkeletonBox(color: color, height: 13, radius: 6),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
