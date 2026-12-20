import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A connected fake tracker whose writes fail until [online] flips true —
/// the audit R11 scenario: tracker menolak (offline) -> status gagal
/// terlihat + antrean retry persisten -> retry sesudah online terkirim.
class _FakeTracker extends ChangeNotifier implements Tracker {
  _FakeTracker(this.name);

  final String name;
  bool online = true;
  bool permanentReject = false;
  int updateWrites = 0;
  WatchStatus? lastStatus;
  int? lastProgress;

  @override
  String get displayName => name;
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

  void _gate() {
    if (permanentReject) {
      throw const TrackerWriteException('title not found', transient: false);
    }
    if (!online) throw const SocketException('Failed host lookup');
  }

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
  }) async =>
      _gate();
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
  }) async =>
      _gate();
  @override
  Future<void> setStatus({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required WatchStatus status,
    MediaKind kind = MediaKind.anime,
  }) async =>
      _gate();
  @override
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async =>
      _gate();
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
    _gate();
    updateWrites++;
    lastStatus = status;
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
  test('tracker menolak transient: hasil queued terlihat, retry online terkirim',
      () async {
    final store = MemoryTrackerRetryStore();
    final tracker = _FakeTracker('AniList')..online = false;
    final hub = TrackerHub(
      [tracker],
      retryQueue: TrackerRetryQueue(store),
    );

    final results = await hub.updateEntry(
      malId: const MalId(1),
      title: 'Anime',
      status: WatchStatus.watching,
      progress: 3,
    );

    // Status gagal terlihat per-tracker, bukan "Synced" palsu.
    expect(results, hasLength(1));
    expect(results.single.trackerName, 'AniList');
    expect(results.single.outcome, TrackerWriteOutcome.queued);
    expect(results.single.ok, isFalse);
    expect(tracker.updateWrites, 0);

    // Antrean persisten: entry ada di store (selamat dari restart hub).
    expect(await store.load(), hasLength(1));
    final hubAfterRestart = TrackerHub(
      [tracker],
      retryQueue: TrackerRetryQueue(store),
    );
    expect(await hubAfterRestart.pendingRetryCount, 1);

    // Masih offline: flush gagal, entry tetap antre.
    final stillOffline = await hubAfterRestart.flushRetryQueue(force: true);
    expect(stillOffline.single.outcome, TrackerWriteOutcome.queued);
    expect(await hubAfterRestart.pendingRetryCount, 1);

    // Online lagi: retry terkirim, antrean kosong.
    tracker.online = true;
    final flushed = await hubAfterRestart.flushRetryQueue(force: true);
    expect(flushed.single.outcome, TrackerWriteOutcome.succeeded);
    expect(tracker.updateWrites, 1);
    expect(tracker.lastStatus, WatchStatus.watching);
    expect(tracker.lastProgress, 3);
    expect(await hubAfterRestart.pendingRetryCount, 0);
    expect(await store.load(), isEmpty);
  });

  test('satu tracker gagal tidak menelan hasil tracker lain', () async {
    final ok = _FakeTracker('MyAnimeList');
    final down = _FakeTracker('Simkl')..online = false;
    final hub = TrackerHub(
      [ok, down],
      retryQueue: TrackerRetryQueue(MemoryTrackerRetryStore()),
    );

    final results = await hub.updateEntry(
      malId: const MalId(1),
      status: WatchStatus.completed,
    );

    expect(results.map((r) => (r.trackerName, r.outcome)), [
      ('MyAnimeList', TrackerWriteOutcome.succeeded),
      ('Simkl', TrackerWriteOutcome.queued),
    ]);
    expect(ok.updateWrites, 1);
  });

  test('penolakan permanen: failed terlihat, tidak diantrekan', () async {
    final store = MemoryTrackerRetryStore();
    final tracker = _FakeTracker('AniList')..permanentReject = true;
    final hub = TrackerHub(
      [tracker],
      retryQueue: TrackerRetryQueue(store),
    );

    final results = await hub.updateEntry(
      malId: const MalId(1),
      status: WatchStatus.watching,
    );

    expect(results.single.outcome, TrackerWriteOutcome.failed);
    expect(await store.load(), isEmpty);
  });

  test('tulis identik berulang offline: dedupe satu entry antrean', () async {
    final store = MemoryTrackerRetryStore();
    final tracker = _FakeTracker('AniList')..online = false;
    final hub = TrackerHub(
      [tracker],
      retryQueue: TrackerRetryQueue(store),
    );

    await hub.setStatus(malId: const MalId(1), status: WatchStatus.watching);
    await hub.setStatus(malId: const MalId(1), status: WatchStatus.watching);

    expect(await store.load(), hasLength(1));
  });
}
