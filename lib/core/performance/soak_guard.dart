/// Long-session soak guard (P5): bounded, local-only memory-growth
/// detection for player / reader / Echo sessions that run for hours.
///
/// The guard keeps a fixed-size ring of samples (elapsed time, RSS
/// bytes, registered active-resource count). It never stores titles,
/// URLs, account ids, or any content, and nothing here is sent
/// anywhere: the summary is for the on-device diagnostic log only,
/// so a bug report from a long session can show whether memory grew
/// steadily (leak-shaped) or stayed flat (healthy), instead of
/// guessing from a single crash.
///
/// Verdict rules are deliberately conservative. A single spike (a
/// poster grid decoding, a chapter download) is not a leak; only a
/// sustained positive slope over at least [SoakGuard.minSpan] with
/// material total growth is flagged, and the strongest verdict also
/// requires the growth to be mostly monotonic, which is what an
/// undisposed controller/subscription/timer produces.
enum SoakVerdict {
  /// Not enough span or samples to judge yet.
  insufficient,

  /// Slope and growth are within healthy bounds.
  stable,

  /// Memory is growing faster than healthy, but the shape is not
  /// yet leak-like (short span, non-monotonic, or small total).
  growing,

  /// Sustained, mostly monotonic growth: an undisposed resource is
  /// the likely cause. This is a diagnostic signal, never a
  /// user-facing error and never a reason to kill a session.
  leakSuspected,
}

/// One soak sample. [elapsed] is monotonic process/session time,
/// never wall-clock, so clock changes cannot fake a slope.
class SoakSample {
  const SoakSample({
    required this.elapsed,
    required this.rssBytes,
    this.activeResources = 0,
  });

  final Duration elapsed;

  /// Resident set size in bytes, or 0 when the platform cannot
  /// report it (web). Zero samples are ignored by the slope math
  /// instead of dragging it to a fake negative growth.
  final int rssBytes;

  /// Count of registered live resources (subscriptions, timers,
  /// controllers) the caller can attribute, or 0 when unknown.
  final int activeResources;
}

class SoakGuard {
  SoakGuard({
    this.maxSamples = 720,
    this.minInterval = const Duration(seconds: 60),
  }) : assert(maxSamples >= 8),
       assert(minInterval > Duration.zero);

  /// Ring bound: 720 samples at the default 60 s throttle cover a
  /// 12-hour session; older samples are dropped, so the guard
  /// itself can never become the leak it is watching for.
  final int maxSamples;

  /// Samples closer together than this are ignored, so navigation
  /// bursts cannot flood the ring or skew the slope.
  final Duration minInterval;

  /// Minimum span before any verdict other than
  /// [SoakVerdict.insufficient]: warm-up growth in the first
  /// minutes of a session is normal cache filling, not a leak.
  static const Duration minSpan = Duration(minutes: 30);

  /// Slope above this (bytes/hour) is faster than healthy cache
  /// churn for a media session.
  static const double growingSlopeBytesPerHour = 8 * 1024 * 1024;

  /// Total growth that must also be present before flagging, so a
  /// steep-but-tiny slope on a small baseline stays stable.
  static const int growingTotalBytes = 16 * 1024 * 1024;

  /// Slope above this with mostly monotonic growth is leak-shaped.
  static const double leakSlopeBytesPerHour = 32 * 1024 * 1024;

  final List<SoakSample> _samples = <SoakSample>[];

  int get sampleCount => _samples.length;

  Duration get span => _samples.length < 2
      ? Duration.zero
      : _samples.last.elapsed - _samples.first.elapsed;

  /// Records a sample unless it is out of order or inside
  /// [minInterval] of the previous one. Returns whether it was kept.
  bool record(SoakSample sample) {
    if (_samples.isNotEmpty) {
      final gap = sample.elapsed - _samples.last.elapsed;
      if (gap < minInterval) return false;
    }
    _samples.add(sample);
    if (_samples.length > maxSamples) {
      _samples.removeRange(0, _samples.length - maxSamples);
    }
    return true;
  }

  void reset() => _samples.clear();

  List<SoakSample> get _rssSamples =>
      _samples.where((s) => s.rssBytes > 0).toList(growable: false);

  /// Least-squares RSS slope in bytes/hour, or null when there are
  /// fewer than two usable samples or no time span.
  double? get slopeBytesPerHour {
    final samples = _rssSamples;
    if (samples.length < 2) return null;
    final origin = samples.first.elapsed;
    var sumX = 0.0;
    var sumY = 0.0;
    for (final s in samples) {
      sumX += (s.elapsed - origin).inSeconds / 3600.0;
      sumY += s.rssBytes;
    }
    final meanX = sumX / samples.length;
    final meanY = sumY / samples.length;
    var numerator = 0.0;
    var denominator = 0.0;
    for (final s in samples) {
      final dx = (s.elapsed - origin).inSeconds / 3600.0 - meanX;
      numerator += dx * (s.rssBytes - meanY);
      denominator += dx * dx;
    }
    if (denominator == 0) return null;
    return numerator / denominator;
  }

  /// Net RSS growth first→last usable sample, in bytes.
  int get growthBytes {
    final samples = _rssSamples;
    if (samples.length < 2) return 0;
    return samples.last.rssBytes - samples.first.rssBytes;
  }

  /// Fraction of consecutive usable steps that grew. A leak grows
  /// in most steps; cache churn goes up and down.
  double get monotonicFraction {
    final samples = _rssSamples;
    if (samples.length < 2) return 0;
    var grew = 0;
    for (var i = 1; i < samples.length; i++) {
      if (samples[i].rssBytes > samples[i - 1].rssBytes) grew++;
    }
    return grew / (samples.length - 1);
  }

  /// Net registered-resource growth first→last sample. A positive
  /// count that never comes back down across session boundaries is
  /// the subscription/timer shape of a leak even when RSS is flat
  /// because the objects are small.
  int get resourceGrowth {
    if (_samples.length < 2) return 0;
    return _samples.last.activeResources - _samples.first.activeResources;
  }

  SoakVerdict get verdict {
    final slope = slopeBytesPerHour;
    if (slope == null || span < minSpan) return SoakVerdict.insufficient;
    if (slope <= growingSlopeBytesPerHour ||
        growthBytes < growingTotalBytes) {
      return SoakVerdict.stable;
    }
    if (slope > leakSlopeBytesPerHour && monotonicFraction >= 0.7) {
      return SoakVerdict.leakSuspected;
    }
    return SoakVerdict.growing;
  }

  /// Content-free summary for the diagnostic log / bug report.
  Map<String, Object?> summary() => <String, Object?>{
    'samples': sampleCount,
    'spanMinutes': span.inMinutes,
    'growthMiB': (growthBytes / (1024 * 1024)).toStringAsFixed(1),
    'slopeMiBPerHour': slopeBytesPerHour == null
        ? null
        : (slopeBytesPerHour! / (1024 * 1024)).toStringAsFixed(2),
    'monotonic': monotonicFraction.toStringAsFixed(2),
    'resourceGrowth': resourceGrowth,
    'verdict': verdict.name,
  };
}
