import 'package:flutter/animation.dart';

/// One motion system for the whole app (UR13).
///
/// Durations and curves used to be invented per widget (200/220/240/250/
/// 260/280/300/380 ms all over lib/), and two shared surfaces — the list
/// entrance and the image fade — ignored the system "disable animations"
/// setting entirely. Everything shared now resolves through these tokens:
///
/// * [resolve] is the single reduce-motion gate: reduced motion means
///   [Duration.zero], never a shorter-but-still-moving animation.
/// * Weak devices (TV boxes) cap any duration at [weakDeviceCap] so a
///   long entrance cannot jank a low-end GPU, and never get parallax.
/// * [stagger] caps the cascade so a long list never accumulates lag.
///
/// Values keep the timings the app already shipped with where a surface
/// was already tuned (entrance 380 ms, image fade 250 ms); the tokens
/// name them instead of silently retiming tuned surfaces.
class MotionTokens {
  const MotionTokens._();

  /// Press feedback, chip toggles.
  static const Duration micro = Duration(milliseconds: 120);

  /// Fades and small state changes.
  static const Duration short = Duration(milliseconds: 200);

  /// Image fade-in as a picture decodes.
  static const Duration imageFade = Duration(milliseconds: 250);

  /// Sheets, dialogs, page-level state changes.
  static const Duration medium = Duration(milliseconds: 300);

  /// List/grid card entrance (the tuned RevealItem timing).
  static const Duration entrance = Duration(milliseconds: 380);

  /// Shared-element (poster Hero) flight.
  static const Duration hero = Duration(milliseconds: 450);

  /// Longest duration a weak device (TV) is ever asked to animate.
  static const Duration weakDeviceCap = Duration(milliseconds: 200);

  /// Default curve for entrances and state changes.
  static const Curve standard = Curves.easeOutCubic;

  /// Opacity-only changes.
  static const Curve fade = Curves.easeOut;

  /// Exits accelerate away instead of easing out.
  static const Curve exit = Curves.easeInCubic;

  /// The one gate every shared animation resolves through.
  ///
  /// Reduced motion returns [Duration.zero] (instant, no movement at
  /// all). A weak device caps the duration at [weakDeviceCap]. Anything
  /// else keeps the tuned [base] timing unchanged.
  static Duration resolve(
    Duration base, {
    required bool reduceMotion,
    bool weakDevice = false,
  }) {
    // A negative base is corrupt, not a fast animation: an Animated
    // widget handed a negative duration asserts. It collapses to
    // zero, exactly as reduced motion does (and as the sibling
    // motionDuration / MotionPolicy.duration gates already do).
    if (reduceMotion || base.isNegative) return Duration.zero;
    if (weakDevice && base > weakDeviceCap) return weakDeviceCap;
    return base;
  }

  /// Cascade delay for the [index]-th item of an entrance.
  ///
  /// Normal: 45 ms steps across a screenful of eight, then wraps, so the
  /// wave stays continuous without accumulating lag down a long list.
  /// Reduced motion: no delay at all. Weak device: half steps.
  static Duration stagger(
    int index, {
    required bool reduceMotion,
    bool weakDevice = false,
  }) {
    if (reduceMotion || index <= 0) return Duration.zero;
    final step = weakDevice ? 20 : 45;
    return Duration(milliseconds: step * (index % 8));
  }

  /// Whether a list/grid entrance may animate at all. The user's own
  /// list-animation toggle, TV, and the system reduce-motion setting all
  /// veto it — previously the system setting was ignored here.
  static bool entranceAllowed({
    required bool listAnimations,
    required bool isTv,
    required bool reduceMotion,
  }) =>
      listAnimations && !isTv && !reduceMotion;

  /// Parallax is decorative travel: never under reduced motion, and
  /// never on TV where the GPU budget goes to the video surface.
  static bool parallaxAllowed({
    required bool reduceMotion,
    required bool isTv,
  }) =>
      !reduceMotion && !isTv;
}
