import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/stats/activity_ledger.dart';
import 'package:hutatsu/core/stats/stats_aggregate.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../playback/watch_history_supabase_test.dart' show FakeHistoryRemote;
import '../reading/read_history_test.dart' show FakeReadingHistoryRemote;

void main() {
  late Directory dir;
  late FakeClock clock;
  late ActivityLedger ledger;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('activity_ledger');
    Hive.init(dir.path);
    await ActivityLedger.init();
    await WatchHistory.init();
    await ReadHistory.init();
    clock = FakeClock(DateTime(2026, 12, 16, 20));
    ledger = ActivityLedger(clock: clock);
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> watch(
    int positionSec, {
    String episode = 'ep1',
    int durationSec = 1440,
    ProfileId profile = kDefaultProfileId,
    bool flush = false,
  }) async {
    final history = WatchHistory(
      SupabaseService(),
      () => null,
      remote: FakeHistoryRemote(),
      currentProfileId: () => profile,
      activityLedger: ledger,
    );
    await history.save(
      HistoryEntry(
        sourceId: const SourceId('src'),
        showId: const ShowId('show1'),
        showTitle: 'Judul',
        showUrl: const ShowUrl('https://x/show1'),
        category: 'sub',
        episodeId: EpisodeId(episode),
        episodeNumber: 1,
        episodeUrl: const EpisodeUrl('https://x/ep1'),
        position: Duration(seconds: positionSec),
        duration: Duration(seconds: durationSec),
        updatedAt: clock.now().millisecondsSinceEpoch,
      ),
      flush: flush,
    );
  }

  StatsResult result([ProfileId profile = kDefaultProfileId]) {
    final data = ledger.entriesFor(profile);
    return aggregateStats(
      data.entries,
      profileId: profile,
      period: StatsPeriod.all,
      nowLocal: clock.now(),
      invalidEntries: data.invalidEntries,
    );
  }

  test('recordingStartedAt persists once and never moves', () async {
    final first = await ledger.ensureRecordingStarted();
    clock.advance(const Duration(days: 3));
    final second = await ledger.ensureRecordingStarted();
    expect(second, first);
    expect(ledger.recordingStartedAt(), first);
    // A different profile gets its own start date.
    final other = await ledger.ensureRecordingStarted(
      const ProfileId('p2'),
    );
    expect(other, clock.now());
    expect(ledger.recordingStartedAt(), first);
  });

  test('watch delta credits playback, seek and pause credit nothing',
      () async {
    await watch(100); // first save: no previous row, no credit
    await watch(110); // +10s
    await watch(110); // pause
    await watch(1010); // seek forward 900s: no credit
    await watch(500); // backwards: no credit
    await watch(515, flush: true); // +15s
    final r = result();
    expect(r.recordedMs, 25000);
    expect(r.episodesFinished, 0);
  });

  test('seek to the end completes with unknown duration, no minutes',
      () async {
    await watch(10);
    await watch(1430); // >=92% via a seek jump
    final r = result();
    expect(r.episodesFinished, 1);
    expect(r.recordedMs, 0);
    expect(r.unknownUnits, 1);
  });

  test('recordActivity false (merge path) credits nothing', () async {
    final history = WatchHistory(
      SupabaseService(),
      () => null,
      remote: FakeHistoryRemote(),
      activityLedger: ledger,
    );
    HistoryEntry entry(int sec) => HistoryEntry(
      sourceId: const SourceId('zm'),
      showId: const ShowId('zm://anime/mal:1'),
      showTitle: 'Judul',
      showUrl: const ShowUrl('zm://anime/mal:1'),
      category: 'sub',
      episodeId: const EpisodeId('3'),
      episodeNumber: 3,
      episodeUrl: const EpisodeUrl('zm://anime/mal:1/3'),
      position: Duration(seconds: sec),
      duration: const Duration(minutes: 24),
      updatedAt: 1,
    );
    await history.save(entry(600), flush: true, recordActivity: false);
    await history.save(entry(610), flush: true, recordActivity: false);
    expect(result().isEmpty, isTrue);
  });

  test('incognito credits nothing', () async {
    await watch(100);
    IncognitoMode.notifier.value = true;
    await watch(110);
    IncognitoMode.notifier.value = false;
    await watch(120);
    // The incognito save never landed, so the delta is measured from the
    // last recorded row (100 -> 120 = 20s, exactly at the cap).
    expect(result().recordedMs, 20000);
  });

  test('profiles are isolated and purge removes only that profile',
      () async {
    await watch(100);
    await watch(160, flush: true); // 60s but delta 60 > cap: seek-like
    await watch(170, flush: true); // +10s default profile
    await watch(100, profile: const ProfileId('p2'));
    await watch(115, profile: const ProfileId('p2'), flush: true);
    expect(result().recordedMs, 10000);
    expect(result(const ProfileId('p2')).recordedMs, 15000);
    await ledger.purgeProfile(const ProfileId('p2'));
    expect(result(const ProfileId('p2')).isEmpty, isTrue);
    expect(result().recordedMs, 10000);
  });

  test('manga pages estimate, novel completion stays unknown', () async {
    final read = ReadHistory(
      SupabaseService(),
      () => null,
      remote: FakeReadingHistoryRemote(),
      activityLedger: ledger,
    );
    ReadEntry manga(int pos) => ReadEntry(
      sourceId: const SourceId('src'),
      showId: const ShowId('m1'),
      title: 'Manga',
      chapterId: const ChapterId('ch1'),
      chapterUrl: const ChapterUrl('https://x/ch1'),
      pos: pos,
      total: 20,
      updatedMs: 1,
      type: ProviderType.manga,
    );
    await read.save(manga(0));
    await read.save(manga(5)); // 5 pages estimated
    await read.save(manga(19), flush: true); // last page: finished
    var r = result();
    expect(r.pagesRead, 19);
    expect(r.estimatedMs, 19 * kMangaPageEstimateMs);
    expect(r.recordedMs, 0);
    expect(r.chaptersFinished, 1);

    ReadEntry novel(int pos) => ReadEntry(
      sourceId: const SourceId('src'),
      showId: const ShowId('n1'),
      title: 'Novel',
      chapterId: const ChapterId('ch9'),
      chapterUrl: const ChapterUrl('https://x/ch9'),
      pos: pos,
      total: 1000,
      updatedMs: 2,
      type: ProviderType.novel,
    );
    await read.save(novel(100));
    await read.save(novel(960), flush: true);
    r = result();
    expect(r.chaptersFinished, 2);
    expect(r.unknownUnits, 1);
    expect(r.estimatedMs, 19 * kMangaPageEstimateMs);
  });

  test('corrupt stored rows are counted, not crashed on', () async {
    await ledger.ensureRecordingStarted();
    final box = Hive.box<Map>(ActivityLedger.boxName);
    await box.put('day:2026-12-16:watch:rusak', {
      'profileId': 'default',
      'localDate': 'bukan',
      'kind': 'watch',
      'schemaVersion': 1,
    });
    final data = ledger.entriesFor(kDefaultProfileId);
    expect(data.invalidEntries, 1);
    expect(data.entries, isEmpty);
  });

  test('prune removes rows older than the retention window', () async {
    final box = Hive.box<Map>(ActivityLedger.boxName);
    final old = LedgerEntry(
      profileId: 'default',
      localDate: '2020-01-01',
      kind: StatsKind.watch,
      sourceId: 'src',
      showId: 'show1',
      recordedMs: 60000,
    );
    await box.put('day:2020-01-01:watch:lama', old.toMap());
    await ledger.ensureRecordingStarted();
    expect(box.containsKey('day:2020-01-01:watch:lama'), isFalse);
  });

  test('pure credit caps', () {
    expect(
      watchCreditMs(
        prevEpisodeId: 'ep1',
        prevPositionMs: 0,
        episodeId: 'ep1',
        positionMs: 20000,
      ),
      20000,
    );
    expect(
      watchCreditMs(
        prevEpisodeId: 'ep1',
        prevPositionMs: 0,
        episodeId: 'ep1',
        positionMs: 20001,
      ),
      0,
    );
    expect(
      watchCreditMs(
        prevEpisodeId: 'ep1',
        prevPositionMs: 0,
        episodeId: 'ep2',
        positionMs: 10000,
      ),
      0,
    );
    expect(
      readCredit(
        isManga: true,
        prevChapterId: 'c',
        prevPos: 0,
        chapterId: 'c',
        pos: 51,
      ),
      (0, 0),
    );
  });
}
