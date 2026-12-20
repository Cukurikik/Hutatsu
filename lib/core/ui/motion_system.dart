import 'package:flutter/material.dart';

import 'animation_prefs.dart';

/// The one motion system (UR13): every transition duration and curve in
/// core UI comes from these tokens, and every animated surface asks
/// [motionPlanFor] / [hutatsuMotionPlan] whether it may move at all,
/// instead of re-deriving the rule (or, as several surfaces did,
/// forgetting one of its inputs).
///
/// The tokens deliberately keep the values the app already settled on
/// per surface (poster fade 250, page switch 300, card reveal 380,
/// cinematic hero 650, parallax hero slide 750) — unifying the system
/// must not silently retime screens nobody asked to change. New code
/// picks the nearest token; it does not invent a new millisecond count.
abstract final class MotionDurations {
  /// No animation at all: reduced motion, TV, or the toggle off.
  static const Duration instant = Duration.zero;

  /// Press feedback and other micro-interactions.
  static const Duration micro = Duration(milliseconds: 120);

  /// Small state changes (chips, badges, toggles).
  static const Duration fast = Duration(milliseconds: 180);

  /// The default settle: image fades, dots, sheets.
  static const Duration standard = Duration(milliseconds: 250);

  /// Page/content switches (shared-axis, fade-through).
  static const Duration page = Duration(milliseconds: 300);

  /// List/grid card entrance.
  static const Duration reveal = Duration(milliseconds: 380);

  /// Cinematic hero cross-fade.
  static const Duration cinematic = Duration(milliseconds: 650);

  /// Parallax hero slide between banners.
  static const Duration heroSlide = Duration(milliseconds: 750);

  /// Per-item step of the card-entrance cascade.
  static const Duration staggerStep = Duration(milliseconds: 45);
}

/// The curves paired with [MotionDurations]. Entering content eases
/// out, leaving content eases in, movement that both enters and
/// leaves uses the emphasized pair.
abstract final class MotionCurves {
  static const Curve enter = Curves.easeOut;
  static const Curve exit = Curves.easeIn;
  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubic;
}

/// Whether a surface may animate. There is deliberately no middle
/// tier that still moves a little: reduced motion means the content
/// is simply there — no parallax, no auto-advance, no hero flight,
/// no entrance cascade.
enum MotionPlan { full, reduced }

/// The single reduced-motion rule for the whole app. Any one input
/// reduces: the platform asked for reduced motion
/// (`MediaQuery.disableAnimations`), the user turned animations off
/// in Appearance ([AnimationPrefs.listAnimations]), or the surface
/// is TV / D-pad, where a half-faded or sliding surface loses the
/// focus the remote is pointing at and weak TV GPUs pay for every
/// parallax frame. Fail-quiet, never fail-animated: a caller cannot
/// override another input back on.
MotionPlan motionPlanFor({
  required bool disableAnimations,
  required bool listAnimations,
  bool isTv = false,
}) =>
    (disableAnimations || !listAnimations || isTv)
        ? MotionPlan.reduced
        : MotionPlan.full;

/// [motionPlanFor] read from the live tree: platform reduced motion
/// from [context], the Appearance toggle from [AnimationPrefs].
MotionPlan hutatsuMotionPlan(BuildContext context, {bool isTv = false}) =>
    motionPlanFor(
      disableAnimations: MediaQuery.disableAnimationsOf(context),
      listAnimations: AnimationPrefs.listAnimations,
      isTv: isTv,
    );

/// True when transitions must be skipped in this [context].
bool hutatsuMotionReducedFor(BuildContext context, {bool isTv = false}) =>
    hutatsuMotionPlan(context, isTv: isTv) == MotionPlan.reduced;

/// The duration a token resolves to under [plan]: reduced motion
/// collapses every duration to [MotionDurations.instant] so an
/// `Animated*` widget lands on its final state in the first frame
/// instead of being removed from the tree (which would lose state).
Duration motionDuration(Duration token, MotionPlan plan) =>
    plan == MotionPlan.reduced ? MotionDurations.instant : token;

/// Parallax offset for a page [offset] pages from centre (-1..1).
/// Reduced motion pins it to zero: the artwork sits still even while
/// the user swipes, so nothing drifts behind the text.
double parallaxForOffset(double offset, MotionPlan plan) =>
    plan == MotionPlan.reduced ? 0 : offset.clamp(-1.0, 1.0);

/// Depth scale paired with [parallaxForOffset]: 1 at centre, 0.94 a
/// full page away, and exactly 1 under reduced motion.
double parallaxScaleForOffset(double offset, MotionPlan plan) =>
    plan == MotionPlan.reduced
        ? 1
        : (1 - offset.abs().clamp(0.0, 1.0) * 0.06).clamp(0.94, 1.0);

/// Whether a carousel may rotate on its own. Auto-advance is motion
/// the user did not ask for, so reduced motion stops it outright;
/// manual swiping still works, it just does not parallax.
bool autoAdvanceAllowed(MotionPlan plan) => plan == MotionPlan.full;

/// The shared-element tag for a poster on [surface] showing title
/// [id], or null when either part is missing — a poster with no
/// stable identity gets no flight rather than a guessed tag that
/// could collide with another title's. The surface is part of the
/// tag so the same title in two rails on one screen never produces
/// duplicate Hero tags.
String? posterHeroTag({required String surface, required String? id}) {
  final cleanSurface = surface.trim();
  final cleanId = id?.trim() ?? '';
  if (cleanSurface.isEmpty || cleanId.isEmpty) return null;
  return 'poster:$cleanSurface:$cleanId';
}

/// A poster shared-element (Hero) flight under the motion system:
/// the flight only exists when the plan is full and [tag] is
/// non-null. Under reduced motion, on TV, or with animations off,
/// [child] renders plainly — no Hero is mounted, so a route push
/// can never start a flight the user asked not to see, and the
/// destination (which uses the same widget) agrees by construction.
class PosterHero extends StatelessWidget {
  const PosterHero({
    super.key,
    required this.tag,
    required this.child,
    this.isTv = false,
  });

  /// From [posterHeroTag] (or an existing stable tag object).
  /// Null disables the flight.
  final Object? tag;
  final Widget child;

  /// True on TV / D-pad surfaces: no flight, focus stays put.
  final bool isTv;

  @override
  Widget build(BuildContext context) {
    final tag = this.tag;
    if (tag == null || hutatsuMotionReducedFor(context, isTv: isTv)) {
      return child;
    }
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      // Keep the source poster's decoded image for the whole flight
      // instead of flashing the destination's placeholder.
      flightShuttleBuilder: (_, _, direction, from, to) =>
          ((direction == HeroFlightDirection.push ? from : to).widget
                  as Hero)
              .child,
      child: child,
    );
  }
}
