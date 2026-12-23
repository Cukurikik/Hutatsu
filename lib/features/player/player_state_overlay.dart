import 'package:flutter/material.dart';

/// Fullscreen player state (finding streams / torrent buffering / error)
/// with a visible Back affordance.
///
/// Before P0 RB4 isi ulang 5 these states replaced the whole screen with
/// a spinner or an error + "Try again" and no visible way out: the only
/// exit was the system back gesture/button, which a TV remote user (and
/// anyone whose resolve hangs) cannot discover from the screen itself.
/// The button is autofocused so D-pad lands on it, and it is a real
/// [IconButton] so touch, D-pad OK and semantics all work.
class PlayerStateOverlay extends StatelessWidget {
  const PlayerStateOverlay({
    super.key,
    required this.child,
    required this.onBack,
    this.backLabel = 'Back',
  });

  final Widget child;
  final VoidCallback onBack;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Material(
                color: Colors.black.withValues(alpha: 0.5),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                  key: const ValueKey('player-state-back'),
                  autofocus: true,
                  tooltip: backLabel,
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: onBack,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
