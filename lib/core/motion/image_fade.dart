import 'package:flutter/material.dart';

import 'motion_system.dart';

/// A [frameBuilder] for [Image] that fades the picture in as it decodes, so
/// image-provider images (Aniyomi/Cloudflare sources, the hero) match the smooth
/// fade-in `CachedNetworkImage` already gives elsewhere — instead of popping in.
///
/// Already-cached images (loaded synchronously) show instantly, so scrolling
/// back over seen covers never flickers. So do all images under the motion
/// system's reduced plan (platform reduced motion or the Appearance
/// animation toggle off): the art is simply there, no fade widget mounted.
Widget imageFadeIn(
  BuildContext context,
  Widget child,
  int? frame,
  bool wasSynchronouslyLoaded,
) {
  if (wasSynchronouslyLoaded || hutatsuMotionReducedFor(context)) {
    return child;
  }
  return AnimatedOpacity(
    opacity: frame == null ? 0 : 1,
    duration: MotionDurations.standard,
    curve: MotionCurves.enter,
    child: child,
  );
}
