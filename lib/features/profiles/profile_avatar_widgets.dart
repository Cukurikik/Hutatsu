import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../core/profiles/viewer_profile_avatar.dart';
import '../../core/theme/app_colors.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Katana slash behind the chosen avatar. Blade-shaped cuts sweep through, a
/// flash lands where they cross, and a ring spreads out. A fresh slash (mirrored
/// every other time, slightly different angle) repeats every [cycleMs] for as
/// long as the profile takes to load. Drawn in code, so it is sharp on any
/// screen and needs no download.
class AvatarKatanaSlash extends CustomPainter {
  const AvatarKatanaSlash({
    required this.elapsedMs,
    required this.color,
    required this.avatarRadius,
  });

  final double elapsedMs;
  final Color color;
  final double avatarRadius;

  static const cycleMs = 760.0;

  // (angle, length, width, delay, sideways offset) in 360pt design units.
  static const _cuts = <(double, double, double, double, double)>[
    (-0.62, 440, 9, 0.00, 0),
    (math.pi - 0.12, 440, 9, 0.10, 0),
    (0.06, 400, 6, 0.20, 0),
    (-0.95, 300, 3.2, 0.05, 34),
    (-0.30, 320, 3.2, 0.15, -40),
    (math.pi - 0.80, 300, 3, 0.22, 30),
    (0.35, 260, 2.4, 0.28, -26),
  ];

  static double _ease(double x) => 1 - math.pow(1 - x, 3).toDouble();

  @override
  void paint(Canvas canvas, Size size) {
    final q = elapsedMs / cycleMs;
    final cycle = q.floor();
    final t = q - cycle;
    final u = size.shortestSide / 360;
    final center = size.center(Offset.zero);
    final random = math.Random(cycle * 13 + 1);
    final flip = cycle.isOdd;
    final jitter = (random.nextDouble() - 0.5) * 0.35;
    final fadeAll = 1 - ((t - 0.62) / 0.38).clamp(0.0, 1.0);

    for (final c in _cuts) {
      final angle = (flip ? math.pi - c.$1 : c.$1) + jitter;
      final head = _ease(((t - c.$4) / 0.26).clamp(0.0, 1.0));
      final tail = _ease(((t - c.$4 - 0.10) / 0.5).clamp(0.0, 1.0));
      if (head <= 0) continue;
      final length = c.$2 * u;
      final width = c.$3 * u;
      final dir = Offset(math.cos(angle), math.sin(angle));
      final side = Offset(-dir.dy, dir.dx);
      final origin = center + side * (c.$5 * u);
      final from = -length / 2 + tail * length * 0.85;
      final to = -length / 2 + head * length;
      if (to <= from) continue;

      // Thin at both ends, full in the middle, a little fatter at the head.
      const steps = 28;
      final top = <Offset>[];
      final bottom = <Offset>[];
      for (var i = 0; i <= steps; i++) {
        final k = i / steps;
        final p = origin + dir * (from + (to - from) * k);
        final half =
            width /
            2 *
            math.pow(math.sin(math.pi * k), 0.7) *
            (0.55 + 0.45 * k);
        top.add(p + side * half);
        bottom.add(p - side * half);
      }
      final path = Path()..moveTo(top.first.dx, top.first.dy);
      for (final p in top) {
        path.lineTo(p.dx, p.dy);
      }
      for (final p in bottom.reversed) {
        path.lineTo(p.dx, p.dy);
      }
      path.close();
      // Soft glow underneath, bright white blade on top.
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.9 * fadeAll)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * u),
      );
      canvas.drawPath(
        path,
        Paint()..color = Colors.white.withValues(alpha: fadeAll),
      );
    }

    // Flash where the cuts cross.
    final flash = (1 - (t - 0.18).abs() / 0.16).clamp(0.0, 1.0);
    if (flash > 0) {
      final radius = 170 * u;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            radius,
            [
              Colors.white.withValues(alpha: 0.85 * flash),
              color.withValues(alpha: 0.35 * flash),
              color.withValues(alpha: 0),
            ],
            [0, 0.35, 1],
          ),
      );
    }

    // Shockwave ring.
    final ringT = ((t - 0.12) / 0.6).clamp(0.0, 1.0);
    if (ringT > 0) {
      canvas.drawCircle(
        center,
        avatarRadius + 6 + _ease(ringT) * 170 * u,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1 - ringT) * 3.5 + 0.5
          ..color = color.withValues(alpha: 0.8 * (1 - ringT)),
      );
    }
  }

  @override
  bool shouldRepaint(AvatarKatanaSlash oldDelegate) =>
      elapsedMs != oldDelegate.elapsedMs || color != oldDelegate.color;
}

const profileAvatarOutline = CircleBorder(
  side: BorderSide(color: Color(0xFF2B3137), width: 2.8),
);

class ProfileAvatarTapTarget extends StatefulWidget {
  const ProfileAvatarTapTarget({
    super.key,
    required this.profileId,
    required this.diameter,
    required this.fill,
    required this.shape,
    required this.onTap,
    required this.child,
  });

  final ProfileId profileId;
  final double diameter;
  final Color fill;
  final ShapeBorder shape;
  final Future<void> Function() onTap;
  final Widget child;

  @override
  State<ProfileAvatarTapTarget> createState() =>
      ProfileAvatarTapTargetState();
}

class ProfileAvatarTapTargetState extends State<ProfileAvatarTapTarget>
    with SingleTickerProviderStateMixin {
  final faceKey = GlobalKey();
  late final AnimationController _controller;
  late final Animation<double> _scale;
  TickerFuture? _releaseAnimation;
  bool _activating = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.94), weight: 25),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.94,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 75,
      ),
    ]).animate(_controller);
  }

  Future<void> runSelection() async {
    if (_activating) return;
    _activating = true;
    _releaseAnimation ??= _controller.forward();
    try {
      await widget.onTap();
    } finally {
      _releaseAnimation = null;
      _activating = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.diameter,
    child: Listener(
      onPointerDown: (_) {
        if (!_activating) {
          _releaseAnimation = null;
          _controller.animateTo(
            0.25,
            duration: const Duration(milliseconds: 65),
            curve: Curves.easeOutCubic,
          );
        }
      },
      onPointerUp: (_) {
        if (!_activating) _releaseAnimation ??= _controller.forward();
      },
      onPointerCancel: (_) {
        _releaseAnimation = null;
        if (!_activating) {
          _controller.animateBack(
            0,
            duration: const Duration(milliseconds: 100),
            curve: Curves.easeOutCubic,
          );
        }
      },
      child: ScaleTransition(
        key: ValueKey('profile-avatar-${widget.profileId}'),
        scale: _scale,
        child: Hero(
          key: faceKey,
          tag: viewerProfileHeroTag(widget.profileId),
          curve: Curves.linear,
          flightShuttleBuilder: (_, _, _, fromHeroContext, _) => FittedBox(
            key: const ValueKey('profile-flight-avatar'),
            fit: BoxFit.contain,
            child: (fromHeroContext.widget as Hero).child,
          ),
          child: Material(
            key: ValueKey('profile-avatar-fill-${widget.profileId}'),
            color: widget.fill,
            shape: widget.shape,
            clipBehavior: Clip.antiAlias,
            child: InkResponse(
              key: ValueKey('profile-avatar-ink-${widget.profileId}'),
              containedInkWell: true,
              highlightShape: BoxShape.circle,
              customBorder: widget.shape,
              radius: widget.diameter / 2,
              splashColor: AppColors.textPrimary.withValues(alpha: 0.28),
              highlightColor: AppColors.textPrimary.withValues(alpha: 0.10),
              onTap: runSelection,
              child: SizedBox.square(
                dimension: widget.diameter,
                child: Center(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
