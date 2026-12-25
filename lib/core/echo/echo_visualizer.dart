/// Ambient playback visualizer for the Echo full player.
///
/// Honest scope: the playback backend exposes no PCM, FFT or
/// audio-level stream (checked against the media_kit
/// `PlayerStream` surface this app builds on — position,
/// duration, volume, rate, buffering, audio params and
/// bitrate, nothing level-like), so these bars do NOT react
/// to the actual audio and must never be described as doing
/// so. They are a deterministic ambient pattern derived from
/// a per-track seed and an animation phase: the same track
/// always shows the same pattern, the pattern moves only
/// while playback is playing, freezes where it is on pause,
/// and stands completely still when the platform asks for
/// reduced motion (`disableAnimations`). Nothing here reads
/// a stream URL, fetches anything, persists anything, or
/// logs the seed identity it was derived from.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Stable 32-bit FNV-1a seed for a track identity string.
///
/// Deliberately not [String.hashCode], whose value is not a
/// cross-run contract: the same track must draw the same
/// pattern on every launch. The identity itself is never
/// shown or stored — only this number reaches the painter.
int echoVisualizerSeed(String identity) {
  var hash = 0x811c9dc5;
  for (final unit in identity.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash;
}

/// Height of one bar as a fraction of the full height, in
/// `[0.12, 1.0]`.
///
/// Pure and deterministic in `(seed, bar, phase)`. [phase]
/// wraps over `[0, 1)` and every component completes a whole
/// number of cycles per loop, so the repeating animation is
/// seamless. This is an ambient pattern, not a measurement
/// of the audio — see the library doc.
double echoVisualizerBarHeight({
  required int seed,
  required int bar,
  required double phase,
}) {
  // Fail closed: a non-finite phase (broken animation value)
  // freezes at phase 0 instead of NaN clamping to full height.
  final safePhase = phase.isFinite ? phase : 0.0;
  final p = safePhase - safePhase.floorToDouble();
  final a = math.sin(
    2 * math.pi * (p * 2 + bar * 0.37 + (seed % 97) / 97),
  );
  final b = math.sin(
    2 * math.pi * (p * 3 - bar * 0.19 + ((seed >> 8) % 89) / 89),
  );
  final c = math.sin(
    2 * math.pi * (p * 5 + bar * 0.11 + ((seed >> 16) % 83) / 83),
  );
  final value = 0.52 + 0.26 * a + 0.14 * b + 0.08 * c;
  return value.clamp(0.12, 1.0).toDouble();
}

/// The visualizer bars. Animates only while [playing] and
/// reduced motion is off; otherwise the pattern freezes at
/// its current phase instead of jumping or disappearing.
class EchoVisualizer extends StatefulWidget {
  const EchoVisualizer({
    super.key,
    required this.seed,
    required this.playing,
    required this.color,
    this.barCount = 24,
    this.height = 64,
    this.semanticLabel,
  }) : assert(barCount > 0);

  final int seed;
  final bool playing;
  final Color color;
  final int barCount;
  final double height;

  /// Screen-reader label naming the surface. The bars
  /// themselves carry no information, so they are excluded
  /// from semantics and only this label is exposed.
  final String? semanticLabel;

  @override
  State<EchoVisualizer> createState() => _EchoVisualizerState();
}

class _EchoVisualizerState extends State<EchoVisualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  void _syncAnimation() {
    final animate =
        widget.playing && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
      // Freeze in place: pause and reduced motion stop the
      // pattern where it is, never reset it to zero.
      _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(EchoVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bars = AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        size: Size(double.infinity, widget.height),
        painter: EchoVisualizerPainter(
          seed: widget.seed,
          phase: _controller.value,
          color: widget.color,
          barCount: widget.barCount,
        ),
      ),
    );
    final label = widget.semanticLabel;
    if (label == null) return bars;
    return Semantics(
      container: true,
      label: label,
      child: ExcludeSemantics(child: bars),
    );
  }
}

/// Painter for [EchoVisualizer]; public so tests can read
/// the exact phase a frame was painted with.
class EchoVisualizerPainter extends CustomPainter {
  const EchoVisualizerPainter({
    required this.seed,
    required this.phase,
    required this.color,
    required this.barCount,
  });

  final int seed;
  final double phase;
  final Color color;
  final int barCount;

  @override
  void paint(Canvas canvas, Size size) {
    if (barCount <= 0 || size.width <= 0 || size.height <= 0) return;
    final slot = size.width / barCount;
    final barWidth = slot * 0.55;
    final paint = Paint()..color = color;
    for (var bar = 0; bar < barCount; bar++) {
      final fraction = echoVisualizerBarHeight(
        seed: seed,
        bar: bar,
        phase: phase,
      );
      final barHeight = size.height * fraction;
      final left = bar * slot + (slot - barWidth) / 2;
      final rect = Rect.fromLTWH(
        left,
        size.height - barHeight,
        barWidth,
        barHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(barWidth / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(EchoVisualizerPainter oldDelegate) =>
      seed != oldDelegate.seed ||
      phase != oldDelegate.phase ||
      color != oldDelegate.color ||
      barCount != oldDelegate.barCount;
}
