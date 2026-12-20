import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/echo/echo_player.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../l10n/l10n.dart';
import 'echo_lyrics_sheet.dart';
import 'echo_player_screen.dart';
import '../tts/system_tts.dart';

/// Shared Echo mini-bar (pilihan 18): the same bar on the
/// Echo screen, catalog, detail and radio surfaces, driven
/// by the singleton [EchoPlayer]. Live radio shows a LIVE
/// chip instead of a seek slider — seek is inert for live.
class EchoMiniBar extends StatefulWidget {
  const EchoMiniBar({super.key, this.onLyrics});

  /// Lyrics toggle (ronde 77), wired only by the Echo
  /// sources screen that owns the lyrics panel; catalog
  /// surfaces show no lyrics button.
  final VoidCallback? onLyrics;

  @override
  State<EchoMiniBar> createState() => _EchoMiniBarState();
}

class _EchoMiniBarState extends State<EchoMiniBar> {
  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  /// Drag position while the user scrubs: the seek itself
  /// fires once, on release, not on every drag tick. The
  /// drag is bound to the track it started on: a track
  /// change, stop or duration shrink mid-drag must not
  /// paint (or seek to) the stale position on the new
  /// track — an out-of-range slider value throws.
  double? _dragValue;
  String? _dragTrackKey;

  /// The drag in flight lost its track (change/live/duration
  /// gone/unmount): it stays dead until the finger lifts.
  /// Clearing the key alone let the next onChanged tick —
  /// delivered through the rebuilt slider's new closure —
  /// rebind the same gesture onto the new track and seek it
  /// on release (R78 review LOW).
  bool _dragDead = false;

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<EchoPlayer>()) return const SizedBox.shrink();
    final player = sl<EchoPlayer>();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        if (track == null) {
          // Slider unmounts with the bar: a drag in flight
          // dies here, it must not resurface (or seek) when
          // the same track starts again (R78 review LOW).
          if (_dragTrackKey != null) _dragDead = true;
          _dragValue = null;
          _dragTrackKey = null;
          return const SizedBox.shrink();
        }
        final duration = player.duration;
        final position = player.position;
        final trackKey =
            '${player.index}:${track.extensionKey}:${track.id}';
        if (_dragTrackKey != null &&
            (_dragTrackKey != trackKey ||
                player.isLive ||
                duration <= Duration.zero)) {
          // Track changed, went live or lost its duration
          // mid-drag: the slider is gone or rebound, so the
          // stale drag is dropped, not merely hidden — a
          // later return to the same trackKey must not
          // repaint the old drag position. The gesture itself
          // is dead until release, never rebound (see
          // [_dragDead]).
          _dragDead = true;
          _dragValue = null;
          _dragTrackKey = null;
        }
        final dragValue = _dragTrackKey == trackKey
            ? _dragValue?.clamp(
                0.0,
                duration.inMilliseconds.toDouble(),
              )
            : null;
        return Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: const Key('echo-mini-bar-title'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const EchoPlayerScreen(),
                        ),
                      ),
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
                  ),
                  if (player.state == EchoPlaybackState.error ||
                      player.state == EchoPlaybackState.resolving ||
                      player.state == EchoPlaybackState.paused)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Chip(
                        label: Text(
                          switch (player.state) {
                            EchoPlaybackState.error =>
                              context.l10n.echoPlaybackError,
                            EchoPlaybackState.resolving => '…',
                            _ => context.l10n.pause,
                          },
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                  else if (player.isLive)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Chip(
                        label: Text(context.l10n.live),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  _control(
                    context,
                    Icons.subtitles_rounded,
                    () => showEchoLyricsSheet(context),
                    label: context.l10n.echoLyrics,
                  ),
                  _control(
                    context,
                    Icons.skip_previous_rounded,
                    () => player.previous(),
                    label: MaterialLocalizations.of(
                      context,
                    ).previousPageTooltip,
                  ),
                  _control(
                    context,
                    player.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    // EA3: resuming a restored queue from
                    // the mini-bar ensures the media
                    // session/notification exists first;
                    // pausing stays instant.
                    () => unawaited(() async {
                      if (!player.isPlaying &&
                          player.state !=
                              EchoPlaybackState.resolving &&
                          !player.transportWantsPlaying) {
                        await ensureEchoMediaSession();
                      }
                      await player.toggle();
                    }()),
                    label: player.isPlaying
                        ? context.l10n.pause
                        : context.l10n.play,
                  ),
                  _control(
                    context,
                    Icons.skip_next_rounded,
                    () => player.next(),
                    label: MaterialLocalizations.of(context).nextPageTooltip,
                  ),
                  if (widget.onLyrics != null)
                    _control(
                      context,
                      Icons.lyrics_rounded,
                      widget.onLyrics!,
                      label: context.l10n.echoLyrics,
                    ),
                  _control(
                    context,
                    Icons.stop_rounded,
                    () => player.stop(),
                    label: context.l10n.stopAll,
                  ),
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
                        dragValue ??
                        position.inMilliseconds
                            .clamp(0, duration.inMilliseconds)
                            .toDouble(),
                    max: duration.inMilliseconds.toDouble(),
                    onChangeStart: (_) {
                      // A genuinely new gesture: bind it to
                      // the track it starts on and clear any
                      // dead-drag tombstone from a gesture
                      // whose release never reached us.
                      if (!mounted) return;
                      _dragDead = false;
                      _dragTrackKey = trackKey;
                    },
                    onChanged: (value) {
                      // A gesture can outlive the bar (stop /
                      // navigation unmounts the slider
                      // mid-drag): never setState after
                      // dispose. A dead drag (track changed
                      // under the finger) never rebinds to the
                      // new track through this rebuilt closure.
                      if (!mounted || _dragDead) return;
                      if (_dragTrackKey != trackKey) return;
                      setState(() {
                        _dragValue = value;
                        _dragTrackKey = trackKey;
                      });
                    },
                    onChangeEnd: (value) {
                      if (!mounted) {
                        _dragValue = null;
                        _dragTrackKey = null;
                        _dragDead = false;
                        return;
                      }
                      final sameTrack =
                          !_dragDead && _dragTrackKey == trackKey;
                      setState(() {
                        _dragValue = null;
                        _dragTrackKey = null;
                        _dragDead = false;
                      });
                      if (!sameTrack) return;
                      player.seek(
                        Duration(
                          milliseconds: value
                              .clamp(
                                0.0,
                                duration.inMilliseconds.toDouble(),
                              )
                              .round(),
                        ),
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

  /// Every transport control is icon-only, so [label] is required:
  /// it is the phone tooltip and the TV TalkBack name, never optional.
  Widget _control(
    BuildContext context,
    IconData icon,
    VoidCallback onTap, {
    required String label,
  }) {
    if (_isTv) {
      return Tooltip(
        message: label,
        child: TvFocusable(
          onTap: onTap,
          borderRadius: 24,
          semanticLabel: label,
          child: Padding(
            // 24dp icon + 12dp padding = the 48dp minimum target.
            padding: const EdgeInsets.all(12),
            child: Icon(icon, color: AppColors.textPrimary),
          ),
        ),
      );
    }
    return MergeSemantics(
      child: Semantics(
        label: label,
        child: IconButton(icon: Icon(icon), tooltip: label, onPressed: onTap),
      ),
    );
  }
}
