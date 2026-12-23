import 'package:flutter/material.dart';

import '../app_mode.dart';
import '../di/injector.dart';
import '../models/media_item.dart';
import '../prefs/animation_prefs.dart';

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

  /// Press feedback on a poster card (alias of [micro] value).
  static const Duration press = Duration(milliseconds: 120);

  /// Content switcher (shared-axis / fade-through).
  static const Duration switcher = Duration(milliseconds: 300);

  /// Detail page entering.
  static const Duration detailPage = Duration(milliseconds: 350);

  /// Detail page leaving (faster out than in).
  static const Duration pageReverse = Duration(milliseconds: 220);

  /// Per-card stagger step inside one reveal cascade.
  static const Duration revealStagger = Duration(milliseconds: 45);

  /// Featured carousel cinematic cross-fade.
  static const Duration carouselFade = Duration(milliseconds: 650);

  /// Featured carousel parallax page slide.
  static const Duration carouselSlide = Duration(milliseconds: 750);

  /// Featured carousel auto-advance period.
  static const Duration carouselPeriod = Duration(seconds: 5);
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

/// Resolved motion gate for one frame (ported from the duplicate
/// UR13 token system at wave-12 merge: one system only).
class MotionPolicy {
  const MotionPolicy({
    required this.reduced,
    required this.isTv,
  });

  /// OS `disableAnimations` or the in-app list-animation toggle is off.
  final bool reduced;

  /// TV form factor: weak GPUs, D-pad focus — decorative motion off.
  final bool isTv;

  factory MotionPolicy.resolve({
    required bool disableAnimations,
    required bool listAnimations,
    required bool isTv,
  }) => MotionPolicy(
    reduced: disableAnimations || !listAnimations,
    isTv: isTv,
  );

  /// Reads the live inputs. [AppMode] is read defensively so standalone
  /// widget tests without the injector still resolve (phone, motion on
  /// unless the OS/test says otherwise).
  factory MotionPolicy.of(BuildContext context) => MotionPolicy.resolve(
    disableAnimations: MediaQuery.disableAnimationsOf(context),
    listAnimations: AnimationPrefs.listAnimations,
    isTv: sl.isRegistered<AppMode>() && sl<AppMode>().isTv,
  );

  /// Any decorative animation may run at all.
  bool get animate => !reduced;

  /// Parallax / depth-scale while paging or collapsing: the first thing
  /// to drop on a weak TV and under reduced motion.
  bool get parallaxAllowed => !reduced && !isTv;

  /// Slow zoom (Ken-Burns) on hero art.
  bool get kenBurnsAllowed => !reduced && !isTv;

  /// Timed content rotation. Off under reduced motion (moving content
  /// the user did not ask for); kept on TV, where the slide is now
  /// parallax-free and the hero is the leanback showcase.
  bool get autoAdvanceAllowed => !reduced;

  /// Shared-element poster flight card → detail. Off on TV (focus and
  /// GPU) and under reduced motion.
  bool get sharedElementAllowed => !reduced && !isTv;

  /// [base] collapsed to zero under reduced motion.
  Duration duration(Duration base) => reduced ? Duration.zero : base;

  /// Image fade-in: zero on TV (existing behaviour) and reduced motion.
  Duration get imageFade =>
      (reduced || isTv) ? Duration.zero : MotionDurations.standard;

  /// Press scale for a poster card: no travel under reduced motion.
  double pressScale(bool pressed) => pressed && !reduced ? 0.97 : 1.0;

  /// Carousel depth scale for a page [offset] away from centre.
  double carouselScale(double offset) =>
      parallaxAllowed ? (1 - offset.abs() * 0.06).clamp(0.94, 1.0) : 1.0;

  /// Parallax offset handed to hero art, zeroed when not allowed.
  double parallaxOffset(double offset) =>
      parallaxAllowed ? offset.clamp(-1.0, 1.0) : 0;
}

/// Shared-element tag for [item]'s poster, or null when the item has no
/// stable identity to fly. Source + id: the same title from two sources
/// is two posters, never one flight.
String? posterHeroTagForItem(MediaItem? item) {
  if (item == null || item.id.isEmpty) return null;
  return 'poster:${item.sourceId}:${item.id}';
}

/// Poster art wrapped in a [Hero] only when the policy allows the flight
/// AND this instance wins the claim for [tag] inside its route.
///
/// The claim registry is what makes a default-on shared element safe:
/// the same title can sit in several rails of one screen, and two
/// Heroes with one tag in one route throw. First mounted instance in a
/// route claims the tag; later duplicates render plain. The detail
/// route is a different route, so its backdrop claims the same tag
/// there and the flight pairs card → detail. A duplicate that was
/// plain stays plain until it rebuilds after the claimant unmounts —
/// worst case is no flight, never a crash.
class SharedPoster extends StatefulWidget {
  const SharedPoster({super.key, required this.tag, required this.child});

  final String? tag;
  final Widget child;

  /// tag claims per route (route object identity; a sentinel stands in
  /// for route-less subtrees such as previews and widget tests).
  static final Map<Object, Set<String>> _claims = {};
  static final Object _noRoute = Object();

  @visibleForTesting
  static int get claimCountForTest =>
      _claims.values.fold(0, (sum, tags) => sum + tags.length);

  @override
  State<SharedPoster> createState() => _SharedPosterState();
}

class _SharedPosterState extends State<SharedPoster> {
  Object? _routeKey;
  String? _claimedTag;

  void _release() {
    final routeKey = _routeKey;
    final tag = _claimedTag;
    if (routeKey != null && tag != null) {
      final tags = SharedPoster._claims[routeKey];
      tags?.remove(tag);
      if (tags != null && tags.isEmpty) {
        SharedPoster._claims.remove(routeKey);
      }
    }
    _routeKey = null;
    _claimedTag = null;
  }

  bool _claim(BuildContext context) {
    final tag = widget.tag;
    if (tag == null || !MotionPolicy.of(context).sharedElementAllowed) {
      _release();
      return false;
    }
    final routeKey = ModalRoute.of(context) ?? SharedPoster._noRoute;
    if (_routeKey == routeKey && _claimedTag == tag) return true;
    _release();
    final tags = SharedPoster._claims.putIfAbsent(routeKey, () => <String>{});
    if (!tags.add(tag)) return false;
    _routeKey = routeKey;
    _claimedTag = tag;
    return true;
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_claim(context)) return widget.child;
    return Hero(
      tag: widget.tag!,
      // Fly the destination art (clean cover), not the card with its
      // badges/scrim/title, and vice versa on the way back.
      flightShuttleBuilder: (_, _, _, fromContext, toContext) =>
          (toContext.widget as Hero).child,
      child: widget.child,
    );
  }
}
