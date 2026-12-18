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
/// * [isTv] (TV / D-pad surface) → same instant swap, so focus never
///   sits on a half-faded surface and keys are never swallowed.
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
    this.isTv = false,
    this.duration = const Duration(milliseconds: 300),
    this.layoutBuilder,
  });

  final Widget child;
  final MotionPattern pattern;

  /// Shared-axis direction: false = moving forward, true = moving back.
  /// Ignored by [MotionPattern.fadeThrough].
  final bool reverse;

  /// True on TV / D-pad surfaces: render [child] with no transition
  /// so focus stays put and visible.
  final bool isTv;

  final Duration duration;

  /// Defaults to the package layout (stacked, centered). Pass an expand
  /// stack when the child must fill its parent, as onboarding does.
  final PageTransitionSwitcherLayoutBuilder? layoutBuilder;

  @override
  Widget build(BuildContext context) {
    if (isTv ||
        MediaQuery.disableAnimationsOf(context) ||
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

/// Fade-through switcher with the TV/reduced-motion rules above.
///
/// Thin named entry point over [MotionSwitcher] (the single
/// `animations` seam in this file): [isTv] or platform reduced motion
/// renders [child] directly — no transition widget, focus node
/// untouched — otherwise the Material fade-through pattern runs.
/// The gate is fail-quiet, never fail-animated: reduced motion is
/// read from the platform on every build and cannot be overridden
/// back on by a caller.
class HutatsuTransitionSwitcher extends StatelessWidget {
  const HutatsuTransitionSwitcher({
    super.key,
    required this.child,
    this.isTv = false,
    this.duration = const Duration(milliseconds: 300),
    this.reverse = false,
  });

  /// The current child. Give each logical page a distinct [Key] so
  /// the switcher can tell pages apart (same contract as
  /// [PageTransitionSwitcher]).
  final Widget child;

  /// True on TV / D-pad surfaces: render [child] with no transition
  /// so focus stays put and visible.
  final bool isTv;

  final Duration duration;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    return MotionSwitcher(
      pattern: MotionPattern.fadeThrough,
      isTv: isTv,
      duration: duration,
      reverse: reverse,
      child: child,
    );
  }
}

/// A route `transitionsBuilder` with the same rules as
/// [MotionSwitcher]: reduced motion, TV, or the in-app animation
/// toggle off returns the page untouched; otherwise a shared-axis
/// (horizontal) transition.
///
/// Usage:
/// ```dart
/// PageRouteBuilder(
///   pageBuilder: ...,
///   transitionsBuilder: hutatsuSharedAxisTransitions(isTv: isTv),
/// )
/// ```
Widget Function(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
)
hutatsuSharedAxisTransitions({bool isTv = false}) {
  return (context, animation, secondaryAnimation, child) {
    if (hutatsuMotionReduced(context, isTv: isTv)) {
      return child;
    }
    return SharedAxisTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      transitionType: SharedAxisTransitionType.horizontal,
      child: child,
    );
  };
}

/// True when transitions must be skipped in this [context]: reduced
/// motion requested by the platform, a TV/D-pad surface, or the
/// in-app animation toggle off. Exposed so call sites with their own
/// animation controllers apply the exact same rule instead of
/// re-deriving it.
bool hutatsuMotionReduced(BuildContext context, {bool isTv = false}) =>
    isTv ||
    MediaQuery.disableAnimationsOf(context) ||
    !AnimationPrefs.listAnimations;
