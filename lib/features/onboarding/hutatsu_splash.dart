import 'package:flutter/material.dart';

/// The one Hutatsu logo as the splash: the crescent moon + katana master
/// mark (assets/brand/hutatsu-mark.svg), the same mark Home, the launcher,
/// the TV banner, the picker, iOS and web wear (ronde R-B1). Shown as the
/// rendered PNG of that master; tool/generate_brand_assets.py regenerates
/// every surface from the single SVG so they cannot drift apart.
///
/// What survives of the old choreography is the entrance - the mark fades
/// in and settles from just under full scale - driven by [progress]
/// exactly as before, so callers do not change.
///
/// Reduced motion: this widget animates whatever [progress] it is given.
/// Callers that own the controller ([SplashScreen]) pass `1.0` when
/// `MediaQuery.disableAnimationsOf(context)` is true, so the finished
/// artwork appears at once instead of animating.
class HutatsuSplash extends StatelessWidget {
  const HutatsuSplash({super.key, required this.progress, this.size = 220});

  /// 0 → nothing shown, 1 → the finished artwork. Drive it with a controller.
  final double progress;
  final double size;

  /// Rendered master mark. Registered in `pubspec.yaml` (flutter assets).
  static const String artworkAsset = 'assets/brand/hutatsu-mark.png';

  @override
  Widget build(BuildContext context) {
    final t = progress.clamp(0.0, 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: Opacity(
        opacity: _ease(_seg(t, 0.0, 0.55)),
        child: Transform.scale(
          scale: 0.96 + 0.04 * _ease(t),
          child: Image.asset(
            artworkAsset,
            fit: BoxFit.contain,
            semanticLabel: 'Hutatsu logo',
          ),
        ),
      ),
    );
  }
}

double _ease(double t) => 1 - (1 - t) * (1 - t) * (1 - t);
double _seg(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);
