/// A–B repeat for the phone player: loop one chosen stretch of the current
/// episode (a song, a scene, a line being learned) without touching resume,
/// history or any persisted state. Session-only by design — the range lives
/// in memory, is bound to one episode index, and is dropped on episode
/// change, so Kids/incognito sessions record nothing and a range can never
/// leak into another title.
library;

/// Where the A–B control is in its three-tap cycle.
enum AbRepeatPhase { off, aSet, active }

/// Immutable A–B range state. All transitions return a new value; invalid
/// input returns the unchanged state (fail-closed, never a half range).
class AbRepeat {
  const AbRepeat({
    this.phase = AbRepeatPhase.off,
    this.start = Duration.zero,
    this.end = Duration.zero,
    this.episodeIndex = -1,
    this.loops = 0,
  });

  final AbRepeatPhase phase;
  final Duration start;
  final Duration end;

  /// Episode this range belongs to; -1 = none. A position tick for any other
  /// index must never loop.
  final int episodeIndex;

  /// Completed loops this session (shown in the sheet, never persisted).
  final int loops;

  static const AbRepeat off = AbRepeat();

  /// Shortest loop allowed. Below this the seek-back would thrash the
  /// decoder and the position stream could not reliably land inside.
  static const Duration minGap = Duration(seconds: 1);

  /// Longest loop allowed (a whole episode is what autoplay-next is for).
  static const Duration maxGap = Duration(minutes: 30);

  /// Overshoot past B still treated as reaching B. Beyond this the viewer
  /// seeked there on purpose.
  static const Duration seekTolerance = Duration(seconds: 5);

  bool get isActive => phase == AbRepeatPhase.active;

  /// True when playback is far past B: the repeat should disarm rather
  /// than fight a deliberate seek.
  bool shouldDisarm(Duration position, int index) =>
      isActive && index == episodeIndex && position > end + seekTolerance;
  bool get hasStart => phase != AbRepeatPhase.off;

  Duration get length => isActive ? end - start : Duration.zero;

  /// First tap: remember [position] as A for [index]. A position at/after a
  /// known [duration] is rejected (nothing left to loop).
  AbRepeat setStart(Duration position, int index, {Duration? duration}) {
    if (index < 0 || position < Duration.zero) return this;
    if (duration != null &&
        duration > Duration.zero &&
        position >= duration) {
      return this;
    }
    return AbRepeat(
      phase: AbRepeatPhase.aSet,
      start: position,
      episodeIndex: index,
    );
  }

  /// Second tap: close the range at [position]. Rejected (state unchanged)
  /// when there is no A, the episode changed, the gap is under [minGap] or
  /// over [maxGap], or B sits past a known [duration] (clamped instead when
  /// the clamp still leaves a valid gap).
  AbRepeat setEnd(Duration position, int index, {Duration? duration}) {
    if (phase != AbRepeatPhase.aSet || index != episodeIndex) return this;
    // Tapped before A (rewound while arming): restart A here instead of
    // leaving the control stuck rejecting every B.
    if (position < start) return setStart(position, index, duration: duration);
    var b = position;
    if (duration != null && duration > Duration.zero && b > duration) {
      b = duration;
    }
    final gap = b - start;
    if (gap < minGap || gap > maxGap) return this;
    return AbRepeat(
      phase: AbRepeatPhase.active,
      start: start,
      end: b,
      episodeIndex: episodeIndex,
    );
  }

  AbRepeat clear() => off;

  /// Episode changed (or the player closed): the range dies with it.
  AbRepeat forEpisode(int index) =>
      episodeIndex == index ? this : off;

  /// Position tick decision: returns the seek target when [position] has
  /// reached B while playing episode [index], else null. A small overshoot
  /// tolerance keeps a coarse position stream from skipping past B between
  /// ticks; seeking far beyond B (a deliberate user seek) also loops back,
  /// which is the point of an armed repeat — clearing is one tap away.
  Duration? loopTarget(Duration position, int index, {required bool playing}) {
    if (!isActive || !playing || index != episodeIndex) return null;
    if (position < end) return null;
    // Far past B is a deliberate seek, not a tick overshoot: do not yank
    // the viewer back. The controller disarms on this (see shouldDisarm).
    if (position > end + seekTolerance) return null;
    return start;
  }

  AbRepeat countedLoop() => AbRepeat(
    phase: phase,
    start: start,
    end: end,
    episodeIndex: episodeIndex,
    loops: loops + 1,
  );

  /// Marker fractions in [0, 1] for the seek bar; empty when off or the
  /// duration is unknown.
  List<double> markerFractions(Duration duration) {
    if (!hasStart || duration <= Duration.zero) return const [];
    final total = duration.inMilliseconds;
    double frac(Duration d) =>
        (d.inMilliseconds / total).clamp(0.0, 1.0);
    return [frac(start), if (isActive) frac(end)];
  }

  @override
  bool operator ==(Object other) =>
      other is AbRepeat &&
      other.phase == phase &&
      other.start == start &&
      other.end == end &&
      other.episodeIndex == episodeIndex &&
      other.loops == loops;

  @override
  int get hashCode =>
      Object.hash(phase, start, end, episodeIndex, loops);
}
