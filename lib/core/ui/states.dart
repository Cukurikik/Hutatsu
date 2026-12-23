import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'skeleton.dart';

/// Loading skeleton grid (T5: shared skeleton material from skeleton.dart —
/// one pulse, reduced-motion aware, localised loading semantics).
class SkeletonGrid extends StatelessWidget {
  const SkeletonGrid({
    super.key,
    this.crossAxisCount = 3,
    this.childAspectRatio = 0.62,
  });
  final int crossAxisCount;
  final double childAspectRatio;

  @override
  Widget build(BuildContext context) {
    return SkeletonPulse(
      builder: (context, shimmerColor) => GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 12,
          crossAxisSpacing: 8,
          childAspectRatio: childAspectRatio,
        ),
        itemCount: 9,
        itemBuilder: (context, index) => SkeletonBox(
          color: shimmerColor,
          radius: 14,
        ),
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
    // Siklus68 (jarum68): same intrinsic defect class as
    // home_empty_views -- LayoutBuilder supports no
    // intrinsic dimensions, and EmptyState sits inside
    // slivers (detail_episodes SliverToBoxAdapter), so a
    // SliverFillRemaining/IntrinsicWidth host asserted.
    // Report zero intrinsic size; bounded hosts size it
    // from constraints, unbounded hosts keep plain
    // content. Boundary: never size EmptyState by
    // IntrinsicHeight/IntrinsicWidth/dialog/table --
    // it measures zero there and collapses.
    return _ZeroIntrinsicSize(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!constraints.hasBoundedHeight) return content;
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints:
                  BoxConstraints(minHeight: constraints.maxHeight),
              child: content,
            ),
          );
        },
      ),
    );
  }
}

/// Zero intrinsic size proxy (siklus68): see EmptyState.
class _ZeroIntrinsicSize extends SingleChildRenderObjectWidget {
  const _ZeroIntrinsicSize({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderZeroIntrinsicSize();
}

class _RenderZeroIntrinsicSize extends RenderProxyBox {
  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;

  // Siklus69 (jarum69): dry layout too -- a dialog/table
  // host may ask before real layout, and LayoutBuilder
  // supports no dry layout either (proved red). Zero,
  // consistent with the intrinsic size above.
  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size.zero);
}
