import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import '../privacy/incognito_mode.dart';
import 'echo_manager.dart';
import 'echo_track.dart';

/// Audio backend seam so lifecycle tests run against a fake
/// instead of mpv. Production is media_kit audio-only
/// (`vo: 'null'`, the Piper TTS pattern) — no new player
/// dependency, and never a player from the video pool.
abstract interface class EchoAudioBackend {
  Future<void> open(EchoStream stream);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Stream<bool> get completed;
  Stream<Duration> get position;
  Stream<Duration> get duration;
  Future<void> dispose();
}

class MediaKitEchoBackend implements EchoAudioBackend {
  MediaKitEchoBackend()
    : _player = Player(
        configuration: const PlayerConfiguration(vo: 'null'),
      );

  final Player _player;

  @override
  Future<void> open(EchoStream stream) =>
      _player.open(Media(stream.url, httpHeaders: stream.headers));

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Stream<bool> get completed => _player.stream.completed;

  @override
  Stream<Duration> get position => _player.stream.position;

  @override
  Stream<Duration> get duration => _player.stream.duration;

  @override
  Future<void> dispose() => _player.dispose();
}

enum EchoPlaybackState { idle, resolving, playing, paused, error }

/// Minimal music playback surface (ronde 59): a queue of
/// search results, play/pause/next/previous/seek/stop, and
/// honest stop semantics — stop closes the stream, clears
/// the queue position and publishes idle; nothing keeps
/// playing in the background after stop, disable, master-off
/// or a profile switch. Background playback while the app is
/// alive rides the shared audio handler (see SystemTts
/// arbitration); process death ends playback, no resume is
/// invented.
class EchoPlayer extends ChangeNotifier {
  /// The player currently holding a queue, for the shared
  /// audio handler's arbitration (SystemTts routes media
  /// controls here while music is active; TTS starting stops
  /// music, music starting stops TTS).
  static EchoPlayer? activeInstance;

  /// Set by the shared audio handler once it exists, so
  /// music publishes to the same notification/session as
  /// novel TTS instead of a second AudioService.
  static void Function(EchoTrack? track, EchoPlaybackState state)?
  publishHook;

  EchoPlayer({
    required EchoManager manager,
    EchoAudioBackend? backend,
    Future<void> Function()? onBeforePlay,
    void Function(EchoTrack? track, EchoPlaybackState state)? onPublish,
  }) : _manager = manager,
       _backend = backend ?? MediaKitEchoBackend(),
       _onBeforePlay = onBeforePlay,
       _onPublish = onPublish {
    _completedSub = _backend.completed.listen((done) {
      if (done) unawaited(_advance());
    });
    _positionSub = _backend.position.listen((p) {
      _position = p;
      notifyListeners();
    });
    _durationSub = _backend.duration.listen((d) {
      _duration = d;
      notifyListeners();
    });
    // Registered in the manager's listener sets and removed
    // on dispose: a second player never unwires this one,
    // and this one's dispose never unwires the second.
    _manager.addExtensionStoppedListener(stopForExtension);
    _manager.addPlaybackMustStopListener(_onPlaybackMustStop);
    _manager.addAdultGateClosedListener(_onAdultGateClosed);
    IncognitoMode.notifier.addListener(_onIncognitoChanged);
  }

  final EchoManager _manager;
  final EchoAudioBackend _backend;
  final Future<void> Function()? _onBeforePlay;
  final void Function(EchoTrack? track, EchoPlaybackState state)?
  _onPublish;

  late final StreamSubscription<bool> _completedSub;
  late final StreamSubscription<Duration> _positionSub;
  late final StreamSubscription<Duration> _durationSub;

  List<EchoTrack> _queue = const [];
  int _index = -1;
  String? _profileId;

  /// Actual viewer who claimed the queue, beside the
  /// effective bucket [_profileId]: the bucket aliases
  /// uses-primary/guest/other-account-default onto `default`,
  /// so bucket-only checks passed for the previous viewer
  /// during the switch window (R78 review LOW).
  String? _viewerIdentity;
  EchoPlaybackState _state = EchoPlaybackState.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  int _generation = 0;
  bool _disposed = false;
  bool _isLive = false;

  void _onPlaybackMustStop() {
    if (current != null || _state != EchoPlaybackState.idle) {
      unawaited(stop());
    }
  }

  bool _playable(EchoTrack track) => _manager.isTrackPlayable(
    track,
    _profileId,
    viewerIdentity: _viewerIdentity,
  );

  void _onAdultGateClosed() {
    final track = current;
    if (track != null && !_playable(track)) {
      unawaited(stop());
    }
  }

  /// Incognito flips re-publish immediately so the shared
  /// notification turns generic (or back) without waiting
  /// for the next state change. Playback itself continues:
  /// incognito suppresses recording and naming, not listening.
  void _onIncognitoChanged() {
    if (_disposed || current == null) return;
    _setState(_state);
  }

  EchoPlaybackState get state => _state;
  EchoTrack? get current =>
      _index >= 0 && _index < _queue.length ? _queue[_index] : null;
  List<EchoTrack> get queue => _queue;
  int get index => _index;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get isPlaying => _state == EchoPlaybackState.playing;

  /// The opened stream is live radio: seek is inert.
  bool get isLive => _isLive;

  void _setState(EchoPlaybackState state) {
    _state = state;
    _onPublish?.call(current, state);
    publishHook?.call(current, state);
    if (!_disposed) notifyListeners();
  }

  /// Plays [queue] starting at [startIndex]. Rapid track
  /// changes are generation-guarded: a resolve that lands
  /// after a newer play/stop is discarded, never opened.
  /// The queue is CLAIMED synchronously, before any await:
  /// a stop or a newer playQueue landing while the previous
  /// player is still stopping wins, and this call then
  /// aborts instead of resurrecting its queue afterwards
  /// (R78 review).
  Future<void> playQueue(List<EchoTrack> queue, int startIndex) async {
    if (queue.isEmpty || startIndex < 0 || startIndex >= queue.length) {
      return;
    }
    final profileId = _manager.currentProfileId;
    final viewerIdentity = _manager.currentViewerIdentity;
    // Gate BEFORE the claim publishes anything: a track the
    // current context may not play (explicit while shut,
    // unknown for Kids, catalog while guest, extension
    // inactive) must never reach the notification/session
    // or the mini-bar, not even as a resolving title that
    // errors a moment later (R78 review LOW). The error
    // publishes with no track attached.
    if (!_manager.isTrackPlayable(
      queue[startIndex],
      profileId,
      viewerIdentity: viewerIdentity,
    )) {
      final claim = ++_generation;
      _queue = const [];
      _index = -1;
      _profileId = null;
      _viewerIdentity = null;
      _isLive = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      final other = activeInstance;
      activeInstance = this;
      _setState(EchoPlaybackState.error);
      if (other != null && other != this) await other.stop();
      if (claim != _generation || _disposed) return;
      try {
        await _backend.stop();
      } catch (_) {}
      if (claim == _generation && !_disposed) {
        _setState(EchoPlaybackState.error);
      }
      return;
    }
    final claim = ++_generation;
    _queue = List.unmodifiable(queue);
    _index = startIndex;
    _profileId = profileId;
    _viewerIdentity = viewerIdentity;
    _isLive = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    final other = activeInstance;
    activeInstance = this;
    _setState(EchoPlaybackState.resolving);
    // Singleton surface: another player holding a queue
    // stops first, so two queues never publish or play.
    if (other != null && other != this) await other.stop();
    if (claim != _generation || _disposed) return;
    await _playCurrent();
  }

  Future<void> _playCurrent() async {
    final track = current;
    if (track == null) return;
    // Next/previous/advance land here with the index already
    // moved: re-check the gate before the resolving state
    // publishes the new track's title anywhere.
    if (!_playable(track)) {
      await stop();
      return;
    }
    final generation = ++_generation;
    _isLive = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _setState(EchoPlaybackState.resolving);
    try {
      // Arbitration: TTS/video yield before music starts, so
      // two audio surfaces never play at once.
      await _onBeforePlay?.call();
      if (generation != _generation || _disposed) return;
      final streams = await _manager.resolveStreams(
        track,
        profileId: _profileId,
        viewerIdentity: _viewerIdentity,
      );
      if (generation != _generation || _disposed) return;
      // Re-check the gate after resolve, before anything is
      // opened: a toggle/profile/guest change during resolve
      // must not let the track start under the new context.
      if (!_playable(track)) {
        await stop();
        return;
      }
      // Try each resolved stream in order (R59 review
      // LOW-3): one dead mirror must not fail the track.
      Object? lastError;
      var opened = false;
      for (final stream in streams) {
        try {
          if (!_playable(track)) {
            await stop();
            return;
          }
          await _backend.open(stream);
          _isLive = stream.isLive;
          opened = true;
          break;
        } catch (e) {
          lastError = e;
          if (generation != _generation || _disposed) return;
        }
      }
      if (!opened) throw lastError ?? StateError('no stream opened');
      if (generation != _generation || _disposed) {
        await _backend.stop();
        return;
      }
      if (!_playable(track)) {
        await stop();
        return;
      }
      await _backend.play();
      if (generation != _generation || _disposed) {
        await _backend.stop();
        return;
      }
      _setState(EchoPlaybackState.playing);
    } catch (_) {
      if (generation != _generation || _disposed) return;
      _setState(EchoPlaybackState.error);
    }
  }

  Future<void> pause() async {
    if (_state == EchoPlaybackState.resolving) {
      // A pause tap while resolving must not let the track
      // start a moment later: stop means stop.
      await stop();
      return;
    }
    if (_state != EchoPlaybackState.playing) return;
    final generation = _generation;
    await _backend.pause();
    if (generation != _generation || _disposed) {
      // Stop won the race (R59 review MEDIUM-2): a late pause
      // must not resurrect a paused state over an empty
      // queue, and the backend is stopped again in case the
      // pause landed after the stop natively.
      await _backend.stop();
      return;
    }
    _setState(EchoPlaybackState.paused);
  }

  Future<void> resume() async {
    if (_state != EchoPlaybackState.paused) return;
    final track = current;
    if (track == null || !_playable(track)) {
      // Profile switched, extension disabled, or the 18+
      // gate closed while paused: resume is a new play and
      // honours the same gates (HIGH-1/HIGH-2).
      await stop();
      return;
    }
    final generation = _generation;
    await _onBeforePlay?.call();
    if (generation != _generation ||
        _disposed ||
        _state != EchoPlaybackState.paused) {
      return;
    }
    // The yield above is an await: the gate may have closed
    // (or the profile switched) while TTS was yielding.
    if (!_playable(track)) {
      await stop();
      return;
    }
    await _backend.play();
    if (generation != _generation || _disposed) {
      await _backend.stop();
      return;
    }
    _setState(EchoPlaybackState.playing);
  }

  Future<void> toggle() =>
      isPlaying ? pause() : (_state == EchoPlaybackState.paused
          ? resume()
          : Future.value());

  Future<void> seek(Duration position) async {
    // Live radio has no seekable position: inert, including
    // the media-session seek and previous-track rewind.
    if (_isLive) return;
    if (_state != EchoPlaybackState.playing &&
        _state != EchoPlaybackState.paused) {
      return;
    }
    // Seek is playback control for the claiming viewer: in
    // the switch window it must not move the previous
    // viewer's track under the new one (alias bucket, R78
    // review LOW).
    final track = current;
    if (track == null || !_playable(track)) {
      await stop();
      return;
    }
    final generation = _generation;
    await _backend.seek(position);
    if (generation != _generation || _disposed) return;
    _position = position;
    // Re-publish so the media session position follows a
    // seek while paused (R59 review LOW-3).
    _setState(_state);
  }

  Future<void> next() async {
    if (_queue.isEmpty) return;
    if (_index + 1 >= _queue.length) {
      await stop();
      return;
    }
    _index++;
    await _playCurrent();
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (_index <= 0) {
      await seek(Duration.zero);
      return;
    }
    _index--;
    await _playCurrent();
  }

  Future<void> _advance() async {
    if (_state != EchoPlaybackState.playing) return;
    if (_index + 1 >= _queue.length) {
      await stop();
      return;
    }
    _index++;
    await _playCurrent();
  }

  /// Stop means stop: generation invalidated, stream closed,
  /// queue cleared, idle published. Nothing seeds, buffers
  /// or resumes afterwards.
  Future<void> stop() async {
    if (activeInstance == this) activeInstance = null;
    _generation++;
    _isLive = false;
    _queue = const [];
    _index = -1;
    _profileId = null;
    _viewerIdentity = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    try {
      await _backend.stop();
    } catch (_) {}
    _setState(EchoPlaybackState.idle);
  }

  /// Disable/master-off/remove of the playing extension stops
  /// playback immediately; other extensions are untouched.
  void stopForExtension(String artifactKey) {
    if (current?.extensionKey == artifactKey) {
      unawaited(stop());
    }
  }

  @override
  void dispose() {
    if (activeInstance == this) activeInstance = null;
    _manager.removeExtensionStoppedListener(stopForExtension);
    _manager.removePlaybackMustStopListener(_onPlaybackMustStop);
    _manager.removeAdultGateClosedListener(_onAdultGateClosed);
    IncognitoMode.notifier.removeListener(_onIncognitoChanged);
    _disposed = true;
    _generation++;
    unawaited(_completedSub.cancel());
    unawaited(_positionSub.cancel());
    unawaited(_durationSub.cancel());
    unawaited(_backend.dispose());
    super.dispose();
  }
}
