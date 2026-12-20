import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/tv_playback_tracker.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/tracker/simkl_playback_session.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _CountingTracker extends ChangeNotifier implements Tracker {
  int watching = 0;
  int scrobbles = 0;
  final List<int> scrobbledEpisodes = [];

  @override
  bool get supportsReading => true;
  @override
  String get displayName => 'Counting';
  @override
  bool get isConnected => true;
  @override
  String? get viewerName => 'someone';
  @override
  ImageUrl? get viewerAvatar => null;
  @override
  bool get autoSync => true;
  @override
  set autoSync(bool value) {}

  @override
  Future<bool> connect() async => true;
  @override
  Future<void> disconnect() async {}

  @override
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) async {
    watching++;
  }

  @override
  Future<void> scrobble({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required int episode,
    int? season,
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    scrobbles++;
    scrobbledEpisodes.add(episode);
  }

  @override
  Future<void> setStatus({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required WatchStatus status,
    MediaKind kind = MediaKind.anime,
  }) async {}

  @override
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async {}

  @override
  Future<TrackerEntry?> fetchEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async => null;

  @override
  Future<void> updateEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    WatchStatus? status,
    double? score,
    int? progress,
    bool? isPrivate,
    MediaKind kind = MediaKind.anime,
  }) async {}

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async => const [];

  @override
  Future<List<TrackerListItem>> fetchList() async => const [];

  @override
  Map<String, dynamic>? exportSession() => null;

  @override
  Future<void> importSession(Map<String, dynamic> session) async {}
}

class _LiveHub extends TrackerHub {
  _LiveHub(super.trackers);

  final live = <(String, double)>[];
  bool? simklLiveOnScrobble;

  @override
  SimklPlaybackSession? simklPlayback({
    MalId? malId,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    int? episode,
    int? season,
    int? seasonEpisode,
  }) => SimklPlaybackSession((a, p) => live.add((a, p)));

  @override
  Future<List<TrackerWriteResult>> scrobble({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required int episode,
    int? season,
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
    bool auto = true,
    bool simklLive = false,
  }) {
    simklLiveOnScrobble = simklLive;
    return super.scrobble(
      malId: MalId.fromNullable(malId),
      title: title,
      tmdbId: TmdbId.fromNullable(tmdbId),
      tmdbIsTv: tmdbIsTv,
      imdbId: ImdbId.fromNullable(imdbId),
      episode: episode,
      season: season,
      seasonEpisode: seasonEpisode,
      kind: kind,
      novel: novel,
      auto: auto,
      simklLive: simklLive,
    );
  }
}

Episode _ep(int number) => Episode(
  id: EntityId('e$number'),
  title: 'Episode $number',
  url: WebUrl('/$number'),
  number: number.toDouble(),
);

void main() {
  late Directory tempDir;
  late _CountingTracker tracker;
  late TrackerHub hub;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('tv_playback_tracker_test');
    Hive.init(tempDir.path);
    await PlaybackPrefs.init();
    sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
  });

  tearDownAll(() async {
    await sl.reset();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    tracker = _CountingTracker();
    hub = TrackerHub([tracker]);
    await sl<PlaybackPrefs>().setAutoTrack(true);
    IncognitoMode.set(false);
  });

  TvPlaybackTracker makeTracker() =>
      TvPlaybackTracker(malId: MalId(42), scrobbleTitle: 'Show', hub: hub);

  group('TvPlaybackTracker', () {
    test('scrobbles at/after 92%', () {
      final t = makeTracker();
      t.maybeMarkWatching();
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 9200,
        durationMs: 10000,
      );
      expect(tracker.watching, 1);
      expect(tracker.scrobbles, 1);
      expect(tracker.scrobbledEpisodes, [1]);
    });

    test('does not scrobble below 92% without force', () {
      final t = makeTracker();
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 5000,
        durationMs: 10000,
      );
      expect(tracker.scrobbles, 0);
    });

    test('force-scrobbles on completion below 92%', () {
      final t = makeTracker();
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 5000,
        durationMs: 10000,
        force: true,
      );
      expect(tracker.scrobbles, 1);
    });

    test('does not double-scrobble the same index', () {
      final t = makeTracker();
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 9500,
        durationMs: 10000,
      );
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 9900,
        durationMs: 10000,
        force: true,
      );
      expect(tracker.scrobbles, 1);
    });

    test('skips non-integer episode numbers', () {
      final t = makeTracker();
      t.maybeScrobble(
        index: 0,
        episode: Episode(id: EntityId('sp'), title: 'Special', url: WebUrl('/sp'), number: 12.5),
        positionMs: 9500,
        durationMs: 10000,
        force: true,
      );
      expect(tracker.scrobbles, 0);
    });

    test('no-op without a title id', () {
      final t = TvPlaybackTracker(hub: hub);
      t.maybeMarkWatching();
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 9500,
        durationMs: 10000,
        force: true,
      );
      expect(tracker.watching, 0);
      expect(tracker.scrobbles, 0);
    });

    test('respects auto-track off', () async {
      await sl<PlaybackPrefs>().setAutoTrack(false);
      final t = makeTracker();
      t.maybeMarkWatching();
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 9500,
        durationMs: 10000,
        force: true,
      );
      expect(tracker.watching, 0);
      expect(tracker.scrobbles, 0);
    });

    test('live progress feeds Simkl and stops on completion', () {
      final liveHub = _LiveHub([tracker]);
      final t = TvPlaybackTracker(
        malId: MalId(42),
        scrobbleTitle: 'Show',
        hub: liveHub,
      );
      t.liveProgress(
        index: 0,
        episode: _ep(1),
        positionMs: 5000,
        durationMs: 100000,
      );
      t.liveProgress(
        index: 0,
        episode: _ep(1),
        positionMs: 35000,
        durationMs: 100000,
      );
      t.liveProgress(
        index: 0,
        episode: _ep(1),
        positionMs: 100000,
        durationMs: 100000,
        playing: false,
        completed: true,
      );
      expect(liveHub.live, [('start', 5), ('start', 35), ('stop', 100)]);
    });

    test('the end scrobble defers to the live Simkl session', () {
      final liveHub = _LiveHub([tracker]);
      final t = TvPlaybackTracker(
        malId: MalId(42),
        scrobbleTitle: 'Show',
        hub: liveHub,
      );
      t.liveProgress(
        index: 0,
        episode: _ep(1),
        positionMs: 5000,
        durationMs: 100000,
      );
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 9500,
        durationMs: 10000,
      );
      expect(liveHub.simklLiveOnScrobble, isTrue);
    });

    test('reset clears scrobbled state', () {
      final t = makeTracker();
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 9500,
        durationMs: 10000,
      );
      t.reset();
      t.maybeScrobble(
        index: 0,
        episode: _ep(1),
        positionMs: 9500,
        durationMs: 10000,
      );
      expect(tracker.scrobbles, 2);
    });
  });
}
