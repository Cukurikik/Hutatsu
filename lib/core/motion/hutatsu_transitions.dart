import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

/// Motion seam over pub.dev `animations` 2.2.0 (Material transitions).
///
/// Hutatsu already honours reduced motion screen by screen via
/// `MediaQuery.disableAnimationsOf`. This seam makes that the default
/// for the Material container/page transitions instead of something
/// every call site must remember:
///
/// - when the platform asks for reduced motion
///   (`disableAnimations`), the child is rendered directly — no
///   transition widget, no intermediate opacity/scale, nothing for a
///   screen reader or switch device to wait on;
/// - on TV (`isTv`), the child is also rendered directly. A D-pad
///   user moves focus, not a pointer: keeping the incoming child
///   mounted at full opacity with its focus node untouched means the
///   focus highlight never sits on a half-faded, scaled surface and
///   key events are never swallowed by a transition. Callers pass
///   the same `AppMode.isTv` flag the rest of the TV shell uses;
/// - otherwise the child transitions with the Material fade-through
///   (or shared-axis) pattern from the `animations` package.
///
/// The gate is fail-quiet, never fail-animated: an unknown TV flag
/// defaults to `false` only because phone is the non-TV default in
/// `AppMode`, while reduced motion is read from the platform on
/// every build and cannot be overridden back on by a caller.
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
    if (isTv || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return PageTransitionSwitcher(
      duration: duration,
      reverse: reverse,
      transitionBuilder: (child, primary, secondary) =>
          FadeThroughTransition(
            animation: primary,
            secondaryAnimation: secondary,
            child: child,
          ),
      child: child,
    );
  }
}

/// A route `transitionsBuilder` with the same rules as
/// [HutatsuTransitionSwitcher]: reduced motion or TV returns the
/// page untouched; otherwise a shared-axis (horizontal) transition.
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
    if (isTv || MediaQuery.disableAnimationsOf(context)) {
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
/// motion requested by the platform, or a TV/D-pad surface. Exposed
/// so call sites with their own animation controllers apply the
/// exact same rule instead of re-deriving it.
bool hutatsuMotionReduced(BuildContext context, {bool isTv = false}) =>
    isTv || MediaQuery.disableAnimationsOf(context);
