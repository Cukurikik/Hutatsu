import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'echo_library.dart';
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

/// Music playback surface (ronde 59, queue completed in
/// ronde 76): shuffle/repeat/play-next/add-to-queue/reorder/
/// remove, play/pause/next/previous/seek/stop, and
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
    void Function(EchoTrack track)? onTrackStarted,
    void Function(
      List<EchoTrack> queue,
      int index,
      bool shuffle,
      EchoRepeatMode repeat,
    )?
    onQueueChanged,
    Random? random,
  }) : _manager = manager,
       _backend = backend ?? MediaKitEchoBackend(),
       _onBeforePlay = onBeforePlay,
       _onPublish = onPublish,
       _onTrackStarted = onTrackStarted,
       _onQueueChanged = onQueueChanged,
       _random = random ?? Random() {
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
    _manager.onExtensionStopped = stopForExtension;
    _manager.onPlaybackMustStop = () {
      if (current != null || _state != EchoPlaybackState.idle) {
        // Profile context changed: the persisted queue belongs
        // to the old profile and must survive for its return;
        // clearing it here would erase the new profile's queue.
        unawaited(stop(clearPersistedQueue: false));
      }
    };
    _manager.onAdultGateClosed = () {
      final track = current;
      if (track != null && !_manager.isTrackPlayable(track, _profileId)) {
        // Gate closed: playback stops now; the persisted queue
        // stays but restores filtered while the gate is closed.
        unawaited(stop(clearPersistedQueue: false));
      }
    };
  }

  final EchoManager _manager;
  final EchoAudioBackend _backend;
  final Future<void> Function()? _onBeforePlay;
  final void Function(EchoTrack? track, EchoPlaybackState state)?
  _onPublish;
  final void Function(EchoTrack track)? _onTrackStarted;
  final void Function(
    List<EchoTrack> queue,
    int index,
    bool shuffle,
    EchoRepeatMode repeat,
  )?
  _onQueueChanged;
  final Random _random;

  late final StreamSubscription<bool> _completedSub;
  late final StreamSubscription<Duration> _positionSub;
  late final StreamSubscription<Duration> _durationSub;

  List<EchoTrack> _queue = const [];

  /// The order the queue was handed over in, before shuffle.
  /// Unshuffling restores the upcoming tracks to this order;
  /// play-next/additions append to both orders.
  List<EchoTrack> _sourceOrder = const [];
  int _index = -1;
  bool _shuffle = false;
  EchoRepeatMode _repeat = EchoRepeatMode.off;

  /// True for a restored queue that has not resolved a stream
  /// yet: resume must resolve fresh instead of pressing play
  /// on an empty backend.
  bool _needsResolve = false;
  String? _profileId;
  EchoPlaybackState _state = EchoPlaybackState.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  int _generation = 0;
  bool _disposed = false;

  EchoPlaybackState get state => _state;
  EchoTrack? get current =>
      _index >= 0 && _index < _queue.length ? _queue[_index] : null;
  List<EchoTrack> get queue => _queue;
  int get index => _index;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get isPlaying => _state == EchoPlaybackState.playing;
  bool get shuffle => _shuffle;
  EchoRepeatMode get repeat => _repeat;
  bool get hasNext =>
      _queue.isNotEmpty &&
      (_index + 1 < _queue.length || _repeat == EchoRepeatMode.all);
  bool get hasPrevious => _queue.isNotEmpty && _index > 0;

  void _queueChanged() {
    _onQueueChanged?.call(_queue, _index, _shuffle, _repeat);
  }

  void _setState(EchoPlaybackState state) {
    _state = state;
    _onPublish?.call(current, state);
    publishHook?.call(current, state);
    if (!_disposed) notifyListeners();
  }

  /// Plays [queue] starting at [startIndex]. Rapid track
  /// changes are generation-guarded: a resolve that lands
  /// after a newer play/stop is discarded, never opened.
  Future<void> playQueue(List<EchoTrack> queue, int startIndex) async {
    if (queue.isEmpty || startIndex < 0 || startIndex >= queue.length) {
      return;
    }
    final capped = queue.take(echoMaxQueueTracks).toList();
    _sourceOrder = List.unmodifiable(capped);
    if (_shuffle && capped.length > 1) {
      // The chosen track plays first; the rest shuffle behind
      // it instead of the tap landing somewhere random.
      final rest = [...capped]..removeAt(startIndex);
      rest.shuffle(_random);
      _queue = List.unmodifiable([capped[startIndex], ...rest]);
      _index = 0;
    } else {
      _queue = List.unmodifiable(capped);
      _index = startIndex.clamp(0, capped.length - 1);
    }
    _needsResolve = false;
    activeInstance = this;
    _profileId = _manager.currentProfileId;
    _queueChanged();
    await _playCurrent();
  }

  /// Restores a persisted queue without playing or resolving
  /// anything. The surface shows it paused; resume resolves
  /// the stream fresh through the extension, honouring every
  /// gate again. No-op while something is already queued.
  void restoreQueue(EchoQueueSnapshot snapshot) {
    if (_queue.isNotEmpty || snapshot.tracks.isEmpty) return;
    _queue = List.unmodifiable(snapshot.tracks);
    _sourceOrder = _queue;
    _index = snapshot.index.clamp(0, _queue.length - 1);
    _shuffle = snapshot.shuffle;
    _repeat = snapshot.repeat;
    _needsResolve = true;
    _profileId = _manager.currentProfileId;
    activeInstance = this;
    _setState(EchoPlaybackState.paused);
  }

  void setShuffle(bool enabled) {
    if (_shuffle == enabled) return;
    _shuffle = enabled;
    if (_queue.length > 1 && _index >= 0) {
      final played = _queue.sublist(0, _index + 1);
      final upcoming = _queue.sublist(_index + 1);
      if (enabled) {
        upcoming.shuffle(_random);
      } else {
        // Restore the handed-over order for what has not
        // played yet; played history keeps its actual order.
        final rank = <String, int>{
          for (var i = 0; i < _sourceOrder.length; i++)
            echoTrackIdentity(_sourceOrder[i]): i,
        };
        upcoming.sort(
          (a, b) => (rank[echoTrackIdentity(a)] ?? 1 << 30).compareTo(
            rank[echoTrackIdentity(b)] ?? 1 << 30,
          ),
        );
      }
      _queue = List.unmodifiable([...played, ...upcoming]);
    }
    _queueChanged();
    notifyListeners();
  }

  void setRepeat(EchoRepeatMode mode) {
    if (_repeat == mode) return;
    _repeat = mode;
    _queueChanged();
    notifyListeners();
  }

  void cycleRepeat() => setRepeat(switch (_repeat) {
    EchoRepeatMode.off => EchoRepeatMode.all,
    EchoRepeatMode.all => EchoRepeatMode.one,
    EchoRepeatMode.one => EchoRepeatMode.off,
  });

  /// Inserts [track] right after the current one. With no
  /// queue it simply starts playing, like tapping the track.
  Future<void> playNext(EchoTrack track) async {
    if (_queue.isEmpty || _index < 0) {
      await playQueue([track], 0);
      return;
    }
    if (_queue.length >= echoMaxQueueTracks) return;
    final queue = [..._queue]..insert(_index + 1, track);
    _queue = List.unmodifiable(queue);
    _sourceOrder = List.unmodifiable([..._sourceOrder, track]);
    _queueChanged();
    notifyListeners();
  }

  /// Appends [track] to the end of the queue. With no queue
  /// it starts playing, so an added track is never stranded
  /// in a silent idle queue.
  Future<void> addToQueue(EchoTrack track) async {
    if (_queue.isEmpty || _index < 0) {
      await playQueue([track], 0);
      return;
    }
    if (_queue.length >= echoMaxQueueTracks) return;
    _queue = List.unmodifiable([..._queue, track]);
    _sourceOrder = List.unmodifiable([..._sourceOrder, track]);
    _queueChanged();
    notifyListeners();
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= _queue.length || index == _index) return;
    _index = index;
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  /// Removes one queue entry. Removing the current track
  /// moves to the next one (wrapping under repeat-all) or
  /// stops when nothing remains.
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    final removed = _queue[index];
    final queue = [..._queue]..removeAt(index);
    _sourceOrder = List.unmodifiable([
      for (final track in _sourceOrder)
        if (!identical(track, removed)) track,
    ]);
    if (queue.isEmpty) {
      await stop();
      return;
    }
    if (index < _index) {
      _index--;
      _queue = List.unmodifiable(queue);
      _queueChanged();
      notifyListeners();
      return;
    }
    if (index > _index) {
      _queue = List.unmodifiable(queue);
      _queueChanged();
      notifyListeners();
      return;
    }
    // Removed the current track.
    _queue = List.unmodifiable(queue);
    if (_index >= queue.length) {
      if (_repeat == EchoRepeatMode.all) {
        _index = 0;
      } else {
        await stop();
        return;
      }
    }
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  /// Reorders the queue, keeping the current track current.
  void moveInQueue(int from, int to) {
    if (from < 0 ||
        from >= _queue.length ||
        to < 0 ||
        to >= _queue.length ||
        from == to) {
      return;
    }
    final queue = [..._queue];
    final moved = queue.removeAt(from);
    queue.insert(to, moved);
    _queue = List.unmodifiable(queue);
    if (from == _index) {
      _index = to;
    } else if (from < _index && to >= _index) {
      _index--;
    } else if (from > _index && to <= _index) {
      _index++;
    }
    _queueChanged();
    notifyListeners();
  }

  /// Drops everything after the current track.
  void clearUpcoming() {
    if (_index < 0 || _index + 1 >= _queue.length) return;
    _queue = List.unmodifiable(_queue.sublist(0, _index + 1));
    _queueChanged();
    notifyListeners();
  }

  Future<void> _playCurrent() async {
    final track = current;
    if (track == null) return;
    final generation = ++_generation;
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
      );
      if (generation != _generation || _disposed) return;
      // Try each resolved stream in order (R59 review
      // LOW-3): one dead mirror must not fail the track.
      Object? lastError;
      var opened = false;
      for (final stream in streams) {
        try {
          await _backend.open(stream);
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
      await _backend.play();
      if (generation != _generation || _disposed) {
        await _backend.stop();
        return;
      }
      _setState(EchoPlaybackState.playing);
      _onTrackStarted?.call(track);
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
    if (track == null || !_manager.isTrackPlayable(track, _profileId)) {
      // Profile switched, extension disabled, or the 18+
      // gate closed while paused: resume is a new play and
      // honours the same gates (HIGH-1/HIGH-2).
      await stop();
      return;
    }
    if (_needsResolve) {
      // Restored queue: nothing is loaded in the backend, so
      // resume is a fresh resolve, never a bare play press.
      _needsResolve = false;
      await _playCurrent();
      return;
    }
    final generation = _generation;
    await _onBeforePlay?.call();
    if (generation != _generation ||
        _disposed ||
        _state != EchoPlaybackState.paused) {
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
    if (_state != EchoPlaybackState.playing &&
        _state != EchoPlaybackState.paused) {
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
      if (_repeat == EchoRepeatMode.all && _queue.length > 1) {
        _index = 0;
        _needsResolve = false;
        _queueChanged();
        await _playCurrent();
      } else if (_repeat == EchoRepeatMode.all) {
        await _playCurrent();
      } else {
        await stop();
      }
      return;
    }
    _index++;
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (_position > const Duration(seconds: 3) && !_needsResolve) {
      await seek(Duration.zero);
      return;
    }
    if (_index <= 0) {
      if (_repeat == EchoRepeatMode.all && _queue.length > 1) {
        _index = _queue.length - 1;
        _needsResolve = false;
        _queueChanged();
        await _playCurrent();
      } else {
        await seek(Duration.zero);
      }
      return;
    }
    _index--;
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  Future<void> _advance() async {
    if (_state != EchoPlaybackState.playing) return;
    if (_repeat == EchoRepeatMode.one) {
      // Resolve fresh on every repeat; a stream URL is never
      // replayed from memory past its own lifetime.
      await _playCurrent();
      return;
    }
    if (_index + 1 >= _queue.length) {
      if (_repeat != EchoRepeatMode.all) {
        await stop();
        return;
      }
      if (_shuffle && _queue.length > 1) {
        // Reshuffle for the next lap, never opening with the
        // track that just finished.
        final last = current;
        final queue = [..._queue]..shuffle(_random);
        if (last != null &&
            echoTrackIdentity(queue.first) == echoTrackIdentity(last)) {
          queue.add(queue.removeAt(0));
        }
        _queue = List.unmodifiable(queue);
      }
      _index = 0;
    } else {
      _index++;
    }
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  /// Stop means stop: generation invalidated, stream closed,
  /// queue cleared, idle published. Nothing seeds, buffers
  /// or resumes afterwards.
  Future<void> stop({bool clearPersistedQueue = true}) async {
    if (activeInstance == this) activeInstance = null;
    _generation++;
    _queue = const [];
    _sourceOrder = const [];
    _index = -1;
    _needsResolve = false;
    if (clearPersistedQueue) _queueChanged();
    _profileId = null;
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
    _disposed = true;
    _generation++;
    unawaited(_completedSub.cancel());
    unawaited(_positionSub.cancel());
    unawaited(_durationSub.cancel());
    unawaited(_backend.dispose());
    super.dispose();
  }
}
