import 'package:flutter/widgets.dart';

import '../theme/app_colors.dart';

/// UR1: one navigation policy, three distinct forms.
///
/// Phone: floating bottom capsule, labels fold away on scroll.
/// Tablet: wider centred capsule, larger labels that never fold —
/// there is room, and a 10px phone label is unreadable at arm length.
/// TV: persistent left rail (icons collapsed, labelled drawer open),
/// largest labels, D-pad focus instead of touch collapse.
///
/// Pure policy + the badge widget only; shells own their layout.
/// Short-side tablet threshold; adaptive_layout re-exports this as
/// kTabletShortestSide so there is one number, not two.
const double kDockTabletShortestSide = 600;

enum DockForm { phone, tablet, tv }

/// TV wins over size: a 1080p TV box must never pick up tablet sizing.
/// A phone turned sideways never counts as a tablet (short side).
DockForm dockFormFor({required Size size, required bool isTv}) {
  if (isTv) return DockForm.tv;
  return size.shortestSide >= kDockTabletShortestSide
      ? DockForm.tablet
      : DockForm.phone;
}

extension DockFormMetrics on DockForm {
  /// Dock/rail label size. Phone keeps its shipped 10.
  double get labelFontSize => switch (this) {
    DockForm.phone => 10,
    DockForm.tablet => 12,
    DockForm.tv => 16,
  };

  /// Widest the bottom capsule gets. Phone: full width minus insets
  /// (unbounded here; the shell insets decide). Tablet: wider than
  /// the old phone-like 520 so five 12px labels + a badge fit
  /// without colliding, still centred instead of edge-to-edge.
  /// TV has no bottom capsule; rail widths below apply instead.
  double get dockMaxWidth => switch (this) {
    DockForm.phone => double.infinity,
    DockForm.tablet => 640,
    DockForm.tv => 0,
  };

  /// Only the phone folds labels away while scrolling. Tablet/TV
  /// labels stay put: clarity over reclaimed pixels.
  bool get collapsesOnScroll => this == DockForm.phone;

  bool get labelsAlwaysVisible => !collapsesOnScroll;

  /// TV rail widths (icon strip / labelled drawer). Zero off-TV.
  double get railCollapsedWidth => this == DockForm.tv ? 74 : 0;
  double get railExpandedWidth => this == DockForm.tv ? 224 : 0;
}

/// Badge text for a count, or null when no badge should show.
/// Zero/negative hides; anything past two digits caps so the badge
/// never widens the tab it sits on.
String? dockBadgeLabel(int count) {
  if (count <= 0) return null;
  return count > 99 ? '99+' : '$count';
}

/// Icon with a count badge pinned to its top-right corner.
/// Hidden entirely at zero — an empty badge is noise, not clarity.
/// The count is visual only here; shells fold it into the tab
/// semantic label so screen readers hear it too.
class DockBadgeIcon extends StatelessWidget {
  const DockBadgeIcon({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final label = dockBadgeLabel(count);
    if (label == null) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -6,
          right: -10,
          child: Container(
            key: const ValueKey('dockBadge'),
            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: ExcludeSemantics(
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 9,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
