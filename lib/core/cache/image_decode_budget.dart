/// Decode-size and performance budgets for image-heavy surfaces (B10).
///
/// One pure, testable home for the numbers that used to be re-derived at
/// each call site: how wide an image may decode for the size it is shown
/// at, how much decoded memory that costs, how large the in-memory image
/// cache may grow for a given device, and what counts as a janky frame.
///
/// Decode widths are bucketed, not exact per-pixel: a card whose cell
/// width moves by a few logical pixels (rotation, foldable posture,
/// window resize) must reuse the same decoded variant instead of
/// decoding and caching a fresh near-identical bitmap. Buckets only
/// ever round up, so quality never drops below the display need, and
/// every surface has a hard cap so a huge source (4K backdrop used as a
/// thumbnail) cannot decode at source size.
enum ImageSurface {
  /// Poster/cover cards in rails and grids.
  cover(maxDecodeWidth: 960),

  /// Full-bleed hero/banner artwork.
  banner(maxDecodeWidth: 1920),

  /// Title logos over artwork.
  logo(maxDecodeWidth: 800),

  /// Cast/profile avatars.
  avatar(maxDecodeWidth: 384),

  /// Detail-page artwork shown larger than a card.
  detail(maxDecodeWidth: 1600);

  const ImageSurface({required this.maxDecodeWidth});

  /// Hard ceiling on decoded width in physical pixels for this surface.
  final int maxDecodeWidth;
}

/// Stable decode-width buckets in physical pixels, ascending.
const List<int> kDecodeWidthBuckets = [
  96,
  128,
  160,
  192,
  256,
  320,
  384,
  480,
  560,
  640,
  720,
  800,
  960,
  1080,
  1280,
  1600,
  1920,
];

/// Bucketed decode width for an image shown [logicalWidth] logical
/// pixels wide at [devicePixelRatio], capped per [surface].
///
/// Returns null when the geometry is unknown or invalid (non-finite or
/// non-positive) so callers omit the decode hint instead of guessing a
/// size that could decode far too small or far too large.
int? decodeWidthFor({
  required double logicalWidth,
  required double devicePixelRatio,
  required ImageSurface surface,
}) {
  if (!logicalWidth.isFinite || !devicePixelRatio.isFinite) return null;
  if (logicalWidth <= 0 || devicePixelRatio <= 0) return null;
  final need = (logicalWidth * devicePixelRatio).ceil();
  final capped = need > surface.maxDecodeWidth
      ? surface.maxDecodeWidth
      : need;
  for (final bucket in kDecodeWidthBuckets) {
    if (bucket >= capped) return bucket;
  }
  return surface.maxDecodeWidth;
}

/// Estimated decoded bitmap size: width x height x 4 bytes (RGBA8888).
/// This is the base bitmap only, not total process/GPU memory.
int decodedBytes(int width, int height) {
  if (width <= 0 || height <= 0) return 0;
  return width * height * 4;
}

/// In-memory image-cache budget in MB for a device with [ramMb] MB of
/// RAM: about 2% of RAM, kept between 80 and 200. Unknown RAM (null or
/// non-positive) gets the 80 MB floor — no answer is not permission to
/// take more memory. This is the single source for the boot-time cap.
int imageCacheBudgetMbForRamMb(int? ramMb) {
  if (ramMb == null || ramMb <= 0) return 80;
  return (ramMb * 0.02).round().clamp(80, 200);
}

/// Entry-count ceiling paired with [imageCacheBudgetMbForRamMb]: the
/// byte ceiling alone lets lots of small images pile up.
int imageCacheMaxEntriesForBudgetMb(int budgetMb) =>
    budgetMb >= 120 ? 600 : 300;

/// Disk image-cache bounds. The default manager (non-TV) ships
/// 200 objects / 30 days from flutter_cache_manager; the Apple TV
/// manager is explicit at 400 objects / 14 days because its metadata
/// store lives in Caches. Both are bounded; neither may grow without
/// limit, and clearing goes through MediaCache which empties both.
abstract final class ImageDiskCacheBudget {
  static const int defaultMaxObjects = 200;
  static const Duration defaultStalePeriod = Duration(days: 30);
  static const int tvMaxObjects = 400;
  static const Duration tvStalePeriod = Duration(days: 14);
}

/// Frame/startup budgets, as measurable thresholds rather than claims.
/// Device verification (profile build, real hardware) is still required
/// before calling any surface inside budget; these constants define
/// what "inside" means so measurements are comparable across rounds.
abstract final class PerfBudgets {
  /// One 60 Hz frame. Longer than this is a dropped frame.
  static const Duration frameBudget = Duration(microseconds: 16700);

  /// Beyond this a hitch is user-visible even mid-scroll.
  static const Duration severeFrame = Duration(milliseconds: 50);

  /// At most this share of frames may exceed [frameBudget] in a
  /// measured scroll/navigation scenario.
  static const double maxJankRate = 0.05;

  /// Startup trace is only meaningful inside this window after process
  /// start (mirrors PerformanceMonitor.startupTraceWindow); a gate that
  /// opens later would report sign-in time as startup time.
  static const Duration startupTraceWindow = Duration(seconds: 60);
}

/// Summary of measured frame durations against [PerfBudgets].
class FrameSummary {
  const FrameSummary({
    required this.frames,
    required this.jankyFrames,
    required this.severeFrames,
    required this.p95,
    required this.worst,
  });

  final int frames;
  final int jankyFrames;
  final int severeFrames;
  final Duration p95;
  final Duration worst;

  double get jankRate => frames == 0 ? 0 : jankyFrames / frames;

  /// Inside budget only with evidence: no frames measured is not a pass.
  bool get withinBudget =>
      frames > 0 && jankRate <= PerfBudgets.maxJankRate && severeFrames == 0;
}

/// Classify measured frame [durations] (e.g. from FrameTiming totals in
/// a profile build) into a [FrameSummary]. Pure so the classification
/// is regression-tested without a device.
FrameSummary summarizeFrames(List<Duration> durations) {
  if (durations.isEmpty) {
    return const FrameSummary(
      frames: 0,
      jankyFrames: 0,
      severeFrames: 0,
      p95: Duration.zero,
      worst: Duration.zero,
    );
  }
  final sorted = [...durations]..sort();
  var janky = 0;
  var severe = 0;
  for (final d in sorted) {
    if (d > PerfBudgets.frameBudget) janky++;
    if (d > PerfBudgets.severeFrame) severe++;
  }
  final p95Index = (sorted.length * 0.95).ceil() - 1;
  return FrameSummary(
    frames: sorted.length,
    jankyFrames: janky,
    severeFrames: severe,
    p95: sorted[p95Index.clamp(0, sorted.length - 1)],
    worst: sorted.last,
  );
}
