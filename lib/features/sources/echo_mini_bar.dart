import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/echo/echo_player.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../l10n/l10n.dart';

/// Shared Echo mini-bar (pilihan 18): the same bar on the
/// Echo screen, catalog, detail and radio surfaces, driven
/// by the singleton [EchoPlayer]. Live radio shows a LIVE
/// chip instead of a seek slider — seek is inert for live.
class EchoMiniBar extends StatefulWidget {
  const EchoMiniBar({super.key});

  @override
  State<EchoMiniBar> createState() => _EchoMiniBarState();
}

class _EchoMiniBarState extends State<EchoMiniBar> {
  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  /// Drag position while the user scrubs: the seek itself
  /// fires once, on release, not on every drag tick.
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<EchoPlayer>()) return const SizedBox.shrink();
    final player = sl<EchoPlayer>();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();
        final duration = player.duration;
        final position = player.position;
        return Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          style: AppText.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          track.artistLine,
                          style: AppText.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (player.isLive)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Chip(
                        label: Text(context.l10n.live),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  _control(
                    context,
                    Icons.skip_previous_rounded,
                    () => player.previous(),
                  ),
                  _control(
                    context,
                    player.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    () => player.toggle(),
                  ),
                  _control(
                    context,
                    Icons.skip_next_rounded,
                    () => player.next(),
                  ),
                  _control(context, Icons.stop_rounded, () => player.stop()),
                ],
              ),
              if (!player.isLive && duration > Duration.zero)
                // On TV the slider must not take D-pad focus:
                // left/right would scrub instead of moving
                // focus between the transport controls, with
                // no visible focus ring. Seek stays available
                // by touch and via the media session.
                Focus(
                  canRequestFocus: !_isTv,
                  skipTraversal: _isTv,
                  child: Slider(
                    value:
                        _dragValue ??
                        position.inMilliseconds
                            .clamp(0, duration.inMilliseconds)
                            .toDouble(),
                    max: duration.inMilliseconds.toDouble(),
                    onChanged: (value) =>
                        setState(() => _dragValue = value),
                    onChangeEnd: (value) {
                      setState(() => _dragValue = null);
                      player.seek(
                        Duration(milliseconds: value.round()),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _control(BuildContext context, IconData icon, VoidCallback onTap) {
    if (_isTv) {
      return TvFocusable(
        onTap: onTap,
        borderRadius: 24,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: AppColors.textPrimary),
        ),
      );
    }
    return IconButton(icon: Icon(icon), onPressed: onTap);
  }
}
