import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/echo/echo_declarative_lyrics.dart';
import '../../core/echo/echo_library.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/echo/echo_loudness_metadata.dart';
import '../../core/echo/echo_lrclib_source.dart';
import '../../core/echo/echo_lyric_view.dart';
import '../../core/echo/echo_crossfade.dart';
import '../../core/echo/echo_eq_preset.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_track.dart';
import '../../core/echo/echo_visualizer.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import '../tts/system_tts.dart';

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
/// track. Synced lyrics render through the flutter_lyric
/// seam: an injected validated resolution wins, otherwise
/// the LRCLIB source is asked for the current track behind
/// the same fail-closed gate, and its honest states
/// (loading, not found, rate limited, unavailable) render
/// as text — never invented lyrics, and nothing at all
/// while the gate is closed.
class EchoPlayerScreen extends StatefulWidget {
  const EchoPlayerScreen({
    super.key,
    this.player,
    this.library,
    this.lyricsResolution,
    this.lyricsGate,
    this.lyricsSource,
  });

  /// Injectable for widget tests; production resolves the
  /// shared singletons.
  final EchoPlayer? player;
  final EchoLibraryStore? library;

  /// Validated synced-lyrics resolution for the current
  /// track, injected by tests. When null (production), the
  /// LRCLIB source below is asked instead.
  final EchoLyricsResolution? lyricsResolution;

  /// Injectable LRCLIB source for widget tests; production
  /// resolves the registered singleton. Unregistered (a
  /// test harness without one) means no fetch at all, so a
  /// widget test can never reach the real network.
  final EchoLrclibLyricsSource? lyricsSource;

  /// Gate snapshot override for tests; production derives
  /// it from the loaded profile, incognito and the library
  /// adult gate, fail-closed when identity is not loaded.
  final EchoLyricsGateContext? lyricsGate;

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
  // Keyed to the queue entry occurrence it started on —
  // not the track identity, which a duplicate queue entry
  // shares — and cleared outright when that entry or
  // seekability goes away mid-drag, so a stale value can
  // never resurface on the next (or a returning) track.
  double? _dragValue;
  int? _dragEntryId;
  // A drag invalidated by a track/state change stays dead
  // until release: its remaining moves and its release
  // must not seek the track that replaced it.
  bool _dragInvalidated = false;

  EchoPlayer get _player => widget.player ?? sl<EchoPlayer>();
  EchoLibraryStore get _library =>
      widget.library ?? sl<EchoLibraryStore>();

  /// Player metadata: explicit and adult-signal tracks
  /// show like any other — no age gate (owner 2026-12-20).
  /// Only unknown-explicit waits for identity to load
  /// (privacy fail-closed; unregistered manager counts as
  /// identity pending for those rows only).
  bool _trackVisible(EchoTrack track) =>
      !track.explicitUnknown ||
      (sl.isRegistered<EchoManager>() &&
          sl<EchoManager>().identityLoaded);
  bool get _isTv =>
      sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  EchoLrclibLyricsSource? get _lyricsSource =>
      widget.lyricsSource ??
      (sl.isRegistered<EchoLrclibLyricsSource>()
          ? sl<EchoLrclibLyricsSource>()
          : null);

  // LRCLIB fetch state, bound to one exact key: profile
  // scope + gate + track identity. A result whose key is no
  // longer current is discarded, so lyrics fetched for a
  // previous track (or a previous profile/gate) can never
  // render on the track that replaced it.
  String? _lyricsKey;
  EchoLyricsResolution? _fetchedLyrics;
  EchoLrclibStatus? _lyricsStatus;
  bool _lyricsLoading = false;
  bool _lyricsSyncScheduled = false;

  // Karaoke sweep toggle for the lyrics section. Session
  // state only, default off (the plain synced view, exactly
  // as before); deliberately not persisted.
  bool _karaoke = false;

  // Ambient visualizer toggle. Session state only, default
  // off; the bars are a deterministic pattern seeded by the
  // track, not an audio-level measurement (the backend
  // exposes no PCM/FFT/level stream — see echo_visualizer).
  bool _visualizer = false;

  String get _profileScope {
    if (!sl.isRegistered<ViewerProfileStore>()) return 'unregistered';
    final profiles = sl<ViewerProfileStore>();
    return '${profiles.isLoadedForCurrentUser}|${profiles.activeId}';
  }

  String _lyricsKeyFor(EchoTrack track, EchoLyricsGateContext gate) => [
    _profileScope,
    gate.identityLoaded,
    gate.incognito,
    track.extensionKey,
    track.id,
    track.title,
    track.artists.isEmpty ? '' : track.artists.first,
    track.album ?? '',
    track.durationMs ?? '',
    track.isExplicit,
  ].join('|');

  // Privacy only: explicit tracks show lyrics, no age gate.
  bool _lyricsBlocked(EchoTrack track, EchoLyricsGateContext gate) =>
      !gate.identityLoaded || gate.incognito;

  /// Schedules the fetch sync after this frame when the
  /// current key has not been fetched yet. Called from the
  /// lyrics section during build; the sync itself re-reads
  /// the player, so a track that changed again in between
  /// is what gets fetched.
  void _scheduleLyricsSync() {
    if (_lyricsSyncScheduled) return;
    _lyricsSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _lyricsSyncScheduled = false;
      if (mounted) _syncLyrics();
    });
  }

  void _syncLyrics() {
    if (widget.lyricsResolution != null) return;
    final source = _lyricsSource;
    final track = _player.current;
    if (source == null || track == null || !_trackVisible(track)) {
      return;
    }
    final gate = _lyricsGate;
    final scope = _profileScope;
    // Cached lyrics must not outlive the profile scope they
    // were fetched under, nor survive incognito flipping.
    // bindScope lives on the singleton source, so this also
    // holds when this screen instance is new.
    source.bindScope('$scope|incognito=${gate.incognito}');
    final key = _lyricsKeyFor(track, gate);
    if (key == _lyricsKey) return;
    _lyricsKey = key;
    _fetchedLyrics = null;
    _lyricsStatus = null;
    if (_lyricsBlocked(track, gate)) {
      // Fail-closed: no fetch, no section, no status text.
      _lyricsLoading = false;
      _lyricsStatus = EchoLrclibStatus.blocked;
      if (mounted) setState(() {});
      return;
    }
    final artist = track.artists.isEmpty ? '' : track.artists.first;
    if (artist.trim().isEmpty) {
      _lyricsLoading = false;
      _lyricsStatus = EchoLrclibStatus.notFound;
      if (mounted) setState(() {});
      return;
    }
    _lyricsLoading = true;
    if (mounted) setState(() {});
    source
        .fetchResolution(
          gate: gate,
          request: EchoLrclibRequest(
            title: track.title,
            artist: artist,
            album: track.album,
            durationMs: track.durationMs,
            trackExplicit: track.isExplicit,
          ),
        )
        .then((outcome) {
          if (!mounted || _lyricsKey != key) return;
          final (result, resolution) = outcome;
          setState(() {
            _lyricsLoading = false;
            _lyricsStatus = result.status;
            _fetchedLyrics = resolution;
          });
        })
        .catchError((Object _) {
          // The source maps its own failures; this is only a
          // last wall so a surprise throw reads as honest
          // unavailability instead of a stuck spinner.
          if (!mounted || _lyricsKey != key) return;
          setState(() {
            _lyricsLoading = false;
            _lyricsStatus = EchoLrclibStatus.failed;
            _fetchedLyrics = null;
          });
        });
  }

  Future<void> _toggleFavorite(EchoTrack track) async {
    final result = await _library.toggleFavorite(track);
    if (!mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.echoLibrarySaveFailed)),
      );
    }
  }

  /// EA3: (re)starting from this surface first ensures
  /// the shared media session exists and TTS has yielded
  /// (restored queue after process death); pausing never
  /// waits on the platform handler.
  Future<void> _toggle() async {
    if (!_player.isPlaying &&
        _player.state != EchoPlaybackState.resolving &&
        !_player.transportWantsPlaying) {
      await ensureEchoMediaSession();
      if (!mounted) return;
    }
    await _player.toggle();
  }

  /// EA3 TV remote: dedicated media keys drive transport
  /// from anywhere on this screen, whatever row/button
  /// holds D-pad focus. Select/enter/space stay with the
  /// focused control (ignored here), and fast-forward /
  /// rewind repeat while held.
  KeyEventResult _onMediaKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final seekKey =
        key == LogicalKeyboardKey.mediaFastForward ||
        key == LogicalKeyboardKey.mediaRewind;
    if (event is! KeyDownEvent && !(seekKey && event is KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    switch (key) {
      case LogicalKeyboardKey.mediaPlay:
        if (!_player.isPlaying) unawaited(_toggle());
      case LogicalKeyboardKey.mediaPause:
        if (_player.isPlaying) unawaited(_player.pause());
      case LogicalKeyboardKey.mediaPlayPause:
        unawaited(_toggle());
      case LogicalKeyboardKey.mediaStop:
        unawaited(_player.stop());
      case LogicalKeyboardKey.mediaTrackNext:
        unawaited(_player.next());
      case LogicalKeyboardKey.mediaTrackPrevious:
        unawaited(_player.previous());
      case LogicalKeyboardKey.mediaFastForward:
        if (_seekable) {
          unawaited(_player.seekBy(const Duration(seconds: 10)));
        }
      case LogicalKeyboardKey.mediaRewind:
        if (_seekable) {
          unawaited(_player.seekBy(const Duration(seconds: -10)));
        }
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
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
          if (track == null || !_trackVisible(track)) {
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
    // Three honest sections (MEDIUM-3): Up next is only
    // what has not played yet — the only rows that can move
    // or be removed — then the current track, then what
    // already played. Every row keeps its real queue index
    // for jump/remove/move.
    final upcoming = <int>[
      for (var i = _player.index + 1; i < queue.length; i++) i,
    ];
    final played = <int>[
      for (var i = 0; i < _player.index && i < queue.length; i++) i,
    ];
    final totalRows = queue.length;
    final rendered = totalRows < _queueLimit ? totalRows : _queueLimit;
    return Focus(
      // Never takes focus itself (TV play autofocus and
      // D-pad traversal stay exactly as before); media
      // keys bubble here from the focused control.
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onMediaKey,
      child: ListView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        Center(child: _cover(track)),
        if (_visualizer) ...[
          const SizedBox(height: 16),
          EchoVisualizer(
            seed: echoVisualizerSeed(
              '${track.extensionKey}|${track.id}',
            ),
            playing: _player.isPlaying,
            color: AppColors.accent,
            semanticLabel: l10n.echoVisualizer,
          ),
        ],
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
        const SizedBox(height: 4),
        Center(child: _sleepTimerButton(context)),
        Center(child: _eqPresetButton(context)),
        Center(child: _crossfadeButton(context)),
        Center(child: _gaplessButton(context)),
        Center(child: _replayGainButton(context, track)),
        Center(child: _visualizerButton(context)),
        Center(child: _smartQueueButton(context, upcoming.length)),
        if (incognito) ...[
          const SizedBox(height: 8),
          Text(
            l10n.echoLibraryIncognito,
            style: AppText.caption,
            textAlign: TextAlign.center,
          ),
        ],
        if (_lyricsSection(track) case final lyrics?) ...[
          const SizedBox(height: 24),
          lyrics,
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(l10n.echoUpNext, style: AppText.headline),
            ),
            TextButton(
              // Nothing upcoming: clearing is a no-op, so the
              // control says so instead of lying (MEDIUM-3).
              onPressed: upcoming.isEmpty
                  ? null
                  : _player.clearUpcoming,
              child: Text(l10n.echoClearUpcoming),
            ),
          ],
        ),
        ..._queueSection(
          context,
          queue,
          upcoming,
          budget: rendered,
          editable: true,
        ),
        if (rendered > upcoming.length) ...[
          const SizedBox(height: 16),
          Text(l10n.echoCurrentTrack, style: AppText.headline),
          _queueRow(
            context,
            queue[_player.index],
            _player.index,
            editable: false,
          ),
        ],
        if (played.isNotEmpty &&
            rendered > upcoming.length + 1) ...[
          const SizedBox(height: 16),
          Text(l10n.echoPreviouslyPlayed, style: AppText.headline),
          ..._queueSection(
            context,
            queue,
            played,
            budget: rendered - upcoming.length - 1,
            editable: false,
          ),
        ],
        if (totalRows > rendered)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () =>
                  setState(() => _queueLimit += _queuePage),
              child: Text(l10n.watchSeeMore),
            ),
          ),
      ],
      ),
    );
  }

  EchoLyricsGateContext get _lyricsGate {
    final override = widget.lyricsGate;
    if (override != null) return override;
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return EchoLyricsGateContext(
      identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
      incognito: IncognitoMode.on,
    );
  }

  /// Synced lyrics for the current track. An injected
  /// resolution renders (or not) exactly as before; in
  /// production the LRCLIB fetch for this exact track+gate
  /// key drives the section: the validated document when
  /// found, an honest status line while loading / not
  /// found / rate limited / unavailable, and nothing at
  /// all while the gate is closed — no empty section, no
  /// lyric text, no semantics. Position rides the player's
  /// own ticks (this screen rebuilds on them).
  Widget? _lyricsSection(EchoTrack track) {
    final gate = _lyricsGate;
    final injected = widget.lyricsResolution;
    if (injected == null) {
      if (_lyricsSource == null) return null;
      if (_lyricsBlocked(track, gate)) {
        _scheduleLyricsSync();
        return null;
      }
      if (_lyricsKeyFor(track, gate) != _lyricsKey) {
        _scheduleLyricsSync();
        return _lyricsStatusLine(loading: true);
      }
      if (_lyricsLoading) return _lyricsStatusLine(loading: true);
      final fetched = _fetchedLyrics;
      if (_lyricsStatus != EchoLrclibStatus.found || fetched == null) {
        return _lyricsStatusLine(status: _lyricsStatus);
      }
      final document = echoLyricDocumentFor(
        gate: gate,
        resolution: fetched,
      );
      // Found upstream but refused by the resolver/gate:
      // honest not-found, never the refused text.
      if (document == null) {
        return _lyricsStatusLine(status: EchoLrclibStatus.notFound);
      }
      return _lyricsView(track, gate, fetched);
    }
    final document = echoLyricDocumentFor(
      gate: gate,
      resolution: injected,
    );
    if (document == null) return null;
    return _lyricsView(track, gate, injected);
  }

  Widget _lyricsStatusLine({bool loading = false, EchoLrclibStatus? status}) {
    final l10n = context.l10n;
    final text = loading
        ? l10n.echoLyricsLoading
        : switch (status) {
            EchoLrclibStatus.rateLimited => l10n.echoLyricsRateLimited,
            EchoLrclibStatus.failed => l10n.echoLyricsUnavailable,
            _ => l10n.echoLyricsNotFound,
          };
    return Row(
      children: [
        if (loading) ...[
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(child: Text(text, style: AppText.caption)),
      ],
    );
  }

  // Only reached with a validated document behind an open
  // gate (see _lyricsSection), so the karaoke toggle below
  // exists exactly while lyrics are shown: a closed gate
  // renders neither lyric text nor this control.
  Widget _lyricsView(
    EchoTrack track,
    EchoLyricsGateContext gate,
    EchoLyricsResolution resolution,
  ) {
    return Container(
      height: _isTv ? 300 : 220,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: FilterChip(
              label: Text(context.l10n.echoLyricsKaraoke),
              selected: _karaoke,
              onSelected: (value) =>
                  setState(() => _karaoke = value),
            ),
          ),
          Expanded(
            child: EchoSyncedLyricsView(
              gate: gate,
              resolution: resolution,
              position: _player.position,
              // Off = no preset at all, the pre-karaoke view.
              // On = line-proportional highlight sweep (the
              // data has no per-word timing to claim more).
              preset: _karaoke
                  ? echoKaraokePreset(
                      highlightColor: AppColors.accent,
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  /// Up to [budget] rows of one queue section, in queue
  /// order. [editable] rows (upcoming only) carry move and
  /// remove; current/played rows are jump-only.
  List<Widget> _queueSection(
    BuildContext context,
    List<EchoTrack> queue,
    List<int> indexes, {
    required int budget,
    required bool editable,
  }) {
    final count = indexes.length < budget ? indexes.length : budget;
    // EA3 antrean seret: upcoming rows drag by their
    // handle on touch surfaces. TV keeps the move
    // up/down buttons (D-pad cannot drag), and those
    // buttons stay on touch too for accessibility.
    // Rows key on the queue-entry occurrence id, so a
    // duplicated track drags exactly the row grabbed.
    // onReorderItem's newIndex is already adjusted for
    // the removal, so it maps straight onto the real
    // queue index of the row now at that position.
    if (editable && !_isTv && count > 1) {
      final entryIds = _player.queueEntryIds;
      return [ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: count,
        onReorderItem: (oldRow, newRow) =>
            _player.moveInQueue(indexes[oldRow], indexes[newRow]),
        itemBuilder: (context, r) => KeyedSubtree(
          key: ValueKey('echo-queue-${entryIds[indexes[r]]}'),
          child: _queueRow(
            context,
            queue[indexes[r]],
            indexes[r],
            editable: editable,
            dragIndex: r,
          ),
        ),
      )];
    }
    return [Column(
      children: [
        for (var r = 0; r < count; r++)
          _queueRow(context, queue[indexes[r]], indexes[r],
              editable: editable),
      ],
    )];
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
    // A live track's cover has only passed the loose
    // public-https mapping check, not the library's cover
    // allowlist (HIGH-2): re-validate with exactly the
    // library rule before anything is fetched, so a token /
    // signature / fragment cover degrades to the
    // placeholder and is never requested or cached.
    // Incognito fetches and caches no cover at all.
    if (url == null ||
        url.isEmpty ||
        IncognitoMode.on ||
        !isSafeEchoCoverUrl(url)) {
      return placeholder;
    }
    return Semantics(
      label: track.title,
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        // Image.network keeps only the in-memory cache: no
        // cover URL — credentialed or not — ever lands in a
        // disk cache from this screen. Caveat, app-wide
        // pattern: the image loader follows redirects, so a
        // validated cover URL could redirect elsewhere;
        // refusing redirects needs a shared no-redirect
        // image path (CDN covers legitimately redirect), so
        // it is not invented for this screen alone.
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: 640,
          loadingBuilder: (_, child, progress) =>
              progress == null ? child : placeholder,
          errorBuilder: (_, _, _) => placeholder,
        ),
      ),
    );
  }

  bool get _seekable =>
      !_player.needsResolve &&
      (_player.state == EchoPlaybackState.playing ||
          _player.state == EchoPlaybackState.paused);

  Widget _seekBar(BuildContext context) {
    final duration = _player.duration;
    final known = duration > Duration.zero;
    final position = _player.position;
    final maxMs = known ? duration.inMilliseconds.toDouble() : 1.0;
    final seekable = known && _seekable;
    // A drag value only counts for the entry occurrence it
    // started on and only while seeking is actually
    // possible; anything else is stale and is cleared, not
    // merely ignored, so it cannot resurface later.
    if (!seekable || _dragEntryId != _player.currentEntryId) {
      if (_dragValue != null) _dragInvalidated = true;
      _dragValue = null;
      _dragEntryId = null;
    }
    final drag = _dragValue;
    final value = (drag ??
            position.inMilliseconds.clamp(0, known ? duration.inMilliseconds : 0).toDouble())
        .clamp(0.0, maxMs);
    return Column(
      children: [
        Slider(
          value: value,
          max: maxMs,
          onChangeStart: seekable
              ? (_) => _dragInvalidated = false
              : null,
          onChanged: seekable
              ? (v) {
                  if (_dragInvalidated) return;
                  setState(() {
                    _dragValue = v;
                    _dragEntryId = _player.currentEntryId;
                  });
                }
              : null,
          onChangeEnd: seekable
              ? (v) {
                  final valid = !_dragInvalidated &&
                      _dragEntryId == _player.currentEntryId;
                  setState(() {
                    _dragValue = null;
                    _dragEntryId = null;
                    _dragInvalidated = false;
                  });
                  if (valid) {
                    _player.seek(Duration(milliseconds: v.round()));
                  }
                }
              : null,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              echoFormatDuration(
                drag != null
                    ? Duration(milliseconds: drag.round())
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
    // Pause affordance follows the newest transport
    // intent: resolving (tap cancels) and an in-flight
    // resume both show pause, matching what toggle does.
    final showPause =
        _player.isPlaying || resolving || _player.transportWantsPlaying;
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
          onPressed: _seekable
              ? () => _player.seekBy(const Duration(seconds: -10))
              : null,
        ),
        IconButton(
          tooltip: showPause ? l10n.pause : l10n.play,
          iconSize: 56,
          autofocus: _isTv,
          icon: Icon(
            showPause
                ? Icons.pause_circle_filled_rounded
                : Icons.play_circle_filled_rounded,
            color: AppColors.accent,
          ),
          onPressed: () => unawaited(_toggle()),
        ),
        IconButton(
          tooltip: l10n.echoSeekForward,
          iconSize: 28,
          icon: const Icon(Icons.forward_10_rounded),
          onPressed: _seekable
              ? () => _player.seekBy(const Duration(seconds: 10))
              : null,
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

  /// Sleep-timer control: the label is the honest state —
  /// off, the remaining countdown (republished every
  /// second by the player), or end-of-track. The dialog
  /// offers exactly off / 15 / 30 / 45 / 60 minutes /
  /// end-of-track, marks the armed choice, and every row
  /// is a focusable ListTile for TV D-pad.
  Widget _sleepTimerButton(BuildContext context) {
    final l10n = context.l10n;
    final remaining = _player.sleepTimerRemaining;
    final label = _player.sleepAtEndOfTrack
        ? '${l10n.sleepTimer} · ${l10n.echoSleepEndOfTrack}'
        : remaining != null
        ? l10n.echoSleepRemaining(echoFormatDuration(remaining))
        : l10n.sleepTimer;
    return TextButton.icon(
      onPressed: () => _showSleepTimerDialog(context),
      icon: Icon(
        _player.sleepTimerActive
            ? Icons.bedtime_rounded
            : Icons.bedtime_outlined,
        color: _player.sleepTimerActive
            ? AppColors.accent
            : AppColors.textSecondary,
      ),
      label: Text(label),
    );
  }

  String _eqPresetLabel(BuildContext context, EchoEqPreset preset) {
    final l10n = context.l10n;
    return switch (preset) {
      EchoEqPreset.flat => l10n.echoEqFlat,
      EchoEqPreset.bass => l10n.echoEqBass,
      EchoEqPreset.vocal => l10n.echoEqVocal,
      EchoEqPreset.bright => l10n.echoEqBright,
      EchoEqPreset.podcast => l10n.echoEqPodcast,
      EchoEqPreset.night => l10n.echoEqNight,
    };
  }

  /// EQ preset control: the label is the honest active
  /// preset; the dialog offers exactly the closed preset
  /// set, marks the active choice, and every row is a
  /// focusable ListTile for TV D-pad.
  Widget _eqPresetButton(BuildContext context) {
    final l10n = context.l10n;
    return TextButton.icon(
      onPressed: () => _showEqPresetDialog(context),
      icon: Icon(
        _player.eqPreset.isFlat
            ? Icons.equalizer_outlined
            : Icons.equalizer_rounded,
        color: _player.eqPreset.isFlat
            ? AppColors.textSecondary
            : AppColors.accent,
      ),
      label: Text(
        '${l10n.echoEq} · ${_eqPresetLabel(context, _player.eqPreset)}',
      ),
    );
  }

  String _crossfadeLabel(BuildContext context, int seconds) {
    final l10n = context.l10n;
    return seconds == 0
        ? l10n.off
        : l10n.echoCrossfadeSeconds(seconds);
  }

  /// Crossfade control: the label is the honest active
  /// choice (off by default); the dialog offers exactly
  /// the closed set, marks the active choice, and every
  /// row is a focusable ListTile for TV D-pad. It only
  /// exists inside the visible-track body, so a closed
  /// explicit gate renders no control at all.
  Widget _crossfadeButton(BuildContext context) {
    final l10n = context.l10n;
    final seconds = _player.crossfadeSeconds;
    return TextButton.icon(
      onPressed: () => _showCrossfadeDialog(context),
      icon: Icon(
        seconds == 0
            ? Icons.swap_horiz_outlined
            : Icons.swap_horiz_rounded,
        color: seconds == 0
            ? AppColors.textSecondary
            : AppColors.accent,
      ),
      label: Text(
        '${l10n.echoCrossfade} · '
        '${_crossfadeLabel(context, seconds)}',
      ),
    );
  }

  Future<void> _showCrossfadeDialog(BuildContext context) async {
    final l10n = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.echoCrossfade, style: AppText.headline),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final seconds in echoCrossfadeSeconds)
              ListTile(
                autofocus:
                    _isTv && seconds == _player.crossfadeSeconds,
                title: Text(_crossfadeLabel(context, seconds)),
                trailing: seconds == _player.crossfadeSeconds
                    ? Icon(
                        Icons.check_rounded,
                        color: AppColors.accent,
                      )
                    : null,
                onTap: () {
                  _player.setCrossfadeSeconds(seconds);
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Gapless control: opt-in preload of the next track so
  /// the transition has no resolve/open gap. Mutually
  /// exclusive with crossfade — arming one disarms the
  /// other in the player, so both labels stay honest. Only
  /// exists inside the visible-track body, so a closed
  /// explicit gate renders no control at all.
  Widget _gaplessButton(BuildContext context) {
    final l10n = context.l10n;
    final on = _player.gapless;
    return TextButton.icon(
      onPressed: () => _showGaplessDialog(context),
      icon: Icon(
        on ? Icons.link_rounded : Icons.link_off_rounded,
        color: on ? AppColors.accent : AppColors.textSecondary,
      ),
      label: Text(
        '${l10n.echoGapless} · ${on ? l10n.on : l10n.off}',
      ),
    );
  }

  Future<void> _showGaplessDialog(BuildContext context) async {
    final l10n = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.echoGapless, style: AppText.headline),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final on in const [false, true])
              ListTile(
                autofocus: _isTv && on == _player.gapless,
                title: Text(on ? l10n.on : l10n.off),
                trailing: on == _player.gapless
                    ? Icon(
                        Icons.check_rounded,
                        color: AppColors.accent,
                      )
                    : null,
                onTap: () {
                  _player.setGapless(on);
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Replay-gain control: opt-in loudness normalization
  /// from extension gain metadata, downward only. Only
  /// exists inside the visible-track body, so a closed
  /// explicit gate renders no control at all.
  Widget _replayGainButton(BuildContext context, EchoTrack track) {
    final l10n = context.l10n;
    final on = _player.replayGain;
    return TextButton.icon(
      onPressed: () => _showReplayGainDialog(context, track),
      icon: Icon(
        on ? Icons.volume_down_rounded : Icons.volume_up_outlined,
        color: on ? AppColors.accent : AppColors.textSecondary,
      ),
      label: Text(
        '${l10n.echoReplayGain} · ${on ? l10n.on : l10n.off}',
      ),
    );
  }

  Future<void> _showReplayGainDialog(
    BuildContext context,
    EchoTrack track,
  ) async {
    final l10n = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.echoReplayGain, style: AppText.headline),
        content: ListenableBuilder(
          listenable: Listenable.merge([
            _player,
            _library,
            IncognitoMode.notifier,
          ]),
          builder: (context, _) {
            // Descriptive loudness figures belong to the
            // track the dialog was opened for, and only
            // while that track is still the visible current
            // one: a gate/profile/track change under the
            // open dialog hides them fail-closed instead of
            // showing a gated or replaced track's metadata.
            // Values are re-sanitized at display, so a track
            // built outside the entry mapping cannot smuggle
            // an implausible figure onto the screen. Absent
            // metadata renders nothing: no invented numbers.
            final current = _player.current;
            final sameTrack =
                current != null &&
                current.extensionKey == track.extensionKey &&
                current.id == track.id &&
                _trackVisible(current);
            final integrated = sameTrack
                ? echoSanitizeIntegratedLufs(track.integratedLufs)
                : null;
            final truePeak = sameTrack
                ? echoSanitizeTruePeakDbtp(track.truePeakDbtp)
                : null;
            final range = sameTrack
                ? echoSanitizeLoudnessRangeLu(track.loudnessRangeLu)
                : null;
            return SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final on in const [false, true])
                  ListTile(
                    autofocus: _isTv && on == _player.replayGain,
                    title: Text(on ? l10n.on : l10n.off),
                    trailing: on == _player.replayGain
                        ? Icon(
                            Icons.check_rounded,
                            color: AppColors.accent,
                          )
                        : null,
                    onTap: () {
                      _player.setReplayGain(on);
                      Navigator.of(context).pop();
                    },
                  ),
                if (integrated != null ||
                    truePeak != null ||
                    range != null) ...[
                  const Divider(),
                  if (integrated != null)
                    _loudnessRow(
                      l10n.echoLoudnessIntegrated,
                      '${echoFormatLoudnessValue(integrated)} LUFS',
                    ),
                  if (truePeak != null)
                    _loudnessRow(
                      l10n.echoLoudnessTruePeak,
                      '${echoFormatLoudnessValue(truePeak)} dBTP',
                    ),
                  if (range != null)
                    _loudnessRow(
                      l10n.echoLoudnessRange,
                      '${echoFormatLoudnessValue(range)} LU',
                    ),
                ],
              ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// One descriptive loudness figure in the replay-gain
  /// dialog. Plain text, not a control: D-pad focus stays on
  /// the Off/On choices above it.
  Widget _loudnessRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.caption)),
          Text(value, style: AppText.body),
        ],
      ),
    );
  }

  /// Visualizer toggle: a plain session switch like the
  /// karaoke chip. It only exists inside the visible-track
  /// body, so a closed explicit gate renders neither the
  /// bars nor this control.
  Widget _visualizerButton(BuildContext context) {
    final l10n = context.l10n;
    return TextButton.icon(
      onPressed: () =>
          setState(() => _visualizer = !_visualizer),
      icon: Icon(
        _visualizer
            ? Icons.graphic_eq_rounded
            : Icons.graphic_eq_outlined,
        color: _visualizer
            ? AppColors.accent
            : AppColors.textSecondary,
      ),
      label: Text(l10n.echoVisualizer),
    );
  }

  /// Smart queue: one tap reorders the upcoming entries
  /// locally (favorites/often-played first, same-artist
  /// runs spread out). Signals come from the gate-filtered
  /// library getters; incognito passes none, so nothing
  /// about the stored library shapes an incognito queue.
  /// Disabled honestly when fewer than two tracks are
  /// upcoming. Unshuffle restores the queued order.
  Widget _smartQueueButton(BuildContext context, int upcomingCount) {
    final l10n = context.l10n;
    return TextButton.icon(
      onPressed: upcomingCount < 2
          ? null
          : () {
              final incognito = IncognitoMode.on;
              _player.smartShuffleUpcoming(
                favoriteIdentities:
                    incognito ? const {} : _library.favoriteIdentities,
                playCounts: incognito
                    ? const {}
                    : {
                        for (final entry in _library.history)
                          echoTrackIdentity(entry.track): entry.playCount,
                      },
              );
            },
      icon: const Icon(Icons.auto_awesome_rounded),
      label: Text(l10n.echoSmartQueue),
    );
  }

  Future<void> _showEqPresetDialog(BuildContext context) async {
    final l10n = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.echoEq, style: AppText.headline),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final preset in EchoEqPreset.values)
              ListTile(
                autofocus: _isTv && preset == _player.eqPreset,
                title: Text(_eqPresetLabel(context, preset)),
                trailing: preset == _player.eqPreset
                    ? Icon(Icons.check_rounded, color: AppColors.accent)
                    : null,
                onTap: () {
                  _player.setEqPreset(preset);
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSleepTimerDialog(BuildContext context) async {
    final l10n = context.l10n;
    final total = _player.sleepTimerTotal;
    Widget choice({
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return ListTile(
        autofocus: _isTv && selected,
        title: Text(label),
        trailing: selected
            ? Icon(Icons.check_rounded, color: AppColors.accent)
            : null,
        onTap: () {
          onTap();
          Navigator.of(context).pop();
        },
      );
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.sleepTimer, style: AppText.headline),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            choice(
              label: l10n.off,
              selected: !_player.sleepTimerActive,
              onTap: _player.cancelSleepTimer,
            ),
            for (final minutes in echoSleepTimerMinutes)
              choice(
                label: l10n.timerMinutes(minutes),
                selected: total == Duration(minutes: minutes),
                onTap: () =>
                    _player.setSleepTimer(Duration(minutes: minutes)),
              ),
            choice(
              label: l10n.echoSleepEndOfTrack,
              selected: _player.sleepAtEndOfTrack,
              onTap: _player.setSleepAtEndOfTrack,
            ),
          ],
        ),
      ),
    );
  }

  Widget _queueRow(
    BuildContext context,
    EchoTrack track,
    int index, {
    required bool editable,
    int? dragIndex,
  }) {
    final l10n = context.l10n;
    final current = index == _player.index;
    final queueLength = _player.queue.length;
    // A gated explicit row never renders its metadata here
    // either; the player hides such entries from the queue,
    // so this only fires if state raced the gate.
    if (!_trackVisible(track)) return const SizedBox.shrink();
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
        // Only upcoming rows are editable (MEDIUM-3): the
        // current track cannot be moved or removed from Up
        // next, played rows are history, and move-up stops
        // at the current-track boundary instead of crossing
        // into what already played.
        trailing: editable
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dragIndex != null)
                    ReorderableDragStartListener(
                      index: dragIndex,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: l10n.echoMoveUp,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.keyboard_arrow_up_rounded,
                    ),
                    onPressed: index <= _player.index + 1
                        ? null
                        : () =>
                              _player.moveInQueue(index, index - 1),
                  ),
                  IconButton(
                    tooltip: l10n.echoMoveDown,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                    ),
                    onPressed: index + 1 >= queueLength
                        ? null
                        : () =>
                              _player.moveInQueue(index, index + 1),
                  ),
                  IconButton(
                    tooltip: l10n.echoRemoveFromQueue,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () =>
                        _player.removeFromQueue(index),
                  ),
                ],
              )
            : null,
        onTap: current ? null : () => _player.jumpTo(index),
      ),
    );
  }
}
