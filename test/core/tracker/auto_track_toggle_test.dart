import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Counts what actually reached a tracker, so a gate that silently swallows a
/// write is distinguishable from one that lets it through.
class _CountingTracker extends ChangeNotifier implements Tracker {
  int watching = 0;
  int scrobbles = 0;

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

void main() {
  late Directory tempDir;
  late _CountingTracker tracker;
  late TrackerHub hub;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('auto_track_test');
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
  });

  test('auto-track defaults on, so a fresh install syncs as it always did', () {
    expect(sl<PlaybackPrefs>().autoTrack, isTrue);
  });

  test('auto-track on: playback writes reach the tracker', () async {
    await hub.markWatching(malId: MalId(1), title: 'Show');
    await hub.scrobble(malId: MalId(1), title: 'Show', episode: 3);
    expect(tracker.watching, 1);
    expect(tracker.scrobbles, 1);
  });

  test('auto-track off: nothing is written just from watching', () async {
    await sl<PlaybackPrefs>().setAutoTrack(false);
    await hub.markWatching(malId: MalId(1), title: 'Show');
    await hub.scrobble(malId: MalId(1), title: 'Show', episode: 3);
    expect(tracker.watching, 0);
    expect(tracker.scrobbles, 0);
  });

  test(
    'auto-track off: a by-hand mark still goes out (auto: false)',
    () async {
      await sl<PlaybackPrefs>().setAutoTrack(false);
      await hub.scrobble(malId: MalId(1), title: 'Show', episode: 3, auto: false);
      expect(tracker.scrobbles, 1);
    },
  );
}
