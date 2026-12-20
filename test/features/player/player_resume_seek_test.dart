// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/features/player/mpv_player_pool.dart';
import 'package:hutatsu/features/player/player_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Same fake player as player_poll_sources_test, except `state` reports a
/// known 30-minute duration (so _verifyResume actually issues its seek)
/// and `seek` is test-controlled: it signals when it starts, waits for the
/// test to let it finish, then throws — a seek that fails because close()
/// landed in the middle of it.
class _Player extends Fake implements mk.Player {
  final errors = StreamController<String>.broadcast();
  final opened = <String>[];
  final opens = StreamController<String>.broadcast();
  final seekGate = Completer<void>();
  var seekStarted = false;
  var seeks = 0;
  @override
  mk.PlatformPlayer? get platform => null;
  @override
  mk.PlayerState get state => const mk.PlayerState(
    duration: Duration(minutes: 30),
  );
  @override
  late final stream = mk.PlayerStream(
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    const Stream.empty(),
    errors.stream,
  );
  @override
  Future<void> open(mk.Playable playable, {bool play = true}) async {
    final url = (playable as mk.Media).uri;
    opened.add(url);
    opens.add(url);
  }

  @override
  Future<void> seek(Duration duration) async {
    seeks++;
    seekStarted = true;
    await seekGate.future;
    throw StateError('seek failed after close');
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<void> setRate(double value) async {}
  @override
  Future<void> setSubtitleTrack(mk.SubtitleTrack track) async {}
  @override
  Future<void> setAudioTrack(mk.AudioTrack track) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Player player;
  PlayerCubit? cubit;
  const first = VideoSource(url: WebUrl('https://cdn.test/first.mp4'));

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('player_resume_seek');
    Hive.init(dir.path);
    await PlaybackPrefs.init();
    await ResumeStore.init();
    await TitlePrefsStore.init();
    await sl.reset();
    sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    sl.registerSingleton<TitlePrefsStore>(TitlePrefsStore());
    player = _Player();
    sl.registerSingleton<MpvPlayerPool>(
      MpvPlayerPool(createPlayer: (_) => player),
    );
  });
  tearDown(() async {
    if (cubit != null) {
      await cubit!.close();
      await cubit!.nativeTeardown;
    }
    cubit = null;
    await player.errors.close();
    await player.opens.close();
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test(
    'a seek that throws after close() does not escape as an unhandled error',
    () async {
      final opened = player.opens.stream.first;
      cubit = PlayerCubit(
        sourceId: SourceId('source'),
        episodes: const [Episode(id: EntityId('1'), title: 'First', url: WebUrl('episode-1'))],
        resume: ResumeStore(),
        resolveSources: (_) async => [first],
        dio: Dio(),
        initialResume: const Duration(minutes: 5),
        forceInitialResume: true,
      )..init(0);
      await opened;
      // _verifyResume waits 750ms, then seeks (position 0 vs target 5min,
      // duration 30min). Wait until that seek is in flight.
      for (var i = 0; i < 100; i++) {
        if (player.seekStarted) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(
        player.seekStarted,
        isTrue,
        reason: '_verifyResume should have issued its seek',
      );
      expect(player.seeks, 1);
      // Close mid-seek, exactly the S3 scenario: the generation check
      // already passed, so the throw below lands in the fire-and-forget
      // _verifyResume future with no catch around it.
      await cubit!.close();
      await cubit!.nativeTeardown;
      player.seekGate.complete();
      // Give the floating future time to surface the error: on the old
      // code this test fails here with the unhandled StateError.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(cubit!.isClosed, isTrue);
      // Closed in the body, so tearDown must not close it again.
      cubit = null;
    },
  );
}
