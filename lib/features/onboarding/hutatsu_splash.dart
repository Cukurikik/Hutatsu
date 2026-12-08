import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/brand/hutatsu_mark.dart';

/// The mark being cut into existence: the play triangle is revealed in the
/// cut's wake burning red, then cools to its orange→red gradient as the
/// slash lands.
///
/// Drawn rather than played back from frames. The paths are already geometry
/// ([HutatsuMark]) and the glow is a `MaskFilter.blur` on the same draw call,
/// so there is no sprite sheet in the APK and no `saveLayer` for the glow —
/// the blur rides along with the fill.
///
/// This replaces `BankaiSplash`/`BankaiPainter` (crescent/blade/slash). The
/// choreography is the same — reveal behind the cut, slash last, glint —
/// minus the blade throw, which has no counterpart in the new mark.
///
/// Reduced motion: this widget animates whatever [progress] it is given.
/// Callers that own the controller ([SplashScreen]) pass `1.0` when
/// `MediaQuery.disableAnimationsOf(context)` is true, so the finished mark
/// appears at once instead of animating.
class HutatsuSplash extends StatelessWidget {
  const HutatsuSplash({super.key, required this.progress, this.size = 220, this.slashColor});

  /// 0 → nothing drawn, 1 → the finished mark. Drive it with a controller.
  final double progress;
  final double size;

  /// The slash's fill. When null, resolved from the theme: white on a dark
  /// background, the SVG's own navy ([HutatsuMark.slashDark]) on a light
  /// one. The SVG's navy is nearly invisible on the app's dark splash
  /// background (#0B0B0F), so it must never be used there blindly.
  final Color? slashColor;

  @override
  Widget build(BuildContext context) {
    final slash =
        slashColor ??
        (Theme.of(context).brightness == Brightness.dark
            ? Colors.white
            : HutatsuMark.slashDark);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: HutatsuPainter(progress, slash)),
    );
  }
}

double _ease(double t) => 1 - math.pow(1 - t, 3).toDouble();
double _seg(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);

/// Public so it can be driven straight from a PictureRecorder in tests —
/// pumping this through a RepaintBoundary and calling toImage() hangs the test
/// binding.
class HutatsuPainter extends CustomPainter {
  HutatsuPainter(this.t, [this.slashColor = Colors.white]);

  final double t;

  /// The slash's fill, resolved by [HutatsuSplash] from the theme.
  /// Defaults to white: the splash background is dark.
  final Color slashColor;

  /// The energy colour. Deliberately the gradient's own red rather than a
  /// dimmer "ember" — the brighter burn is what reads at splash size.
  static const Color _energy = HutatsuMark.playGradientEnd;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / HutatsuMark.side;
    canvas.save();
    canvas.scale(s);

    final cut = _ease(_seg(t, 0.05, 0.55));
    final heat = 1 - _ease(_seg(t, 0.52, 0.98));
    final rad = math.pi * HutatsuMark.slashAngleDeg / 180.0;

    // The gradient is the SVG's own (diagonal across the triangle's bounds,
    // object bounding box), so the drawn triangle matches hutatsu-mark.svg.
    final gradientPaint = Paint()
      ..shader =
          const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              HutatsuMark.playGradientStart,
              HutatsuMark.playGradientEnd,
            ],
          ).createShader(HutatsuMark.play.getBounds());

    // ── the play triangle, revealed behind the cut ─────────────────────────
    if (cut > 0) {
      canvas.save();
      _clipWake(canvas, cut, rad);
      if (heat > 0.02) {
        canvas.drawPath(
          HutatsuMark.play,
          Paint()
            ..color = _energy.withValues(alpha: (0.35 + 0.5 * heat).clamp(0, 1))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 + 26 * heat),
        );
      }
      canvas.drawPath(HutatsuMark.play, gradientPaint);
      canvas.restore();
    }

    // ── the slash: last in, and the last thing still glowing ───────────────
    final sp = _ease(_seg(t, 0.28, 0.66));
    if (sp > 0) {
      canvas.save();
      _clipWake(canvas, sp, rad);
      final flare = 1 - _ease(_seg(t, 0.5, 1.0));
      if (flare > 0.02) {
        canvas.drawPath(
          HutatsuMark.slash,
          Paint()
            ..color = slashColor.withValues(
              alpha: (0.4 + 0.5 * flare).clamp(0, 1),
            )
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 + 20 * flare),
        );
      }
      canvas.drawPath(HutatsuMark.slash, Paint()..color = slashColor);
      canvas.restore();
    }

    // ── the impact: a glint along the cut, not a full-frame wash ───────────
    final f = 1 - (_seg(t, 0.45, 0.70) * 2 - 1).abs();
    if (f > 0.01) {
      canvas.save();
      canvas.translate(HutatsuMark.side / 2, HutatsuMark.side / 2);
      canvas.rotate(rad);
      canvas.drawRect(
        const Rect.fromLTRB(-700, -40, 700, 40),
        Paint()
          ..color = const Color(0xFFFFE6E6).withValues(alpha: 0.22 * f * f)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
      );
      canvas.restore();
    }

    canvas.restore();
  }

  /// Clip to everything the cut has already passed — a half-plane whose edge is
  /// perpendicular to the slash, sweeping along it.
  void _clipWake(Canvas canvas, double p, double rad) {
    canvas.translate(HutatsuMark.side / 2, HutatsuMark.side / 2);
    canvas.rotate(rad);
    // Starts fully behind the mark and ends fully past it, so p maps the whole
    // sweep rather than clipping early at the corners.
    final edge = -620 + 1240 * p;
    canvas.clipRect(Rect.fromLTRB(-700, -700, edge, 700));
    canvas.rotate(-rad);
    canvas.translate(-HutatsuMark.side / 2, -HutatsuMark.side / 2);
  }

  @override
  bool shouldRepaint(HutatsuPainter old) =>
      old.t != t || old.slashColor != slashColor;
}
