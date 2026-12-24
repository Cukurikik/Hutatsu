// S106 jarum106 sisa siklus105: hub replay score
// string desimal polos sah ('8'/' 8.5 ') hilang senyap
// padahal args malId/episode/progress/bool/enum varian
// string diterima S101. Fix trackerScore10 di atas
// trackerFiniteDoubleText S100 satu situs hub saja;
// pin MAL fetch score string null situs lain utuh,
// pin replay NaN/11/-3 utuh.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeTracker extends ChangeNotifier implements Tracker {
  MalId? lastMalId;
  int? lastEpisode;
  double? lastScore;
  int? lastProgress;
  int writes = 0;
  @override
  String get displayName => 'Fake';
  @override
  bool get supportsReading => true;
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
    writes++;
    lastMalId = malId;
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
    writes++;
    lastMalId = malId;
    lastEpisode = episode;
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
  }) async {
    writes++;
    lastMalId = malId;
  }

  @override
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async {
    writes++;
    lastMalId = malId;
  }

  @override
  Future<List<TrackerListItem>> fetchList() async => const [];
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
  }) async =>
      null;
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
  }) async {
    writes++;
    lastMalId = malId;
    lastScore = score;
    lastProgress = progress;
  }

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async =>
      const [];
  @override
  Map<String, dynamic>? exportSession() => null;
  @override
  Future<void> importSession(Map<String, dynamic> session) async {}
}

void main() {
  Future<double?> replayScore(Object? score) async {
    final fake = _FakeTracker();
    final entry = TrackerQueuedWrite(
      trackerName: 'Fake',
      op: 'updateEntry',
      args: {'malId': 55, 'score': score, 'title': 'A'},
      auto: false,
      attempts: 0,
      enqueuedAtMs: 0,
      nextAttemptAtMs: 0,
    );
    final hub = TrackerHub([fake],
        retryQueue: TrackerRetryQueue(MemoryTrackerRetryStore([entry])));
    final results = await hub.flushRetryQueue(force: true);
    expect(results.single.outcome, TrackerWriteOutcome.succeeded);
    return fake.lastScore;
  }

  test('jarum106: replay score string desimal sah sampai', () async {
    expect(await replayScore('8'), 8.0);
  });

  test('jarum106: replay score string spasi desimal sampai', () async {
    expect(await replayScore(' 8.5 '), 8.5);
  });

  test('jarum106 pin: score string rusak tetap null', () async {
    for (final s in ['NaN', 'Infinity', '8e0', '+8', '11', '0', '-3', '']) {
      expect(await replayScore(s), isNull, reason: s);
    }
  });

  test('jarum106 pin: score num valid/rusak utuh', () async {
    expect(await replayScore(8), 8.0);
    expect(await replayScore(11), isNull);
    expect(await replayScore(double.nan), isNull);
  });
}
