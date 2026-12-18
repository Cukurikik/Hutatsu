import 'package:dpad/dpad.dart';
import 'package:flutter/widgets.dart';

/// A TV navigation region with focus memory, backed by `dpad` 3.3.0
/// (MIT, fluttercandies).
///
/// Hutatsu deliberately does NOT install the package's global `Dpad.wrap`
/// root: the app already owns its focus visuals, OK/long-press handling,
/// semantics, back behaviour and text-field caret rules through
/// TvFocusable and friends, and replacing the traversal policy
/// app-wide would put the rail/tab focus memory at risk. Only the
/// region semantics are adopted, and only on surfaces split into
/// sibling areas (a header strip over a poster grid), where they buy
/// something the geometric default cannot:
///
/// * beam-based directional traversal inside the region, so focus does
///   not jump lanes or skip rows on offset layouts;
/// * region-first movement, so a press prefers the current area before
///   anything geometrically closer outside it;
/// * focus memory on re-entry ([DpadEnterBehavior.restore]): leaving
///   the grid for the header and pressing back down returns to the
///   poster that was focused, not the geometrically nearest one.
///
/// Edges always [DpadEdgeBehavior.leave]: a region here must never trap
/// the remote — the shell rail, the header and pushed routes stay
/// reachable exactly as before. Text fields stay bare (never wrapped
/// in a focusable), so caret movement is untouched.
///
/// The remembered state is a weak reference to the focused node plus
/// its last rectangle — no titles, ids or profile data — so it cannot
/// leak content across Kids/incognito/profile switches; at worst a
/// rebuilt list restores focus to the item nearest the old position,
/// and what is in that list is still decided by the usual
/// fail-closed gates upstream. Keys are namespaced and must stay
/// stable and bounded, like any cache key.
class TvDpadRegion extends StatelessWidget {
  const TvDpadRegion({
    super.key,
    required this.memoryKey,
    required this.child,
    this.debugLabel,
  });

  /// Stable, bounded identity for this region's focus memory, e.g.
  /// `see-all/grid`. Namespaced with `hutatsu/` before it reaches the
  /// package, so app keys can never collide with another consumer.
  final String memoryKey;

  final Widget child;

  /// Label shown in focus debug output.
  final String? debugLabel;

  /// Drops the persistent remembered focus for [memoryKey], or for
  /// every region when it is null, so the next time that region is
  /// created entry starts from the nearest item again. A region that
  /// is already on screen keeps its in-session memory until it is
  /// disposed — this clears what survives a rebuild, not the live
  /// state. For tests and hard resets (e.g. profile switch).
  static void clearMemory([String? memoryKey]) {
    DpadRegionState.clearPersistentMemory(
      memoryKey == null ? null : 'hutatsu/$memoryKey',
    );
  }

  @override
  Widget build(BuildContext context) {
    return DpadRegion(
      memoryKey: 'hutatsu/$memoryKey',
      enter: DpadEnterBehavior.restore,
      horizontalEdge: DpadEdgeBehavior.leave,
      verticalEdge: DpadEdgeBehavior.leave,
      debugLabel: debugLabel ?? memoryKey,
      // The traversal policy also reveals plain (non-package) focus
      // nodes after moving focus. TvFocusable already reveals itself
      // centered over 200ms with Curves.ease, so the theme is pinned
      // to exactly that: the policy's reveal then targets the same
      // offset instead of overriding the centering with a
      // nearest-edge scroll. No package focus effects are adopted.
      child: DpadTheme(
        data: const DpadThemeData(
          effects: [],
          scrollDuration: Duration(milliseconds: 200),
          scrollCurve: Curves.ease,
          scrollAlignment: DpadRevealAlignment.center,
        ),
        child: child,
      ),
    );
  }
}
