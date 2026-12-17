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

/// One queue entry. The same track object may be queued more
/// than once, so entries carry a unique id: removing, moving
/// or unshuffling one occurrence must never disturb its twin
/// (R76 review MEDIUM-3).
class _QueueEntry {
  const _QueueEntry(this.id, this.track);
  final int id;
  final EchoTrack track;
}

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
    void Function(EchoTrack track, String? profileId)? onTrackStarted,
    void Function(
      List<EchoTrack> queue,
      int index,
      bool shuffle,
      EchoRepeatMode repeat,
      String? profileId,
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
    _manager.onAdultGateClosed = _handleAdultGateClosed;
  }

  final EchoManager _manager;
  final EchoAudioBackend _backend;
  final Future<void> Function()? _onBeforePlay;
  final void Function(EchoTrack? track, EchoPlaybackState state)?
  _onPublish;
  final void Function(EchoTrack track, String? profileId)? _onTrackStarted;
  final void Function(
    List<EchoTrack> queue,
    int index,
    bool shuffle,
    EchoRepeatMode repeat,
    String? profileId,
  )?
  _onQueueChanged;
  final Random _random;

  late final StreamSubscription<bool> _completedSub;
  late final StreamSubscription<Duration> _positionSub;
  late final StreamSubscription<Duration> _durationSub;

  List<_QueueEntry> _entries = const [];

  /// Entry ids in the order the queue was handed over, before
  /// shuffle. Always a permutation of the live entries:
  /// play-next inserts after the current entry, reorder moves
  /// the entry here too, clear-upcoming and remove drop
  /// exactly their entries — so unshuffling restores the
  /// order the listener actually arranged, duplicates and
  /// all (MEDIUM-3).
  List<int> _sourceOrder = const [];
  int _nextEntryId = 0;
  int _index = -1;
  bool _shuffle = false;
  EchoRepeatMode _repeat = EchoRepeatMode.off;

  /// True for a restored (or pause-cancelled) queue that has
  /// not resolved a stream yet: resume must resolve fresh
  /// instead of pressing play on an empty backend.
  bool _needsResolve = false;
  String? _profileId;
  EchoPlaybackState _state = EchoPlaybackState.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  int _generation = 0;
  bool _disposed = false;

  EchoPlaybackState get state => _state;
  EchoTrack? get current =>
      _index >= 0 && _index < _entries.length ? _entries[_index].track : null;
  List<EchoTrack> get queue =>
      List.unmodifiable([for (final entry in _entries) entry.track]);
  int get index => _index;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get isPlaying => _state == EchoPlaybackState.playing;
  bool get shuffle => _shuffle;
  EchoRepeatMode get repeat => _repeat;
  bool get needsResolve => _needsResolve;
  bool get hasNext =>
      _entries.isNotEmpty &&
      (_index + 1 < _entries.length || _repeat == EchoRepeatMode.all);
  bool get hasPrevious => _entries.isNotEmpty && _index > 0;

  bool get _gateClosed => !_manager.nsfwAllowed;
  bool _gated(EchoTrack track) => track.isExplicit && _gateClosed;

  void _queueChanged() {
    _onQueueChanged?.call(queue, _index, _shuffle, _repeat, _profileId);
  }

  void _setState(EchoPlaybackState state) {
    _state = state;
    _onPublish?.call(current, state);
    publishHook?.call(current, state);
    if (!_disposed) notifyListeners();
  }

  _QueueEntry _entry(EchoTrack track) => _QueueEntry(_nextEntryId++, track);

  /// Caps [tracks] to the queue limit by windowing around
  /// [startIndex], so the chosen track is always inside the
  /// window and keeps its identity as current — never a
  /// RangeError or a silently different track when the list
  /// is longer than the cap (MEDIUM-4).
  ({List<EchoTrack> tracks, int index}) _cappedWindow(
    List<EchoTrack> tracks,
    int startIndex,
  ) {
    if (tracks.length <= echoMaxQueueTracks) {
      return (tracks: tracks, index: startIndex);
    }
    final start = (startIndex - echoMaxQueueTracks ~/ 2).clamp(
      0,
      tracks.length - echoMaxQueueTracks,
    );
    return (
      tracks: tracks.sublist(start, start + echoMaxQueueTracks),
      index: startIndex - start,
    );
  }

  /// Plays [queue] starting at [startIndex]. Rapid track
  /// changes are generation-guarded: a resolve that lands
  /// after a newer play/stop is discarded, never opened.
  /// Explicit tracks are gated here too (MEDIUM-5): a gated
  /// chosen track refuses the whole play, and gated upcoming
  /// tracks are dropped from the queue instead of surfacing
  /// in the queue UI or failing at resolve time.
  Future<void> playQueue(List<EchoTrack> queue, int startIndex) async {
    if (queue.isEmpty || startIndex < 0 || startIndex >= queue.length) {
      return;
    }
    if (_gated(queue[startIndex])) return;
    var tracks = queue;
    var chosen = startIndex;
    if (_gateClosed) {
      tracks = [];
      chosen = 0;
      for (var i = 0; i < queue.length; i++) {
        if (queue[i].isExplicit) continue;
        if (i == startIndex) chosen = tracks.length;
        tracks.add(queue[i]);
      }
    }
    final window = _cappedWindow(tracks, chosen);
    final entries = [for (final track in window.tracks) _entry(track)];
    _sourceOrder = [for (final entry in entries) entry.id];
    if (_shuffle && entries.length > 1) {
      // The chosen track plays first; the rest shuffle behind
      // it instead of the tap landing somewhere random.
      final rest = [...entries]..removeAt(window.index);
      rest.shuffle(_random);
      _entries = List.unmodifiable([entries[window.index], ...rest]);
      _index = 0;
    } else {
      _entries = List.unmodifiable(entries);
      _index = window.index;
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
  /// gate again. No-op while a queue for the same profile is
  /// already loaded; a queue left over from another profile
  /// is replaced, never carried across (LOW: restore on
  /// profile change). Gated explicit tracks are filtered with
  /// the same landing rule as the saved-queue read, and
  /// duplicates survive.
  void restoreQueue(EchoQueueSnapshot snapshot) {
    if (snapshot.tracks.isEmpty) return;
    if (_entries.isNotEmpty &&
        _profileId == _manager.currentProfileId) {
      return;
    }
    if (_entries.isNotEmpty) {
      _generation++;
      unawaited(_backend.stop().catchError((Object _) {}));
    }
    final tracks = <EchoTrack>[];
    int? index;
    int? firstVisibleAfter;
    var lastVisibleBefore = 0;
    final rawIndex = snapshot.index.clamp(0, snapshot.tracks.length - 1);
    for (var i = 0; i < snapshot.tracks.length; i++) {
      if (_gated(snapshot.tracks[i])) continue;
      if (i < rawIndex) lastVisibleBefore = tracks.length;
      if (i == rawIndex) index = tracks.length;
      if (i > rawIndex) firstVisibleAfter ??= tracks.length;
      tracks.add(snapshot.tracks[i]);
    }
    if (tracks.isEmpty) return;
    final window = _cappedWindow(
      tracks,
      index ?? firstVisibleAfter ?? lastVisibleBefore,
    );
    _entries = List.unmodifiable([
      for (final track in window.tracks) _entry(track),
    ]);
    _sourceOrder = [for (final entry in _entries) entry.id];
    _index = window.index;
    _shuffle = snapshot.shuffle;
    _repeat = snapshot.repeat;
    _needsResolve = true;
    _profileId = _manager.currentProfileId;
    activeInstance = this;
    _position = Duration.zero;
    _duration = Duration.zero;
    _setState(EchoPlaybackState.paused);
  }

  void setShuffle(bool enabled) {
    if (_shuffle == enabled) return;
    _shuffle = enabled;
    if (_entries.length > 1 && _index >= 0) {
      final played = _entries.sublist(0, _index + 1);
      final upcoming = _entries.sublist(_index + 1);
      if (enabled) {
        upcoming.shuffle(_random);
      } else {
        // Restore the handed-over (and listener-arranged)
        // order for what has not played yet; played history
        // keeps its actual order. Entry ids make duplicates
        // exact instead of collapsing by track identity.
        final rank = <int, int>{
          for (var i = 0; i < _sourceOrder.length; i++) _sourceOrder[i]: i,
        };
        upcoming.sort(
          (a, b) => (rank[a.id] ?? 1 << 30).compareTo(rank[b.id] ?? 1 << 30),
        );
      }
      _entries = List.unmodifiable([...played, ...upcoming]);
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

  /// Inserts [track] right after the current one, in both the
  /// play order and the source order (after the current
  /// entry), so unshuffling keeps it where the listener put
  /// it. With no queue it simply starts playing, like tapping
  /// the track. A gated explicit track is refused (MEDIUM-5).
  Future<void> playNext(EchoTrack track) async {
    if (_gated(track)) return;
    if (_entries.isEmpty || _index < 0) {
      await playQueue([track], 0);
      return;
    }
    if (_entries.length >= echoMaxQueueTracks) return;
    final entry = _entry(track);
    final entries = [..._entries]..insert(_index + 1, entry);
    _entries = List.unmodifiable(entries);
    final source = [..._sourceOrder];
    final currentSourceAt = source.indexOf(_entries[_index].id);
    source.insert(
      currentSourceAt < 0 ? source.length : currentSourceAt + 1,
      entry.id,
    );
    _sourceOrder = source;
    _queueChanged();
    notifyListeners();
  }

  /// Appends [track] to the end of the queue. With no queue
  /// it starts playing, so an added track is never stranded
  /// in a silent idle queue. A gated explicit track is
  /// refused (MEDIUM-5).
  Future<void> addToQueue(EchoTrack track) async {
    if (_gated(track)) return;
    if (_entries.isEmpty || _index < 0) {
      await playQueue([track], 0);
      return;
    }
    if (_entries.length >= echoMaxQueueTracks) return;
    final entry = _entry(track);
    _entries = List.unmodifiable([..._entries, entry]);
    _sourceOrder = [..._sourceOrder, entry.id];
    _queueChanged();
    notifyListeners();
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= _entries.length || index == _index) return;
    if (_gated(_entries[index].track)) return;
    _index = index;
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  /// Removes one queue entry — exactly that occurrence, even
  /// when the same track object is queued twice. Removing the
  /// current track while playing moves to the next one
  /// (wrapping under repeat-all) or stops when nothing
  /// remains; removing it while paused lands paused on the
  /// next entry and never autoplays (MEDIUM-2).
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _entries.length) return;
    final removed = _entries[index];
    final entries = [..._entries]..removeAt(index);
    _sourceOrder = [
      for (final id in _sourceOrder)
        if (id != removed.id) id,
    ];
    if (entries.isEmpty) {
      await stop();
      return;
    }
    if (index < _index) {
      _index--;
      _entries = List.unmodifiable(entries);
      _queueChanged();
      notifyListeners();
      return;
    }
    if (index > _index) {
      _entries = List.unmodifiable(entries);
      _queueChanged();
      notifyListeners();
      return;
    }
    // Removed the current track.
    final wasPlaying =
        _state == EchoPlaybackState.playing ||
        _state == EchoPlaybackState.resolving;
    _entries = List.unmodifiable(entries);
    if (_index >= entries.length) {
      if (_repeat == EchoRepeatMode.all) {
        _index = 0;
      } else if (wasPlaying) {
        await stop();
        return;
      } else {
        // Paused at the end: land on the new last entry,
        // still paused, instead of discarding the queue.
        _index = entries.length - 1;
      }
    }
    _queueChanged();
    if (wasPlaying) {
      _needsResolve = false;
      await _playCurrent();
    } else {
      // Paused/error/restored: the backend may still hold the
      // removed track, so resume must resolve the new current
      // fresh — and nothing starts playing on its own.
      _generation++;
      _needsResolve = true;
      _position = Duration.zero;
      _duration = Duration.zero;
      try {
        await _backend.stop();
      } catch (_) {}
      _setState(EchoPlaybackState.paused);
    }
  }

  /// Reorders the queue, keeping the current track current.
  /// The moved entry also moves in the source order (before
  /// the entry that now follows it), so an explicit reorder
  /// survives an unshuffle instead of being undone by it.
  void moveInQueue(int from, int to) {
    if (from < 0 ||
        from >= _entries.length ||
        to < 0 ||
        to >= _entries.length ||
        from == to) {
      return;
    }
    final entries = [..._entries];
    final moved = entries.removeAt(from);
    entries.insert(to, moved);
    _entries = List.unmodifiable(entries);
    final source = [..._sourceOrder]..remove(moved.id);
    if (to + 1 < entries.length) {
      final followerAt = source.indexOf(entries[to + 1].id);
      source.insert(followerAt < 0 ? source.length : followerAt, moved.id);
    } else {
      source.add(moved.id);
    }
    _sourceOrder = source;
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

  /// Drops everything after the current track, from both the
  /// play order and the source order, so cleared tracks
  /// cannot reappear on unshuffle.
  void clearUpcoming() {
    if (_index < 0 || _index + 1 >= _entries.length) return;
    _entries = List.unmodifiable(_entries.sublist(0, _index + 1));
    final kept = {for (final entry in _entries) entry.id};
    _sourceOrder = [
      for (final id in _sourceOrder)
        if (kept.contains(id)) id,
    ];
    _queueChanged();
    notifyListeners();
  }

  Future<void> _playCurrent() async {
    final track = current;
    if (track == null) return;
    if (_gated(track)) {
      // The gate closed under this queue: stop now and keep
      // the persisted queue, which restores filtered while
      // the gate stays closed (MEDIUM-5).
      await stop(clearPersistedQueue: false);
      return;
    }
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
      _onTrackStarted?.call(track, _profileId);
    } catch (_) {
      if (generation != _generation || _disposed) return;
      _setState(EchoPlaybackState.error);
    }
  }

  Future<void> pause() async {
    if (_state == EchoPlaybackState.resolving) {
      // A pause tap while resolving cancels the resolve and
      // keeps the queue paused (LOW): the track must not
      // start a moment later, and the queue is not discarded
      // for a pause. Resume resolves fresh.
      _generation++;
      _needsResolve = true;
      try {
        await _backend.stop();
      } catch (_) {}
      _setState(EchoPlaybackState.paused);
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

  Future<void> toggle() => isPlaying ||
          _state == EchoPlaybackState.resolving
      ? pause()
      : (_state == EchoPlaybackState.paused ? resume() : Future.value());

  Future<void> seek(Duration position) async {
    if (_state != EchoPlaybackState.playing &&
        _state != EchoPlaybackState.paused) {
      return;
    }
    if (_needsResolve) return;
    final generation = _generation;
    await _backend.seek(position);
    if (generation != _generation || _disposed) return;
    _position = position;
    // Re-publish so the media session position follows a
    // seek while paused (R59 review LOW-3).
    _setState(_state);
  }

  Future<void> next() async {
    if (_entries.isEmpty) return;
    if (_index + 1 >= _entries.length) {
      if (_repeat == EchoRepeatMode.all && _entries.length > 1) {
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
    if (_entries.isEmpty) return;
    if (_position > const Duration(seconds: 3) && !_needsResolve) {
      await seek(Duration.zero);
      return;
    }
    if (_index <= 0) {
      if (_repeat == EchoRepeatMode.all && _entries.length > 1) {
        _index = _entries.length - 1;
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
    if (_index + 1 >= _entries.length) {
      if (_repeat != EchoRepeatMode.all) {
        await stop();
        return;
      }
      if (_shuffle && _entries.length > 1) {
        // Reshuffle for the next lap, never opening with the
        // track that just finished.
        final last = current;
        final entries = [..._entries]..shuffle(_random);
        if (last != null &&
            echoTrackIdentity(entries.first.track) ==
                echoTrackIdentity(last)) {
          entries.add(entries.removeAt(0));
        }
        _entries = List.unmodifiable(entries);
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
    _entries = const [];
    _sourceOrder = const [];
    _index = -1;
    _needsResolve = false;
    // Publish the cleared queue under the profile it belonged
    // to, before forgetting that profile.
    if (clearPersistedQueue) _queueChanged();
    _profileId = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    try {
      await _backend.stop();
    } catch (_) {}
    _setState(EchoPlaybackState.idle);
  }

  /// Disable/master-off/remove of an extension: if it owns
  /// the current track, playback stops immediately; otherwise
  /// its entries are purged from the queue (played and
  /// upcoming) so a later next cannot resolve through a dead
  /// extension or keep showing its tracks (LOW). Other
  /// extensions are untouched.
  void stopForExtension(String artifactKey) {
    if (current?.extensionKey == artifactKey) {
      unawaited(stop());
      return;
    }
    if (_entries.every((e) => e.track.extensionKey != artifactKey)) return;
    final currentId = _index >= 0 ? _entries[_index].id : null;
    _entries = List.unmodifiable([
      for (final entry in _entries)
        if (entry.track.extensionKey != artifactKey) entry,
    ]);
    final kept = {for (final entry in _entries) entry.id};
    _sourceOrder = [
      for (final id in _sourceOrder)
        if (kept.contains(id)) id,
    ];
    _index = currentId == null
        ? -1
        : _entries.indexWhere((e) => e.id == currentId);
    _queueChanged();
    notifyListeners();
  }

  /// 18+ gate closed (MEDIUM-5): an unplayable current track
  /// stops playback; otherwise gated explicit entries are
  /// purged from the live queue so their titles leave the
  /// queue UI and next cannot reach them. The persisted
  /// queue is deliberately not rewritten here, so it restores
  /// whole when the gate reopens.
  void _handleAdultGateClosed() {
    final track = current;
    if (track != null && !_manager.isTrackPlayable(track, _profileId)) {
      unawaited(stop(clearPersistedQueue: false));
      return;
    }
    if (_entries.every((e) => !_gated(e.track))) return;
    final currentId = _index >= 0 ? _entries[_index].id : null;
    _entries = List.unmodifiable([
      for (final entry in _entries)
        if (entry.id == currentId || !_gated(entry.track)) entry,
    ]);
    final kept = {for (final entry in _entries) entry.id};
    _sourceOrder = [
      for (final id in _sourceOrder)
        if (kept.contains(id)) id,
    ];
    _index = currentId == null
        ? -1
        : _entries.indexWhere((e) => e.id == currentId);
    notifyListeners();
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
