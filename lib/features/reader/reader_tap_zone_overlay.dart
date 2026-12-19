// Visible tap zones for the manga reader (UR6).
//
// The reader's tap zones used to be invisible: nothing on the page said
// "left third goes back, centre toggles the controls, right third goes
// forward", so the toolbar and the page counter were only findable by
// guessing where to tap. This overlay draws the CURRENT layout (the
// user's own customised zones, not a stock picture) whenever the chrome
// is up, so opening the controls also teaches the zones, and tapping the
// centre again hides both together.
//
// Pure presentation + one pure projection ([visibleTapZones]); the
// reader still owns dispatch (`_dispatchTap`), this only mirrors what
// that dispatch will do — including RTL paging mirroring, so the icon
// on the left in RTL is "next", exactly what a tap there runs.

import 'package:flutter/material.dart';

import '../../core/reading/tap_zones.dart';
import '../../core/theme/app_colors.dart';

/// One zone as it should be DRAWN: normalised [bounds] plus the action a
/// tap there will actually run (paging already mirrored for RTL).
class VisibleTapZone {
  const VisibleTapZone({required this.bounds, required this.action});

  final Rect bounds;
  final ReaderAction action;
}

/// Project [layout] to what the overlay draws: `none` zones are dropped
/// (a zone that does nothing should not advertise itself), paging is
/// mirrored in RTL exactly like [TapZoneLayout.actionAt], everything
/// else passes through. Order is preserved (later zones draw on top,
/// matching dispatch searching last-to-first).
List<VisibleTapZone> visibleTapZones(TapZoneLayout layout, {bool rtl = false}) {
  return [
    for (final zone in layout.zones)
      if (zone.action != ReaderAction.none)
        VisibleTapZone(
          bounds: zone.bounds,
          action: rtl && zone.action.isPaging
              ? zone.action.mirrored
              : zone.action,
        ),
  ];
}

/// Icon that says what [action] does at a glance. Directional icons are
/// about the RESULT (next page points forward in reading order), and
/// [visibleTapZones] has already mirrored paging for RTL, so no RTL
/// handling belongs here.
IconData readerTapZoneIcon(ReaderAction action) => switch (action) {
  ReaderAction.none => Icons.block_rounded,
  ReaderAction.nextPage => Icons.chevron_right_rounded,
  ReaderAction.prevPage => Icons.chevron_left_rounded,
  ReaderAction.toggleMenu => Icons.touch_app_rounded,
  ReaderAction.scrollUp => Icons.keyboard_arrow_up_rounded,
  ReaderAction.scrollDown => Icons.keyboard_arrow_down_rounded,
  ReaderAction.nextChapter => Icons.skip_next_rounded,
  ReaderAction.prevChapter => Icons.skip_previous_rounded,
};

/// Translucent map of the tap zones, sized to fill its parent. Always
/// [IgnorePointer]: it explains taps, it must never eat one — the page
/// underneath keeps receiving every gesture exactly as before.
class ReaderTapZoneOverlay extends StatelessWidget {
  const ReaderTapZoneOverlay({
    super.key,
    required this.layout,
    this.rtl = false,
  });

  final TapZoneLayout layout;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    final zones = visibleTapZones(layout, rtl: rtl);
    if (zones.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          return Stack(
            children: [
              for (final zone in zones)
                Positioned(
                  left: zone.bounds.left * w,
                  top: zone.bounds.top * h,
                  width: zone.bounds.width * w,
                  height: zone.bounds.height * h,
                  child: _ZoneCell(action: zone.action),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ZoneCell extends StatelessWidget {
  const _ZoneCell({required this.action});

  final ReaderAction action;

  @override
  Widget build(BuildContext context) {
    // The centre/menu zone is tinted differently from the paging/scroll
    // zones so "this one opens the controls" reads differently from
    // "these move you" without needing the label.
    final isMenu = action == ReaderAction.toggleMenu;
    final tint = isMenu ? AppColors.accent : AppColors.textPrimary;
    return Semantics(
      label: action.label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tint.withValues(alpha: isMenu ? 0.10 : 0.06),
          border: Border.all(
            color: tint.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(readerTapZoneIcon(action), size: 18, color: Colors.white),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Explicit page counter for the bottom toolbar pill ("3/22"), so the
/// indicator lives WITH the toolbar instead of only in the title pill's
/// subtitle at the top. Renders nothing for an empty chapter.
class ReaderPageCounter extends StatelessWidget {
  const ReaderPageCounter({
    super.key,
    required this.page,
    required this.total,
  });

  /// 1-based current page.
  final int page;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (total <= 0) return const SizedBox.shrink();
    final clamped = page.clamp(1, total);
    return Semantics(
      label: 'Page $clamped of $total',
      child: Text(
        '$clamped / $total',
        maxLines: 1,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
