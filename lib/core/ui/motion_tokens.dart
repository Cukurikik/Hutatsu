import 'package:flutter/material.dart';

import '../app_mode.dart';
import '../di/injector.dart';
import '../models/media_item.dart';
import 'animation_prefs.dart';

/// UR13 — one motion system for Hutatsu.
///
/// Before this, durations were scattered literals (120/180/220/250/300/
/// 350/380/650/750ms …) and each surface invented its own reduced-motion
/// gate: [MotionSwitcher] honoured the OS setting, the reveal and the
/// featured carousel did not, and nothing kept parallax/depth-scale off
/// weak TVs. Tokens below keep the exact values surfaces already used
/// (no visual change on a normal phone); [MotionPolicy] is the single
/// gate every motion surface reads.
abstract final class MotionDurations {
  /// No animation at all (reduced motion / weak TV image fades).
  static const Duration instant = Duration.zero;

  /// Press feedback on a poster card.
  static const Duration press = Duration(milliseconds: 120);

  /// Small fades (title art, chips).
  static const Duration fast = Duration(milliseconds: 180);

  /// Image fade-in + page dots; the workhorse settle.
  static const Duration standard = Duration(milliseconds: 250);

  /// Content switcher (shared-axis / fade-through).
  static const Duration switcher = Duration(milliseconds: 300);

  /// Detail page entering.
  static const Duration page = Duration(milliseconds: 350);

  /// Detail page leaving (faster out than in, as before).
  static const Duration pageReverse = Duration(milliseconds: 220);

  /// List/grid card entrance.
  static const Duration reveal = Duration(milliseconds: 380);

  /// Per-card stagger step inside one reveal cascade.
  static const Duration revealStagger = Duration(milliseconds: 45);

  /// Featured carousel cinematic cross-fade.
  static const Duration carouselFade = Duration(milliseconds: 650);

  /// Featured carousel parallax page slide.
  static const Duration carouselSlide = Duration(milliseconds: 750);

  /// Featured carousel auto-advance period.
  static const Duration carouselPeriod = Duration(seconds: 5);
}

/// Resolved motion gate for one frame: OS reduced-motion, the in-app
/// Appearance toggle and weak-TV limits folded into plain booleans so
/// surfaces never re-derive (or forget) a condition.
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
String? posterHeroTag(MediaItem? item) {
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
