import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/echo/echo_library.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_track.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// Formats a playback position/duration for the full player:
/// `m:ss`, or `h:mm:ss` past an hour. Negative input (a
/// backend reporting before zero) reads as zero.
String echoFormatDuration(Duration value) {
  final total = value.isNegative ? 0 : value.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$ss';
  }
  return '$minutes:$ss';
}

/// Rate label without a trailing `.0`: `1x`, `1.25x`.
String echoFormatRate(double rate) {
  final text = rate == rate.roundToDouble()
      ? rate.toInt().toString()
      : rate.toString();
  return '${text}x';
}

/// Full Echo player (ronde 79). The mini-bar stays the quick
/// surface; this screen is the coherent whole: cover, title,
/// artist/album, seek with times, transport, -10s/+10s,
/// shuffle/repeat, playback rate, favorite, stop, and the
/// queue (jump/remove/move/clear-upcoming) under it.
///
/// Everything here rides the existing [EchoPlayer] queue and
/// [EchoLibraryStore]: no stream URL or header is shown,
/// stored or logged, a restored queue stays paused until
/// play (resume re-resolves with every gate re-checked in
/// the player), and an explicit track under a closed gate
/// renders no metadata at all — the player already hides
/// such entries, this is the second, fail-closed wall. A
/// profile switch stops the player, so this screen falls to
/// its empty state instead of showing the old profile's
/// track. Lyrics and catalog/radio live on their own
/// branches (R77/R78) and are not invented here.
class EchoPlayerScreen extends StatefulWidget {
  const EchoPlayerScreen({super.key, this.player, this.library});

  /// Injectable for widget tests; production resolves the
  /// shared singletons.
  final EchoPlayer? player;
  final EchoLibraryStore? library;

  @override
  State<EchoPlayerScreen> createState() => _EchoPlayerScreenState();
}

class _EchoPlayerScreenState extends State<EchoPlayerScreen> {
  // Queue render page, the ronde-76 budget pattern: a
  // 500-entry queue never builds 500 rows in one frame, and
  // position ticks rebuild only this page of rows.
  static const int _queuePage = 50;
  var _queueLimit = _queuePage;

  // Slider drag value: seeking happens once, on release,
  // never as a stream of backend seeks while dragging.
  double? _dragValue;

  EchoPlayer get _player => widget.player ?? sl<EchoPlayer>();
  EchoLibraryStore get _library =>
      widget.library ?? sl<EchoLibraryStore>();
  bool get _isTv =>
      sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  Future<void> _toggleFavorite(EchoTrack track) async {
    final result = await _library.toggleFavorite(track);
    if (!mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.echoLibrarySaveFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(l10n.echoNowPlaying, style: AppText.barTitle),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _player,
          _library,
          IncognitoMode.notifier,
        ]),
        builder: (context, _) {
          final track = _player.current;
          // Fail-closed: no track, or an explicit track while
          // the gate is closed, shows no metadata and no
          // transport. Only the way back remains.
          if (track == null || !_library.isVisible(track)) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.music_off_rounded,
                      size: 48,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.echoNoTracks,
                      style: AppText.body,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      autofocus: _isTv,
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: Text(l10n.close),
                    ),
                  ],
                ),
              ),
            );
          }
          return _body(context, track);
        },
      ),
    );
  }

  Widget _body(BuildContext context, EchoTrack track) {
    final l10n = context.l10n;
    final queue = _player.queue;
    final favorite = _library.isFavorite(track);
    final incognito = IncognitoMode.on;
    // Upcoming first for the eye, but every row keeps its
    // real queue index for jump/remove/move.
    final order = <int>[
      for (var i = _player.index + 1; i < queue.length; i++) i,
      for (var i = 0; i <= _player.index && i < queue.length; i++) i,
    ];
    final rendered = order.length < _queueLimit
        ? order.length
        : _queueLimit;
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        Center(child: _cover(track)),
        const SizedBox(height: 20),
        Text(
          track.title,
          style: AppText.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (track.artistLine.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            track.artistLine,
            style: AppText.body,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        if (track.album != null && track.album!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            track.album!,
            style: AppText.caption,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: 8),
        Text(
          [
            if (queue.isNotEmpty)
              l10n.echoQueuePosition(_player.index + 1, queue.length),
            if (track.isExplicit) '18+',
          ].join(' · '),
          style: AppText.caption,
          textAlign: TextAlign.center,
        ),
        if (_player.state == EchoPlaybackState.resolving) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 10),
              Text(l10n.echoResolving, style: AppText.caption),
            ],
          ),
        ],
        if (_player.state == EchoPlaybackState.error) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.echoPlaybackError,
                    style: AppText.body,
                  ),
                ),
                TextButton(
                  onPressed: () => _player.retry(),
                  child: Text(l10n.retry),
                ),
                if (_player.hasNext)
                  TextButton(
                    onPressed: () => _player.next(),
                    child: Text(l10n.next),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        _seekBar(context),
        const SizedBox(height: 8),
        _transport(context),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: favorite
                  ? l10n.echoRemoveFavorite
                  : l10n.echoAddFavorite,
              icon: Icon(
                favorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: favorite
                    ? AppColors.accent
                    : AppColors.textSecondary,
              ),
              // Incognito discards library saves by design;
              // a press that silently does nothing would lie.
              onPressed: incognito
                  ? null
                  : () => _toggleFavorite(track),
            ),
            TextButton(
              onPressed: () => _player.cycleRate(),
              child: Text(
                '${l10n.playbackSpeed} ${echoFormatRate(_player.rate)}',
              ),
            ),
            IconButton(
              tooltip: l10n.echoStop,
              icon: const Icon(Icons.stop_rounded),
              onPressed: () => _player.stop(),
            ),
          ],
        ),
        if (incognito) ...[
          const SizedBox(height: 8),
          Text(
            l10n.echoLibraryIncognito,
            style: AppText.caption,
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(l10n.echoUpNext, style: AppText.headline),
            ),
            TextButton(
              onPressed: _player.clearUpcoming,
              child: Text(l10n.echoClearUpcoming),
            ),
          ],
        ),
        for (var r = 0; r < rendered; r++)
          _queueRow(context, queue[order[r]], order[r]),
        if (order.length > rendered)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () =>
                  setState(() => _queueLimit += _queuePage),
              child: Text(l10n.watchSeeMore),
            ),
          ),
      ],
    );
  }

  Widget _cover(EchoTrack track) {
    final size = _isTv ? 320.0 : 240.0;
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Icon(
        Icons.music_note_rounded,
        size: 96,
        color: AppColors.accent,
      ),
    );
    final url = track.coverUrl;
    if (url == null || url.isEmpty) return placeholder;
    // The cover URL was validated public-https when the
    // track was mapped, and re-validated by the library
    // before it was ever stored; a dead or hostile image
    // host falls back to the placeholder, never an error.
    return Semantics(
      label: track.title,
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: CachedNetworkImage(
          imageUrl: url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          memCacheWidth: 640,
          placeholder: (_, _) => placeholder,
          errorWidget: (_, _, _) => placeholder,
        ),
      ),
    );
  }

  Widget _seekBar(BuildContext context) {
    final duration = _player.duration;
    final known = duration > Duration.zero;
    final position = _player.position;
    final maxMs = known ? duration.inMilliseconds.toDouble() : 1.0;
    final value = (_dragValue ??
            position.inMilliseconds.clamp(0, known ? duration.inMilliseconds : 0).toDouble())
        .clamp(0.0, maxMs);
    final seekable = known &&
        !_player.needsResolve &&
        (_player.state == EchoPlaybackState.playing ||
            _player.state == EchoPlaybackState.paused);
    return Column(
      children: [
        Slider(
          value: value,
          max: maxMs,
          onChanged: seekable
              ? (v) => setState(() => _dragValue = v)
              : null,
          onChangeEnd: seekable
              ? (v) {
                  setState(() => _dragValue = null);
                  _player.seek(Duration(milliseconds: v.round()));
                }
              : null,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              echoFormatDuration(
                _dragValue != null
                    ? Duration(milliseconds: _dragValue!.round())
                    : position,
              ),
              style: AppText.caption,
            ),
            Text(
              known ? echoFormatDuration(duration) : '--:--',
              style: AppText.caption,
            ),
          ],
        ),
      ],
    );
  }

  Widget _transport(BuildContext context) {
    final l10n = context.l10n;
    final resolving = _player.state == EchoPlaybackState.resolving;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: l10n.echoShuffle,
          icon: Icon(
            Icons.shuffle_rounded,
            color: _player.shuffle
                ? AppColors.accent
                : AppColors.textSecondary,
          ),
          onPressed: () => _player.setShuffle(!_player.shuffle),
        ),
        IconButton(
          tooltip: l10n.echoPrevious,
          iconSize: 32,
          icon: const Icon(Icons.skip_previous_rounded),
          onPressed: () => _player.previous(),
        ),
        IconButton(
          tooltip: l10n.echoSeekBack,
          iconSize: 28,
          icon: const Icon(Icons.replay_10_rounded),
          onPressed: () =>
              _player.seekBy(const Duration(seconds: -10)),
        ),
        IconButton(
          tooltip: _player.isPlaying || resolving
              ? l10n.pause
              : l10n.play,
          iconSize: 56,
          autofocus: _isTv,
          icon: Icon(
            _player.isPlaying || resolving
                ? Icons.pause_circle_filled_rounded
                : Icons.play_circle_filled_rounded,
            color: AppColors.accent,
          ),
          onPressed: () => _player.toggle(),
        ),
        IconButton(
          tooltip: l10n.echoSeekForward,
          iconSize: 28,
          icon: const Icon(Icons.forward_10_rounded),
          onPressed: () =>
              _player.seekBy(const Duration(seconds: 10)),
        ),
        IconButton(
          tooltip: l10n.next,
          iconSize: 32,
          icon: const Icon(Icons.skip_next_rounded),
          onPressed: () => _player.next(),
        ),
        IconButton(
          tooltip: switch (_player.repeat) {
            EchoRepeatMode.off => l10n.echoRepeatOff,
            EchoRepeatMode.all => l10n.echoRepeatAll,
            EchoRepeatMode.one => l10n.echoRepeatOne,
          },
          icon: Icon(
            _player.repeat == EchoRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            color: _player.repeat == EchoRepeatMode.off
                ? AppColors.textSecondary
                : AppColors.accent,
          ),
          onPressed: _player.cycleRepeat,
        ),
      ],
    );
  }

  Widget _queueRow(BuildContext context, EchoTrack track, int index) {
    final l10n = context.l10n;
    final current = index == _player.index;
    final queueLength = _player.queue.length;
    // A gated explicit row never renders its metadata here
    // either; the player hides such entries from the queue,
    // so this only fires if state raced the gate.
    if (!_library.isVisible(track)) return const SizedBox.shrink();
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          current
              ? Icons.equalizer_rounded
              : Icons.music_note_rounded,
          color: AppColors.accent,
        ),
        title: Text(
          track.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: current ? AppText.body : null,
        ),
        subtitle: Text(
          track.artistLine,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l10n.move,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.keyboard_arrow_up_rounded),
              onPressed: index == 0
                  ? null
                  : () => _player.moveInQueue(index, index - 1),
            ),
            IconButton(
              tooltip: l10n.move,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              onPressed: index + 1 >= queueLength
                  ? null
                  : () => _player.moveInQueue(index, index + 1),
            ),
            IconButton(
              tooltip: l10n.echoRemoveFromQueue,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded),
              onPressed: () => _player.removeFromQueue(index),
            ),
          ],
        ),
        onTap: current ? null : () => _player.jumpTo(index),
      ),
    );
  }
}
