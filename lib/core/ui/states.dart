import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Loading skeleton grid with a single shared shimmer animation.
/// Uses ONE AnimationController for the whole grid (not per-cell).
/// Disposes its controller correctly.
class SkeletonGrid extends StatefulWidget {
  const SkeletonGrid({
    super.key,
    this.crossAxisCount = 3,
    this.childAspectRatio = 0.62,
  });
  final int crossAxisCount;
  final double childAspectRatio;

  @override
  State<SkeletonGrid> createState() => _SkeletonGridState();
}

class _SkeletonGridState extends State<SkeletonGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final shimmerOpacity = 0.3 + 0.25 * _anim.value;
          return GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: widget.crossAxisCount,
              mainAxisSpacing: 12,
              crossAxisSpacing: 8,
              childAspectRatio: widget.childAspectRatio,
            ),
            itemCount: 9,
            itemBuilder: (context, index) => ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ColoredBox(
                color: AppColors.surface2.withValues(alpha: shimmerOpacity),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Centered empty-state placeholder. Optionally shows a button below the
/// message — only when BOTH [actionLabel] and [onAction] are supplied, so
/// every existing call site (icon + message only) renders unchanged.
/// [outlined] renders the button as an outline pill (hairline border, white
/// text) instead of the filled accent button — the empty-state CTA style
/// (UI-OWNER-DESIGNS §4.8): the tab itself is the primary action, the button
/// is a secondary way out.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.actionLabel,
    this.onAction,
    this.outlined = false,
    this.autofocus = false,
  });
  final IconData icon;

  /// Optional headline above [message] (UR14): screens that already had a
  /// title + explanation pair (History) keep both instead of flattening to
  /// one line. Null keeps every existing call site rendering unchanged.
  final String? title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool outlined;

  /// TV/D-pad: focus the action button on entry. Only for screens where the
  /// empty state is the whole body and nothing else claims initial focus.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    final action = onAction;
    final hasAction = label != null && action != null;
    final content = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          // Cap the measure so long explanations stay readable on TV/wide
          // layouts, and the padding keeps text off the edges at large
          // font scales instead of overflowing.
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: AppColors.textTertiary),
              const SizedBox(height: 12),
              if (title != null) ...[
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: AppText.headline.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 6),
              ],
              Text(message, textAlign: TextAlign.center, style: AppText.body),
              if (hasAction) ...[
                const SizedBox(height: 16),
                if (outlined)
                  OutlinedButton(
                    autofocus: autofocus,
                    onPressed: action,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.hairline),
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      label,
                      style: AppText.button.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  )
                else
                  FilledButton(
                    autofocus: autofocus,
                    onPressed: action,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                    ),
                    child: Text(
                      label,
                      style: AppText.button.copyWith(color: Colors.white),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
    // At large font scales the column can exceed a short viewport; scroll
    // instead of overflowing (UR14). Unbounded-height hosts (a Column child)
    // keep the plain centered layout — a scroll view cannot size there.
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) return content;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: content,
          ),
        );
      },
    );
  }
}
