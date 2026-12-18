import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

import 'animation_prefs.dart';

/// Which Material motion pattern a [MotionSwitcher] uses when its child
/// changes. Mirrors the `animations` package patterns Hutatsu actually
/// wants; deliberately not a re-export of the whole package surface.
enum MotionPattern {
  /// Forward/backward navigation on the x-axis (wizard steps, intro →
  /// account). Pair with [MotionSwitcher.reverse] when going back.
  sharedAxisHorizontal,

  /// Forward/backward navigation on the y-axis (stepper-style flows).
  sharedAxisVertical,

  /// Unrelated content swapping in place (tab bodies, filter results).
  fadeThrough,
}

/// Page/content switcher built on the `animations` package
/// (PageTransitionSwitcher + SharedAxis/FadeThrough), gated the same way
/// the rest of Hutatsu motion is:
///
/// * `MediaQuery.disableAnimationsOf` (OS reduced-motion / animator
///   duration scale 0) → the new child renders immediately, no switcher,
///   no animation controller at all.
/// * [AnimationPrefs.listAnimations] off (the in-app Appearance toggle)
///   → same instant swap.
///
/// Children must carry distinct [Key]s (or distinct types) for a switch to
/// be detected, exactly like [AnimatedSwitcher]. Focus is untouched: the
/// outgoing child stays mounted only for the transition duration, so a
/// D-pad focus node inside it is never kept alive past the swap, and with
/// animations disabled there is never a second mounted copy to steal or
/// duplicate focus/semantics.
class MotionSwitcher extends StatelessWidget {
  const MotionSwitcher({
    super.key,
    required this.child,
    this.pattern = MotionPattern.sharedAxisHorizontal,
    this.reverse = false,
    this.duration = const Duration(milliseconds: 300),
    this.layoutBuilder,
  });

  final Widget child;
  final MotionPattern pattern;

  /// Shared-axis direction: false = moving forward, true = moving back.
  /// Ignored by [MotionPattern.fadeThrough].
  final bool reverse;

  final Duration duration;

  /// Defaults to the package layout (stacked, centered). Pass an expand
  /// stack when the child must fill its parent, as onboarding does.
  final PageTransitionSwitcherLayoutBuilder? layoutBuilder;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) ||
        !AnimationPrefs.listAnimations) {
      return child;
    }
    return PageTransitionSwitcher(
      duration: duration,
      reverse: reverse,
      layoutBuilder:
          layoutBuilder ?? PageTransitionSwitcher.defaultLayoutBuilder,
      transitionBuilder: (child, primary, secondary) {
        return switch (pattern) {
          MotionPattern.sharedAxisHorizontal => SharedAxisTransition(
              animation: primary,
              secondaryAnimation: secondary,
              transitionType: SharedAxisTransitionType.horizontal,
              child: child,
            ),
          MotionPattern.sharedAxisVertical => SharedAxisTransition(
              animation: primary,
              secondaryAnimation: secondary,
              transitionType: SharedAxisTransitionType.vertical,
              child: child,
            ),
          MotionPattern.fadeThrough => FadeThroughTransition(
              animation: primary,
              secondaryAnimation: secondary,
              child: child,
            ),
        };
      },
      child: child,
    );
  }
}
