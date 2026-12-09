import 'package:flutter/material.dart';

/// The owner logo artwork as the splash: the crescent moon + katana + Z
/// artwork the owner chose (9 Des 2026) as Hutatsu's definitive logo.
///
/// The artwork is shown as an image, not drawn: the vector mark it replaces
/// (HutatsuMark, deleted with its geometry - the paths live in git history)
/// could be thrown and cut in, but a photograph-like JPEG cannot. What
/// survives of the old choreography is the entrance - the artwork fades in
/// and settles from just under full scale - driven by [progress] exactly as
/// before, so callers do not change.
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

  /// The owner logo artwork. Registered in `pubspec.yaml` (flutter assets).
  static const String artworkAsset = 'assets/brand/hutatsu-logo-artwork.jpg';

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
