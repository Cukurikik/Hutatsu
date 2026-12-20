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

/// Same fake player as mpv_engine_fallback_test: open/pause/stop succeed,
/// errors arrive through [errors].
class _Player extends Fake implements mk.Player {
  final errors = StreamController<String>.broadcast();
  final opened = <String>[];
  final opens = StreamController<String>.broadcast();
  @override
  mk.PlatformPlayer? get platform => null;
  @override
  mk.PlayerState get state => const mk.PlayerState();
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
    dir = await Directory.systemTemp.createTemp('player_poll_sources');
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
    'a throwing poll callback does not escape as an unhandled error',
    () async {
      var polls = 0;
      final opened = player.opens.stream.first;
      cubit = PlayerCubit(
        sourceId: SourceId('source'),
        episodes: const [Episode(id: EntityId('1'), title: 'First', url: WebUrl('episode-1'))],
        resume: ResumeStore(),
        resolveSources: (_) async => [first],
        pollSources: (_) async {
          polls++;
          throw StateError('resolve blew up');
        },
        dio: Dio(),
      )..init(0);
      await opened;
      await Future<void>.delayed(Duration.zero);
      // The first poll fires 900ms after the open. Wait for it with a
      // deadline instead of a fixed sleep: a fixed 1200ms wait leaves only
      // ~300ms of margin when the box is busy, and a slow poll looks
      // exactly like a missing one. The deadline only bounds the wait;
      // the poll normally lands in ~900ms.
      for (var i = 0; i < 200; i++) {
        if (polls >= 1) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(polls, greaterThanOrEqualTo(1));
      // The first batch stays open and no error is surfaced; on the old code
      // this test fails with the StateError escaping the unawaited poll loop.
      expect(cubit!.state.sources, [first]);
      expect(cubit!.state.error, isNull);
    },
  );
}
