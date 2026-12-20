import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../core/async/latest_only.dart';
import '../../core/echo/echo_library.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_track.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/platform/apple_tv.dart';
import 'piper_engine.dart';
import 'piper_store.dart';
import 'tts_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

bool get supportsNovelTts =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        (defaultTargetPlatform == TargetPlatform.iOS && !isAppleTv));

/// EA3 media-session mapping for Echo music, pure so the
/// lockscreen/notification contract is unit-testable
/// without a platform handler: transport controls, seek
/// system actions (never for live radio), position+speed
/// for lockscreen extrapolation, shuffle/repeat modes and
/// the queue index.
PlaybackState echoMusicPlaybackState({
  required EchoPlaybackState state,
  required Duration position,
  required double speed,
  required bool shuffle,
  required EchoRepeatMode repeat,
  required int queueIndex,
  required bool isLive,
}) {
  final playing = state == EchoPlaybackState.playing;
  return PlaybackState(
    controls: [
      MediaControl.skipToPrevious,
      playing ? MediaControl.pause : MediaControl.play,
      MediaControl.skipToNext,
      MediaControl.stop,
    ],
    androidCompactActionIndices: const [0, 1, 2],
    systemActions: isLive
        ? const {}
        : const {
            MediaAction.seek,
            MediaAction.seekForward,
            MediaAction.seekBackward,
          },
    processingState: switch (state) {
      EchoPlaybackState.resolving => AudioProcessingState.loading,
      EchoPlaybackState.error => AudioProcessingState.error,
      EchoPlaybackState.idle => AudioProcessingState.idle,
      EchoPlaybackState.playing ||
      EchoPlaybackState.paused => AudioProcessingState.ready,
    },
    playing: playing,
    updatePosition: position,
    // Paused must not extrapolate: speed 0 pins the
    // lockscreen clock at updatePosition.
    speed: playing ? speed : 0,
    repeatMode: switch (repeat) {
      EchoRepeatMode.off => AudioServiceRepeatMode.none,
      EchoRepeatMode.all => AudioServiceRepeatMode.all,
      EchoRepeatMode.one => AudioServiceRepeatMode.one,
    },
    shuffleMode: shuffle
        ? AudioServiceShuffleMode.all
        : AudioServiceShuffleMode.none,
    queueIndex: queueIndex < 0 ? null : queueIndex,
  );
}

/// EA3: the MediaItem the session shows for one track.
/// Incognito names nothing (generic title, no artist,
/// album, art or track id); a cover that fails the
/// library's safe-cover rule is never handed to the
/// system to fetch. The backend duration wins over the
/// catalog duration when known, so the seek bar spans
/// the stream actually playing.
MediaItem echoMusicMediaItem(
  EchoTrack track, {
  required bool incognito,
  Duration backendDuration = Duration.zero,
  int? queueEntryId,
}) {
  // Queue occurrences need unique session ids: the same
  // track queued twice (or every incognito row) must not
  // collapse into one queue item. The entry id is a bare
  // counter, so incognito still names nothing.
  final occurrence = queueEntryId == null ? '' : ':$queueEntryId';
  if (incognito) {
    return MediaItem(id: 'echo:incognito$occurrence', title: 'Hutatsu');
  }
  final cover = track.coverUrl;
  final duration = backendDuration > Duration.zero
      ? backendDuration
      : (track.durationMs == null
            ? null
            : Duration(milliseconds: track.durationMs!));
  return MediaItem(
    id: 'echo:${track.extensionKey}:${track.id}$occurrence',
    title: track.title,
    artist: track.artistLine.isEmpty ? null : track.artistLine,
    album: track.album,
    duration: duration,
    artUri: cover != null && isSafeEchoCoverUrl(cover)
        ? Uri.tryParse(cover)
        : null,
  );
}

/// EA3 background rule: swiping the task away must not
/// kill music that is actually playing (the foreground
/// service/notification owns it then); a paused or
/// TTS-only session still stops with the task.
bool echoKeepPlayingOnTaskRemoved({
  required bool musicActive,
  required bool playing,
}) => musicActive && playing;

/// EA3: make sure the shared handler/session exists and
/// novel TTS has yielded before music (re)starts from a
/// player surface — a restored queue resumed from the
/// mini-bar or full player after process death otherwise
/// plays with no notification, lockscreen or media keys.
/// Best-effort: no handler on this platform must never
/// block in-app playback.
Future<void> ensureEchoMediaSession() async {
  try {
    // Bounded (P0 RB5): a hung audio-session init must never
    // leave a tapped station / resume silently unplayed.
    // Session failure is non-blocking for in-app playback.
    final handler = await SystemTts.instance().timeout(
      const Duration(seconds: 3),
    );
    await handler.yieldToMusic().timeout(const Duration(seconds: 3));
  } catch (_) {
    // In-app playback still works without the session.
  }
}

class SystemTts extends BaseAudioHandler implements TtsOutput {
  SystemTts._(this._session);

  static Future<SystemTts>? _initializing;

  static Future<SystemTts> instance() async {
    try {
      return await (_initializing ??= _init());
    } catch (_) {
      _initializing = null;
      rethrow;
    }
  }

  static Future<SystemTts> _init() async {
    final session = await AudioSession.instance;
    final handler = await AudioService.init(
      builder: () => SystemTts._(session),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.hutatsu.app.novel_tts',
        androidNotificationChannelName: 'Novel read-aloud',
        androidStopForegroundOnPause: false,
      ),
    );
    EchoPlayer.publishHook = handler._publishMusic;
    session.interruptionEventStream.listen((event) {
      if (event.begin) unawaited(handler.pause());
    });
    session.becomingNoisyEventStream.listen((_) => unawaited(handler.pause()));
    return handler;
  }

  final AudioSession _session;
  final FlutterTts _voice = FlutterTts();
  final bool _isIOS = defaultTargetPlatform == TargetPlatform.iOS;
  TtsCubit? _cubit;
  StreamSubscription<TtsState>? _subscription;
  Completer<bool>? _utterance;
  bool _initialized = false;
  bool _active = false;
  final _latestSpeech = LatestOnly();
  double? _speechSpeed;
  PiperEngine? _piper;
  VoiceId _voiceId = VoiceId('');

  /// The voice now in use: '' for the phone's own, else a Piper voice id.
  VoiceId get voiceId => _voiceId;

  /// Switch voice. Falls back to the phone's own voice if the downloaded one
  /// can't start; returns the id actually in use.
  Future<String> useVoice(EntityId id) async {
    if (id == EntityId(_voiceId) && (_piper != null || id.isEmpty)) return _voiceId;
    final old = _piper;
    _piper = null;
    await old?.dispose();
    _voiceId = VoiceId('');
    final voice = piperVoiceById(id);
    if (voice != null) {
      _piper = await PiperEngine.start(voice);
      if (_piper != null) _voiceId = VoiceId(id);
    }
    return _voiceId;
  }

  Future<void> attach(TtsCubit cubit) async {
    final previous = _cubit;
    if (previous != null && previous != cubit && !previous.isClosed) {
      await previous.stop();
    }
    await _subscription?.cancel();
    if (cubit.isClosed) return;
    _cubit = cubit;
    _subscription = cubit.stream.listen(_publish);
  }

  Future<void> detach(TtsCubit cubit) async {
    if (_cubit != cubit) return;
    _cubit = null;
    await _subscription?.cancel();
    _subscription = null;
    mediaItem.add(null);
  }

  void setChapter(EntityId id, String title, String chapter) {
    mediaItem.add(MediaItem(id: id, title: chapter, album: title));
  }

  /// Music (ronde 59) shares this handler/session: while an
  /// Echo queue is active, media controls route to music and
  /// the notification shows the track; TTS and music stop
  /// each other instead of playing at once.
  EchoPlayer? get _music {
    final player = EchoPlayer.activeInstance;
    if (player == null || player.current == null) return null;
    return player;
  }

  bool get musicActive => _music != null;

  /// Called before music starts: novel TTS yields and
  /// the shared session becomes a music session (EA3) —
  /// without configure+setActive, iOS background audio
  /// and Android audio focus/interruption handling never
  /// engage for music, only for TTS speech.
  Future<void> yieldToMusic() async {
    await _cubit?.stop();
    // The session stops being a speech session here:
    // _active must not keep claiming speech is configured,
    // or the next TTS activate() early-returns under the
    // music configuration and music-idle never releases.
    _active = false;
    await _pendingSessionRelease;
    try {
      await _session.configure(const AudioSessionConfiguration.music());
      _musicSessionActive = await _session.setActive(true);
    } catch (_) {
      // Session refusal must not block in-app playback.
      _musicSessionActive = false;
    }
  }

  bool _musicSessionActive = false;
  // An idle-music release still in flight: the next
  // setActive(true) (music or TTS) must land after it,
  // never be undone by it.
  Future<void>? _pendingSessionRelease;
  String? _lastQueueSignature;

  void _publishMusic(EchoTrack? track, EchoPlaybackState state) {
    if (track == null || state == EchoPlaybackState.idle) {
      _lastQueueSignature = null;
      queue.add(const []);
      mediaItem.add(null);
      playbackState.add(
        PlaybackState(
          controls: const [],
          processingState: AudioProcessingState.idle,
          playing: false,
        ),
      );
      // Music ended: release the music session unless TTS
      // is using it, so focus returns to other apps.
      if (_musicSessionActive && !_active) {
        _musicSessionActive = false;
        _pendingSessionRelease = _session
            .setActive(false)
            .catchError((_) => false);
      }
      return;
    }
    final player = _music;
    final incognito = IncognitoMode.on;
    mediaItem.add(
      echoMusicMediaItem(
        track,
        incognito: incognito,
        backendDuration: player?.duration ?? Duration.zero,
        queueEntryId:
            player != null &&
                player.index >= 0 &&
                player.index < player.queueEntryIds.length
            ? player.queueEntryIds[player.index]
            : null,
      ),
    );
    // Publish the queue to the session (lockscreen queue /
    // Android Auto style browsing) only when it actually
    // changed — position/state republishes must not churn
    // a 500-item queue through the platform channel.
    if (player != null) {
      final signature =
          '${player.queueEntryIds.join(',')}|$incognito';
      if (signature != _lastQueueSignature) {
        _lastQueueSignature = signature;
        final queuedTracks = player.queue;
        final entryIds = player.queueEntryIds;
        queue.add([
          for (var i = 0; i < queuedTracks.length; i++)
            echoMusicMediaItem(
              queuedTracks[i],
              incognito: incognito,
              queueEntryId: entryIds[i],
            ),
        ]);
      }
    }
    playbackState.add(
      echoMusicPlaybackState(
        state: state,
        position: player?.position ?? Duration.zero,
        speed: player?.rate ?? 1,
        shuffle: player?.shuffle ?? false,
        repeat: player?.repeat ?? EchoRepeatMode.off,
        queueIndex: player?.index ?? -1,
        isLive: player?.isLive ?? false,
      ),
    );
  }

  void _publish(TtsState state) {
    if (musicActive) return;
    final current = playbackState.value;
    final processing = state.stopped
        ? AudioProcessingState.idle
        : AudioProcessingState.ready;
    if (current.playing == state.playing &&
        current.speed == state.speed &&
        current.processingState == processing) {
      return;
    }
    playbackState.add(
      PlaybackState(
        controls: state.stopped
            ? const []
            : [
                MediaControl.skipToPrevious,
                state.playing ? MediaControl.pause : MediaControl.play,
                MediaControl.skipToNext,
                MediaControl.stop,
              ],
        androidCompactActionIndices: state.stopped ? null : const [0, 1, 2],
        processingState: processing,
        playing: state.playing,
        speed: state.speed,
      ),
    );
  }

  @override
  Future<bool> activate() async {
    // TTS starting stops music: one audio surface at a time.
    await _music?.stop();
    _musicSessionActive = false;
    // The stop above may have scheduled a session release;
    // it must settle before speech activates, or it would
    // deactivate the speech session right after.
    await _pendingSessionRelease;
    // Keep the session active through a chapter transition in the background.
    if (_active) return true;
    if (!_initialized) {
      if (_isIOS) {
        await _voice.autoStopSharedSession(false);
        // On iOS the plugin's awaited speak result never resolves on stop.
        _voice.setCompletionHandler(() => _finish(true));
      } else {
        await _voice.awaitSpeakCompletion(true);
      }
      _voice.setErrorHandler((_) => _finish(false));
      _initialized = true;
    }
    await _session.configure(const AudioSessionConfiguration.speech());
    return _active = await _session.setActive(true);
  }

  void _finish(bool success) {
    final pending = _utterance;
    _utterance = null;
    pending?.complete(success);
  }

  @override
  Future<bool> speak(
    String text,
    double speed,
    ValueChanged<TtsWord> onWord,
  ) async {
    final piper = _piper;
    if (piper != null) {
      final spoken = await piper.speak(text, speed, onWord);
      if (spoken != null) return spoken;
      // The voice failed on this sentence: use the phone's own from here on.
      _piper = null;
      _voiceId = VoiceId('');
      unawaited(piper.dispose());
    }
    final generation = _latestSpeech.next();
    if (_speechSpeed != speed) {
      await _voice.setSpeechRate(0.5 * novelNarrationBaseRate * speed);
      _speechSpeed = speed;
    }
    // Stay below the Android input cap even for source text without punctuation.
    final chunks = RegExp(
      r'.{1,1500}(?:\s|$)|.{1,1500}',
      unicode: true,
      dotAll: true,
    );
    for (final chunk in chunks.allMatches(text)) {
      if (!_latestSpeech.isCurrent(generation)) return false;
      final raw = chunk[0]!;
      final utterance = raw.trim();
      if (utterance.isEmpty) continue;
      final offset = chunk.start + raw.indexOf(utterance);
      _voice.setProgressHandler((spoken, start, end, word) {
        if (_latestSpeech.isCurrent(generation) &&
            spoken == utterance &&
            start >= 0 &&
            end > start &&
            end <= utterance.length &&
            !word.contains(RegExp(r'\s'))) {
          onWord((start: offset + start, end: offset + end));
        }
      });
      if (_isIOS) {
        final pending = _utterance = Completer<bool>();
        if (await _voice.speak(utterance) != 1) _finish(false);
        if (!await pending.future) return false;
      } else if (await _voice.speak(utterance) != 1) {
        return false;
      }
    }
    return _latestSpeech.isCurrent(generation);
  }

  @override
  void prefetch(List<String> upcoming, double speed) =>
      _piper?.prefetch(upcoming, speed);

  @override
  Future<void> halt() async {
    await _piper?.halt();
    _latestSpeech.invalidate();
    _finish(false);
    if (_initialized) await _voice.stop();
  }

  @override
  Future<void> deactivate() async {
    if (!_active) return;
    _active = false;
    await _session.setActive(false);
  }

  @override
  Future<void> play() async {
    final music = _music;
    if (music != null) return music.resume();
    return _cubit?.play();
  }

  @override
  Future<void> pause() async {
    final music = _music;
    if (music != null) return music.pause();
    return _cubit?.pause();
  }

  @override
  Future<void> stop() async {
    final music = _music;
    if (music != null) return music.stop();
    return _cubit?.stop();
  }

  @override
  Future<void> skipToNext() async {
    final music = _music;
    if (music != null) return music.next();
    return _cubit?.next();
  }

  @override
  Future<void> skipToPrevious() async {
    final music = _music;
    if (music != null) return music.previous();
    return _cubit?.previous();
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    // EA3: the queue is published to the session, so
    // tapping a lockscreen/Android-Auto queue entry must
    // actually jump (bounds/gating live in jumpTo).
    final music = _music;
    if (music != null) return music.jumpTo(index);
  }

  @override
  Future<void> seek(Duration position) async {
    final music = _music;
    if (music != null) return music.seek(position);
  }

  @override
  Future<void> fastForward() async {
    final music = _music;
    if (music != null) return music.seekBy(const Duration(seconds: 10));
    return _cubit?.next();
  }

  @override
  Future<void> rewind() async {
    final music = _music;
    if (music != null) return music.seekBy(const Duration(seconds: -10));
    return _cubit?.previous();
  }

  @override
  Future<void> seekForward(bool begin) async {
    if (begin) await fastForward();
  }

  @override
  Future<void> seekBackward(bool begin) async {
    if (begin) await rewind();
  }

  @override
  Future<void> setSpeed(double speed) async {
    final music = _music;
    if (music != null) {
      // The player only accepts its closed rate set; a
      // session speed request lands on the nearest rate
      // it actually offers, then republishes honestly.
      var nearest = echoPlaybackRates.first;
      for (final rate in echoPlaybackRates) {
        if ((rate - speed).abs() < (nearest - speed).abs()) {
          nearest = rate;
        }
      }
      await music.setRate(nearest);
      music.republishMediaSession();
      return;
    }
    return _cubit?.setSpeed(speed);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final music = _music;
    if (music == null) return;
    music.setRepeat(switch (repeatMode) {
      AudioServiceRepeatMode.none => EchoRepeatMode.off,
      AudioServiceRepeatMode.one => EchoRepeatMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group => EchoRepeatMode.all,
    });
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final music = _music;
    if (music == null) return;
    music.setShuffle(shuffleMode != AudioServiceShuffleMode.none);
  }

  @override
  Future<void> onTaskRemoved() async {
    // EA3: background music survives the task swipe; the
    // notification transport is how the listener stops it.
    if (echoKeepPlayingOnTaskRemoved(
      musicActive: musicActive,
      // Resolving toward play counts: a swipe during the
      // resolve must not kill music about to sound.
      playing:
          (_music?.isPlaying ?? false) ||
          (_music?.transportWantsPlaying ?? false),
    )) {
      return;
    }
    await stop();
  }
}
