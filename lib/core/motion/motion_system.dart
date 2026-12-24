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
      // AppMode is the live TV truth (MotionPolicy.of reads it the
      // same way): a caller that does not pass isTv must not mount
      // a Hero flight on TV just because it forgot the flag.
      isTv: isTv ||
          (sl.isRegistered<AppMode>() && sl<AppMode>().isTv),
    );

/// True when transitions must be skipped in this [context].
bool hutatsuMotionReducedFor(BuildContext context, {bool isTv = false}) =>
    hutatsuMotionPlan(context, isTv: isTv) == MotionPlan.reduced;

/// The duration a token resolves to under [plan]: reduced motion
/// collapses every duration to [MotionDurations.instant] so an
/// `Animated*` widget lands on its final state in the first frame
/// instead of being removed from the tree (which would lose state).
Duration motionDuration(Duration token, MotionPlan plan) =>
    // A negative token is corrupt, not a fast animation: an
    // Animated widget handed a negative duration asserts. It
    // collapses to instant, exactly as reduced motion does.
    plan == MotionPlan.reduced || token.isNegative
        ? MotionDurations.instant
        : token;

/// Parallax offset for a page [offset] pages from centre (-1..1).
/// Reduced motion pins it to zero: the artwork sits still even while
/// the user swipes, so nothing drifts behind the text.
double parallaxForOffset(double offset, MotionPlan plan) =>
    // A non-finite offset is a corrupt page report, not a full
    // page away: clamp would launder NaN/Infinity into an
    // extreme 1.0 parallax. Stay centred, as reduced motion does.
    plan == MotionPlan.reduced || !offset.isFinite
        ? 0
        : offset.clamp(-1.0, 1.0);

/// Depth scale paired with [parallaxForOffset]: 1 at centre, 0.94 a
/// full page away, and exactly 1 under reduced motion.
double parallaxScaleForOffset(double offset, MotionPlan plan) =>
    plan == MotionPlan.reduced || !offset.isFinite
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
/// A control or bidi/format character in a Hero identity is
/// corrupt provider data, not an identity: a tag carrying one
/// (U+202E override, U+2066 isolate, U+200B zero-width, an
/// internal U+FEFF) can never pair card and detail reliably,
/// so it fails closed exactly like a blank identity. Plain
/// tags pass unchanged.
bool _hasControlChar(String value) => value.runes.any(
      (c) =>
          c < 0x20 ||
          c == 0x7f ||
          // Every Unicode format character (general category Cf),
          // not only the bidi/zero-width subset: a soft hyphen,
          // ZWNJ/ZWJ, a deprecated format char or an astral tag
          // char in an identity is just as invisible, so two
          // visually identical tags could claim different flights.
          // Runes, not code units, so astral Cf cannot slip past
          // as a surrogate pair.
          c == 0x00ad ||
          (c >= 0x0600 && c <= 0x0605) ||
          c == 0x061c ||
          c == 0x06dd ||
          c == 0x070f ||
          (c >= 0x0890 && c <= 0x0891) ||
          c == 0x08e2 ||
          c == 0x180e ||
          // Mongolian free variation selectors are default-
          // ignorable, exactly like the variation selectors
          // below and the vowel separator above: they render
          // as nothing on their own, so two visually identical
          // tags could claim different flights.
          (c >= 0x180b && c <= 0x180d) ||
          c == 0x180f ||
          (c >= 0x200b && c <= 0x200f) ||
          (c >= 0x202a && c <= 0x202e) ||
          (c >= 0x2060 && c <= 0x2064) ||
          // U+2065 is unassigned, wedged between the format
          // ranges above and below: it renders as nothing and
          // is no identity either.
          c == 0x2065 ||
          (c >= 0x2066 && c <= 0x206f) ||
          c == 0xfeff ||
          (c >= 0xfff9 && c <= 0xfffb) ||
          c == 0x110bd ||
          c == 0x110cd ||
          (c >= 0x13430 && c <= 0x1343f) ||
          (c >= 0x1bca0 && c <= 0x1bca3) ||
          (c >= 0x1d173 && c <= 0x1d17a) ||
          c == 0xe0001 ||
          (c >= 0xe0020 && c <= 0xe007f) ||
          // Invisible filler/blank characters outside Cf are the
          // same corrupt identity: Hangul fillers, braille blank,
          // Khmer inherent vowels, halfwidth filler and the
          // combining grapheme joiner render as nothing, so two
          // visually identical tags could claim different flights.
          // Line/paragraph separators are line breaks, not
          // identity, exactly like the C0 newline above. A lone
          // surrogate is not a character at all (runes surface it
          // raw); a real astral character is one rune above
          // 0xFFFF and passes.
          c == 0x034f ||
          c == 0x115f ||
          c == 0x1160 ||
          c == 0x17b4 ||
          c == 0x17b5 ||
          c == 0x2028 ||
          c == 0x2029 ||
          c == 0x2800 ||
          c == 0x3164 ||
          c == 0xffa0 ||
          (c >= 0xd800 && c <= 0xdfff) ||
          // C1 controls are controls exactly like C0/DEL above,
          // the object replacement char is a placeholder for an
          // embedded object, and noncharacters (U+FDD0-U+FDEF
          // plus U+nFFFE/U+nFFFF in every plane) are permanently
          // unassigned: none of them is an identity a card and a
          // detail page could pair on.
          (c >= 0x80 && c <= 0x9f) ||
          c == 0xfffc ||
          // The replacement character is where undecodable
          // provider bytes landed, not an identity a card and
          // a detail page could pair on.
          c == 0xfffd ||
          (c >= 0xfdd0 && c <= 0xfdef) ||
          (c & 0xfffe) == 0xfffe ||
          // Variation selectors (U+FE00-U+FE0F plus the astral
          // U+E0100-U+E01EF) render as nothing on their own:
          // two visually identical tags differing only by a
          // selector could claim different flights, so the
          // identity fails closed exactly like the filler above.
          (c >= 0xfe00 && c <= 0xfe0f) ||
          (c >= 0xe0100 && c <= 0xe01ef) ||
          // Unassigned wedges between blocked ranges render as
          // nothing and are no identity either, exactly like
          // U+2065 above: the specials block below the
          // interlinear anchors/object replacement, and the
          // tag block around the language tag and tag chars.
          (c >= 0xfff0 && c <= 0xfff8) ||
          c == 0xe0000 ||
          (c >= 0xe0002 && c <= 0xe001f) ||
          // The remaining unassigned tag-plane wedges, between
          // the tag characters and the CJK variation selectors
          // and above them, render as nothing exactly like the
          // wedges above: no identity either.
          (c >= 0xe0080 && c <= 0xe00ff) ||
          (c >= 0xe01f0 && c <= 0xe0fff) ||
          // Private-use characters (BMP U+E000-U+F8FF plus the
          // supplementary planes U+F0000-U+FFFFD and
          // U+100000-U+10FFFD) have no assigned meaning or
          // glyph: what one font draws, another leaves blank,
          // so a provider id or surface carrying one is not a
          // stable identity a card and a detail page could
          // pair on. Nothing in the app mints them.
          (c >= 0xe000 && c <= 0xf8ff) ||
          (c >= 0xf0000 && c <= 0xffffd) ||
          (c >= 0x100000 && c <= 0x10fffd),
    );

bool _hasOddRegionalIndicatorRun(String value) {
  var run = 0;
  for (final rune in value.runes) {
    if (rune >= 0x1f1e6 && rune <= 0x1f1ff) {
      run++;
    } else {
      if (run.isOdd) return true;
      run = 0;
    }
  }
  return run.isOdd;
}

bool _hasBaselessMark(String value) {
  var hasBase = false;
  for (final rune in value.runes) {
    if (rune == 0x20 || rune == 0x09) {
      hasBase = false;
      continue;
    }
    final isMark = (rune >= 0x0300 && rune <= 0x036F) ||
        (rune >= 0x1AB0 && rune <= 0x1AFF) ||
        (rune >= 0x1DC0 && rune <= 0x1DFF) ||
        (rune >= 0x20D0 && rune <= 0x20FF) ||
        (rune >= 0xFE20 && rune <= 0xFE2F) ||
        (rune >= 0x1F3FB && rune <= 0x1F3FF);
    if (isMark) {
      if (!hasBase) return true;
      continue;
    }
    hasBase = true;
  }
  return false;
}

String? posterHeroTag({required String surface, required String? id}) {
  final cleanSurface = surface.trim();
  final cleanId = id?.trim() ?? '';
  if (cleanSurface.isEmpty || cleanId.isEmpty) return null;
  if (_hasControlChar(cleanSurface) || _hasControlChar(cleanId)) {
    return null;
  }
  // A regional indicator is only meaningful in a pair (a flag):
  // an odd-length run is corrupt provider data, exactly like the
  // control/format identity above, and cannot pair card and
  // detail reliably. Whole flag pairs pass unchanged.
  if (_hasOddRegionalIndicatorRun(cleanSurface) ||
      _hasOddRegionalIndicatorRun(cleanId)) {
    return null;
  }
  // A combining mark, skin-tone modifier or keycap is only
  // meaningful on a preceding base: standing alone (or after a
  // space) it is corrupt provider data, exactly like the odd
  // regional-indicator run above. Based forms pass unchanged.
  if (_hasBaselessMark(cleanSurface) || _hasBaselessMark(cleanId)) {
    return null;
  }
  // Escape '%' then ':' inside each part: unescaped, surface
  // 'a:b' + id 'c' and surface 'a' + id 'b:c' produce the same
  // tag, so two different posters would claim one Hero. Plain
  // parts without '%' or ':' keep the exact historical format.
  String escape(String part) =>
      part.replaceAll('%', '%25').replaceAll(':', '%3A');
  return 'poster:${escape(cleanSurface)}:${escape(cleanId)}';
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
    final rawTag = this.tag;
    // A blank string tag is no identity, exactly like the null
    // posterHeroTag returns for a blank part: mounting a Hero
    // with tag '' lets unrelated posters claim one flight. A
    // padded string tag is the plain tag (posterHeroTag trims
    // its parts): mounting ' x ' would miss the plain-tagged
    // destination and never fly.
    final tag = rawTag is String ? rawTag.trim() : rawTag;
    // A direct string tag is held to the same identity rule as
    // posterHeroTag: an odd regional-indicator run or a baseless
    // mark/skin/keycap is corrupt, not a flight identity.
    if (tag == null ||
        (tag is String &&
            (tag.isEmpty ||
                _hasControlChar(tag) ||
                _hasOddRegionalIndicatorRun(tag) ||
                _hasBaselessMark(tag))) ||
        hutatsuMotionReducedFor(context, isTv: isTv)) {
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

  /// Any decorative animation may run at all. Off on TV, where
  /// every decorative getter below is already off (parallax,
  /// ken-burns, flight, press, fade): a caller reading only this
  /// gate must not animate decoratively on TV. Timed rotation is
  /// the one TV exception and reads [autoAdvanceAllowed], not
  /// this.
  bool get animate => !reduced && !isTv;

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

  /// [base] collapsed to zero under reduced motion and on TV,
  /// where decorative motion is off (fade, parallax, flight and
  /// press alike); timed rotation is the one TV exception and
  /// does not read this.
  Duration duration(Duration base) =>
      // Negative base collapses to zero, as in [motionDuration]:
      // corrupt input must not reach an Animated widget.
      (reduced || isTv || base.isNegative) ? Duration.zero : base;

  /// Image fade-in: zero on TV (existing behaviour) and reduced motion.
  Duration get imageFade =>
      (reduced || isTv) ? Duration.zero : MotionDurations.standard;

  /// Press scale for a poster card: no travel under reduced
  /// motion or on TV, where the D-pad focus must stay put.
  double pressScale(bool pressed) =>
      pressed && !reduced && !isTv ? 0.97 : 1.0;

  /// Carousel depth scale for a page [offset] away from centre.
  /// Delegates to [parallaxScaleForOffset] so a non-finite offset
  /// stays centred at scale 1 instead of clamping into the
  /// extreme 0.94, exactly as the free function does.
  double carouselScale(double offset) => parallaxAllowed
      ? parallaxScaleForOffset(offset, MotionPlan.full)
      : 1.0;

  /// Parallax offset handed to hero art, zeroed when not allowed.
  /// Delegates to [parallaxForOffset] so a non-finite offset stays
  /// centred instead of clamping into a full-page parallax.
  double parallaxOffset(double offset) =>
      parallaxAllowed ? parallaxForOffset(offset, MotionPlan.full) : 0;
}

/// Shared-element tag for [item]'s poster, or null when the item has no
/// stable identity to fly. Source + id: the same title from two sources
/// is two posters, never one flight.
String? posterHeroTagForItem(MediaItem? item) {
  if (item == null) return null;
  // Delegate to posterHeroTag so a blank source/id gets no tag
  // and a padded identity produces the plain tag: the item path
  // used to mint 'poster::42' / 'poster: anilist : 42 ', which
  // could claim a Hero with no identity or miss its detail pair.
  return posterHeroTag(surface: item.sourceId.value, id: item.id.value);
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
    // Padded tag is the plain tag: claim and fly under the
    // trimmed identity, or a padded duplicate and its plain
    // twin would both claim and mount duplicate Heroes.
    final tag = widget.tag?.trim();
    // Blank or control-carrying tag: no identity, no Hero, no
    // claim (see PosterHero).
    if (tag == null ||
        tag.isEmpty ||
        _hasControlChar(tag) ||
        _hasOddRegionalIndicatorRun(tag) ||
        _hasBaselessMark(tag) ||
        !MotionPolicy.of(context).sharedElementAllowed) {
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
      tag: _claimedTag!,
      // Fly the destination art (clean cover), not the card with its
      // badges/scrim/title, and vice versa on the way back.
      flightShuttleBuilder: (_, _, _, fromContext, toContext) =>
          (toContext.widget as Hero).child,
      child: widget.child,
    );
  }
}
