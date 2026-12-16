import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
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
    int advanceSec = 10,
    ActivityLedger? useLedger,
  }) async {
    clock.advance(Duration(seconds: advanceSec));
    final history = WatchHistory(
      SupabaseService(),
      () => null,
      remote: FakeHistoryRemote(),
      currentProfileId: () => profile,
      activityLedger: useLedger ?? ledger,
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
    // Only the post-incognito segment counts (110 -> 120); the incognito
    // segment (100 -> 110) must not leak into the delta.
    expect(result().recordedMs, 10000);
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
    clock.advance(const Duration(seconds: 15));
    await read.save(manga(5)); // 5 pages estimated
    clock.advance(const Duration(seconds: 40));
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


  test('incognito completion does not leak after incognito ends', () async {
    await watch(1000);
    IncognitoMode.notifier.value = true;
    await watch(1430); // finished while incognito
    IncognitoMode.notifier.value = false;
    await watch(1435);
    await watch(1440, flush: true);
    final r = result();
    expect(r.episodesFinished, 0);
    expect(r.unknownUnits, 0);
    // Only the post-incognito segment (1430 -> 1440) is credited.
    expect(r.recordedMs, 10000);
  });

  test('incognito reading leaks neither pages nor completion', () async {
    final read = ReadHistory(
      SupabaseService(),
      () => null,
      remote: FakeReadingHistoryRemote(),
      activityLedger: ledger,
    );
    ReadEntry manga(String show, String chapter, int pos, int total) =>
        ReadEntry(
          sourceId: const SourceId('src'),
          showId: ShowId(show),
          title: 'Manga',
          chapterId: ChapterId(chapter),
          chapterUrl: const ChapterUrl('https://x/ch'),
          pos: pos,
          total: total,
          updatedMs: clock.now().millisecondsSinceEpoch,
          type: ProviderType.manga,
        );
    // Partial incognito read: only post-incognito pages count.
    await read.save(manga('m1', 'ch1', 0, 20));
    IncognitoMode.notifier.value = true;
    await read.save(manga('m1', 'ch1', 5, 20));
    IncognitoMode.notifier.value = false;
    clock.advance(const Duration(seconds: 30));
    await read.save(manga('m1', 'ch1', 7, 20));
    // Completion inside incognito must not surface afterwards.
    await read.save(manga('m2', 'ch9', 0, 20));
    IncognitoMode.notifier.value = true;
    await read.save(manga('m2', 'ch9', 19, 20));
    IncognitoMode.notifier.value = false;
    await read.save(manga('m2', 'ch9', 19, 20), flush: true);
    final r = result();
    expect(r.pagesRead, 2);
    expect(r.estimatedMs, 2 * kMangaPageEstimateMs);
    expect(r.chaptersFinished, 0);
    expect(r.unknownUnits, 0);
  });

  test('seek-farming is bounded by wall-clock time between saves', () async {
    await watch(0, advanceSec: 0);
    for (var i = 1; i <= 10; i++) {
      await watch(15 * i, advanceSec: 0); // instant +15s seeks
    }
    expect(result().recordedMs, 0);
    // 5 real seconds can credit at most 2x = 10 content seconds.
    await watch(165, advanceSec: 5);
    expect(result().recordedMs, 10000);
    // Legit 2x playback: 20 content seconds in 10 wall seconds.
    await watch(185, advanceSec: 10, flush: true);
    expect(result().recordedMs, 30000);
  });

  test('wall bound survives a ledger restart via prev updatedAt', () async {
    await watch(100);
    await watch(110, flush: true);
    expect(result().recordedMs, 10000);
    final restarted = ActivityLedger(clock: clock);
    await watch(125, advanceSec: 0, useLedger: restarted, flush: true);
    final data = restarted.entriesFor(kDefaultProfileId);
    final r = aggregateStats(
      data.entries,
      profileId: kDefaultProfileId,
      period: StatsPeriod.all,
      nowLocal: clock.now(),
    );
    expect(r.recordedMs, 10000);
  });

  test('manga flip-farming is bounded by wall-clock time', () async {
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
      total: 200,
      updatedMs: clock.now().millisecondsSinceEpoch,
      type: ProviderType.manga,
    );
    await read.save(manga(0));
    await read.save(manga(50)); // instant flip
    await read.save(manga(100)); // instant flip again
    expect(result().pagesRead, 0);
    expect(result().estimatedMs, 0);
    clock.advance(const Duration(seconds: 20));
    await read.save(manga(110), flush: true); // 10 pages in 20s: plausible
    expect(result().pagesRead, 10);
    expect(result().estimatedMs, 10 * kMangaPageEstimateMs);
  });

  test('prune runs periodically, per profile, not only at first start',
      () async {
    await ledger.ensureRecordingStarted();
    final box = Hive.box<Map>(ActivityLedger.boxName);
    LedgerEntry old(String profile) => LedgerEntry(
      profileId: profile,
      localDate: '2020-01-01',
      kind: StatsKind.watch,
      sourceId: 'src',
      showId: 'show1',
      recordedMs: 60000,
    );
    await box.put('day:2020-01-01:watch:lama', old('default').toMap());
    await box.put(
      profileScopedKey(const ProfileId('p2'), 'day:2020-01-01:watch:lama'),
      old('p2').toMap(),
    );
    clock.advance(const Duration(days: 1));
    await ledger.ensureRecordingStarted();
    await ledger.ensureRecordingStarted(const ProfileId('p2'));
    expect(box.containsKey('day:2020-01-01:watch:lama'), isFalse);
    expect(
      box.containsKey(
        profileScopedKey(const ProfileId('p2'), 'day:2020-01-01:watch:lama'),
      ),
      isFalse,
    );
  });

  test('deleting a profile clears pending ledger credit', () async {
    await ViewerProfileStore.init();
    await ThemeController.init();
    final profiles = ViewerProfileStore();
    await profiles.loadForUser();
    final profile = (await profiles.create('Private'))!;
    final pid = ProfileId(profile.id);
    await watch(100, profile: pid);
    await watch(110, profile: pid); // pending, not flushed
    expect(ledger.hasPending, isTrue);
    expect(await profiles.delete(pid), isTrue);
    expect(ledger.entriesFor(pid).entries, isEmpty);
    await ledger.flush(); // must not resurrect the deleted profile
    expect(ledger.entriesFor(pid).entries, isEmpty);
  });

  // --- Ronde 67 review fix 2 regressions ---

  Future<void> directWatch(
    String episode,
    int positionMs, {
    int? prevPositionMs,
    int? prevUpdatedAtMs,
    String sourceId = 'src',
    String showId = 'show1',
    ProfileId profile = kDefaultProfileId,
    ActivityLedger? useLedger,
    bool flush = false,
  }) => (useLedger ?? ledger).recordWatch(
    profileId: profile,
    sourceId: sourceId,
    showId: showId,
    title: 'Judul',
    episodeId: episode,
    positionMs: positionMs,
    durationMs: 1440000,
    prevEpisodeId: prevPositionMs == null ? null : episode,
    prevPositionMs: prevPositionMs,
    prevDurationMs: prevPositionMs == null ? null : 1440000,
    prevUpdatedAtMs: prevUpdatedAtMs,
    flush: flush,
  );

  test('multi-unit watch farming is bounded in aggregate per profile',
      () async {
    final t0 = clock.now().millisecondsSinceEpoch;
    for (var i = 0; i < 5; i++) {
      await directWatch('ep$i', 0);
    }
    clock.advance(const Duration(seconds: 10));
    for (var i = 0; i < 5; i++) {
      // Each unit alone could claim 20s (2x its own 10s); together the
      // profile may claim at most 2x the 10 real seconds in total.
      await directWatch('ep$i', 20000,
          prevPositionMs: 0, prevUpdatedAtMs: t0);
    }
    expect(result().recordedMs, 20000);
    // The budget refills with real time: 10 more seconds, 20 more credit.
    clock.advance(const Duration(seconds: 10));
    await directWatch('ep0', 40000,
        prevPositionMs: 20000,
        prevUpdatedAtMs: t0 + 10000,
        flush: true);
    expect(result().recordedMs, 40000);
    // Another profile has its own budget.
    await directWatch('ep0', 0, profile: const ProfileId('p2'));
    clock.advance(const Duration(seconds: 10));
    await directWatch('ep0', 20000,
        prevPositionMs: 0,
        prevUpdatedAtMs: clock.now().millisecondsSinceEpoch - 10000,
        profile: const ProfileId('p2'),
        flush: true);
    expect(result(const ProfileId('p2')).recordedMs, 20000);
    expect(result().recordedMs, 40000);
  });

  test('watch farming after a restart is bounded in aggregate', () async {
    final restarted = ActivityLedger(clock: clock);
    final prevMs = clock.now().millisecondsSinceEpoch - 10000;
    for (var i = 0; i < 5; i++) {
      // No save observed this process; each stored row is 10s old, so a
      // per-unit bound alone would grant 5 x 20s at the same instant.
      await directWatch('ep$i', 20000,
          prevPositionMs: 0,
          prevUpdatedAtMs: prevMs,
          showId: 'restart-show',
          useLedger: restarted);
    }
    final total = restarted
        .entriesFor(kDefaultProfileId)
        .entries
        .fold<int>(0, (sum, e) => sum + e.recordedMs);
    expect(total, 20000);
  });

  test('multi-chapter manga farming is bounded in aggregate', () async {
    Future<void> directRead(String chapter, int pos, {int? prevPos}) =>
        ledger.recordRead(
          profileId: kDefaultProfileId,
          sourceId: 'src',
          showId: 'm1',
          title: 'Manga',
          chapterId: chapter,
          pos: pos,
          total: 200,
          typeName: 'manga',
          prevChapterId: prevPos == null ? null : chapter,
          prevPos: prevPos,
          prevTotal: prevPos == null ? null : 200,
          prevUpdatedMs: clock.now().millisecondsSinceEpoch,
        );
    for (var i = 0; i < 5; i++) {
      await directRead('ch$i', 0);
    }
    clock.advance(const Duration(seconds: 20));
    for (var i = 0; i < 5; i++) {
      // Each chapter alone could claim 10 pages (1 per 2s); together at
      // most 10 pages for the 20 real seconds.
      await directRead('ch$i', 10, prevPos: 0);
    }
    final r = result();
    expect(r.pagesRead, 10);
    expect(r.estimatedMs, 10 * kMangaPageEstimateMs);
  });

  test('in-flight flush cannot resurrect a purged profile', () async {
    final t0 = clock.now().millisecondsSinceEpoch;
    for (var i = 0; i < 3; i++) {
      await directWatch('ep$i', 0);
    }
    clock.advance(const Duration(seconds: 10));
    for (var i = 0; i < 3; i++) {
      await directWatch('ep$i', 5000,
          prevPositionMs: 0, prevUpdatedAtMs: t0);
    }
    expect(ledger.hasPending, isTrue);
    final flushing = ledger.flush();
    ActivityLedger.dropPendingForProfile(kDefaultProfileId);
    await ledger.purgeProfile(kDefaultProfileId);
    await flushing;
    expect(ledger.entriesFor(kDefaultProfileId).entries, isEmpty);
    final box = Hive.box<Map>(ActivityLedger.boxName);
    expect(
      box.keys.where((k) => k.toString().contains(':watch:')),
      isEmpty,
    );
  });

  test('in-flight credit cannot resurrect a purged profile', () async {
    final t0 = clock.now().millisecondsSinceEpoch;
    await directWatch('ep1', 0);
    clock.advance(const Duration(seconds: 10));
    final crediting = directWatch('ep1', 10000,
        prevPositionMs: 0, prevUpdatedAtMs: t0, flush: true);
    ActivityLedger.dropPendingForProfile(kDefaultProfileId);
    await ledger.purgeProfile(kDefaultProfileId);
    await crediting;
    expect(ledger.entriesFor(kDefaultProfileId).entries, isEmpty);
    expect(ledger.recordingStartedAt(), isNull);
  });

  test('prune sweeps non-active profiles on ensure', () async {
    final box = Hive.box<Map>(ActivityLedger.boxName);
    LedgerEntry row(String profile, String date) => LedgerEntry(
      profileId: profile,
      localDate: date,
      kind: StatsKind.watch,
      sourceId: 'src',
      showId: 'show1',
      recordedMs: 60000,
    );
    await box.put(
      profileScopedKey(const ProfileId('p2'), 'day:2020-01-01:watch:lama'),
      row('p2', '2020-01-01').toMap(),
    );
    await box.put(
      profileScopedKey(const ProfileId('p3'), 'day:2020-01-01:watch:lama'),
      row('p3', '2020-01-01').toMap(),
    );
    await box.put(
      profileScopedKey(const ProfileId('p2'), 'day:2026-12-16:watch:baru'),
      row('p2', '2026-12-16').toMap(),
    );
    // Only the default profile is ensured (startup); the sweep must still
    // reach profiles that are not active.
    await ledger.ensureRecordingStarted();
    expect(
      box.containsKey(
        profileScopedKey(const ProfileId('p2'), 'day:2020-01-01:watch:lama'),
      ),
      isFalse,
    );
    expect(
      box.containsKey(
        profileScopedKey(const ProfileId('p3'), 'day:2020-01-01:watch:lama'),
      ),
      isFalse,
    );
    expect(
      box.containsKey(
        profileScopedKey(const ProfileId('p2'), 'day:2026-12-16:watch:baru'),
      ),
      isTrue,
    );
  });

  test('stale incognito baseline expires instead of crediting', () async {
    await watch(100);
    IncognitoMode.notifier.value = true;
    await watch(110);
    IncognitoMode.notifier.value = false;
    clock.advance(const Duration(hours: 2));
    await watch(120, advanceSec: 0);
    expect(result().recordedMs, 0);
    // The next segment is measured normally again.
    await watch(130, advanceSec: 10, flush: true);
    expect(result().recordedMs, 10000);
  });

  test('unit keys cannot collide across separator-bearing ids', () async {
    final t0 = clock.now().millisecondsSinceEpoch;
    await directWatch('e', 0, sourceId: 'a|b', showId: 'c');
    await directWatch('e', 0, sourceId: 'a', showId: 'b|c');
    clock.advance(const Duration(seconds: 10));
    await directWatch('e', 10000,
        prevPositionMs: 0,
        prevUpdatedAtMs: t0,
        sourceId: 'a|b',
        showId: 'c');
    await directWatch('e', 10000,
        prevPositionMs: 0,
        prevUpdatedAtMs: t0,
        sourceId: 'a',
        showId: 'b|c',
        flush: true);
    // Two distinct units, 10s each inside the aggregate 2x budget; a
    // colliding session key would make the second look instantaneous.
    expect(result().recordedMs, 20000);
  });

  // --- Ronde 67 review fix 3 regressions ---

  test('restart loop cannot reseed the watch budget', () async {
    final oldMs = clock.now().millisecondsSinceEpoch - 3600000;
    for (var i = 0; i < 5; i++) {
      // Each restart's first save is a different episode whose stored
      // row is an hour old: seeding from that age on every restart
      // would grant a fresh 20s cap five times at the same instant.
      final restarted = ActivityLedger(clock: clock);
      await directWatch('loop-ep$i', 20000,
          prevPositionMs: 0,
          prevUpdatedAtMs: oldMs,
          showId: 'loop-show',
          useLedger: restarted,
          flush: true);
    }
    expect(result().recordedMs, 20000);
    // Legit credit after a restart still refills with real time:
    // 5 real seconds buy exactly 10 more content seconds at 2x.
    clock.advance(const Duration(seconds: 5));
    final restarted = ActivityLedger(clock: clock);
    await directWatch('loop-epx', 20000,
        prevPositionMs: 0,
        prevUpdatedAtMs: oldMs,
        showId: 'loop-show',
        useLedger: restarted,
        flush: true);
    expect(result().recordedMs, 30000);
  });

  test('restart loop cannot reseed the manga budget', () async {
    final oldMs = clock.now().millisecondsSinceEpoch - 3600000;
    Future<void> loopRead(ActivityLedger use, String chapter) =>
        use.recordRead(
          profileId: kDefaultProfileId,
          sourceId: 'src',
          showId: 'loop-manga',
          title: 'Manga',
          chapterId: chapter,
          pos: 50,
          total: 200,
          typeName: 'manga',
          prevChapterId: chapter,
          prevPos: 0,
          prevTotal: 200,
          prevUpdatedMs: oldMs,
          flush: true,
        );
    for (var i = 0; i < 5; i++) {
      // A fresh 50-page seed per restart would credit 250 pages at
      // the same instant; the persisted budget allows one seed only.
      await loopRead(ActivityLedger(clock: clock), 'loop-ch$i');
    }
    expect(result().pagesRead, 50);
    // 10 real seconds refill exactly 5 more pages after a restart.
    clock.advance(const Duration(seconds: 10));
    await loopRead(ActivityLedger(clock: clock), 'loop-chx');
    expect(result().pagesRead, 55);
  });

  test('credit starting after a purge does not resurrect the profile',
      () async {
    final t0 = clock.now().millisecondsSinceEpoch;
    await directWatch('ep1', 0);
    clock.advance(const Duration(seconds: 10));
    await directWatch('ep1', 10000,
        prevPositionMs: 0, prevUpdatedAtMs: t0, flush: true);
    expect(result().recordedMs, 10000);
    await ledger.purgeProfile(kDefaultProfileId);
    // A stale save that only starts after the purge (and a late
    // ensure) must not recreate rows, meta, or the budget row.
    await directWatch('ep2', 20000,
        prevPositionMs: 0,
        prevUpdatedAtMs: t0 - 3600000,
        flush: true);
    expect(await ledger.ensureRecordingStarted(), isNull);
    expect(ledger.entriesFor(kDefaultProfileId).entries, isEmpty);
    expect(ledger.recordingStartedAt(), isNull);
    final box = Hive.box<Map>(ActivityLedger.boxName);
    expect(box.keys.where((k) => profileOwnsKey(k, kDefaultProfileId)),
        isEmpty);
  });

  test('expired pending credit is not flushed back', () async {
    final t0 = clock.now().millisecondsSinceEpoch;
    await directWatch('ep1', 0);
    clock.advance(const Duration(seconds: 10));
    await directWatch('ep1', 10000,
        prevPositionMs: 0, prevUpdatedAtMs: t0);
    expect(ledger.hasPending, isTrue);
    clock.advance(const Duration(days: 731));
    await ledger.flush();
    expect(ledger.hasPending, isFalse);
    expect(ledger.entriesFor(kDefaultProfileId).entries, isEmpty);
    final box = Hive.box<Map>(ActivityLedger.boxName);
    expect(
      box.keys.where((k) => k.toString().contains(':watch:')),
      isEmpty,
    );
  });

  test('budget refill rates are exact at the boundary', () async {
    final t0 = clock.now().millisecondsSinceEpoch;
    // Drain the watch budget: 10 real seconds, 20 credited seconds.
    await directWatch('ep0', 0);
    clock.advance(const Duration(seconds: 10));
    await directWatch('ep0', 20000,
        prevPositionMs: 0, prevUpdatedAtMs: t0);
    expect(result().recordedMs, 20000);
    // One more real second refills exactly 2000ms of watch credit in
    // aggregate, however many old-row episodes ask at once.
    clock.advance(const Duration(seconds: 1));
    await directWatch('ep1', 20000,
        prevPositionMs: 0, prevUpdatedAtMs: t0 - 3600000);
    await directWatch('ep2', 20000,
        prevPositionMs: 0, prevUpdatedAtMs: t0 - 3600000, flush: true);
    expect(result().recordedMs, 22000);
    // Drain the manga budget: 20 real seconds, 10 credited pages.
    Future<void> read(String chapter, int pos, {int? prevPos}) =>
        ledger.recordRead(
          profileId: kDefaultProfileId,
          sourceId: 'src',
          showId: 'm1',
          title: 'Manga',
          chapterId: chapter,
          pos: pos,
          total: 200,
          typeName: 'manga',
          prevChapterId: prevPos == null ? null : chapter,
          prevPos: prevPos,
          prevTotal: prevPos == null ? null : 200,
          prevUpdatedMs: t0 - 3600000,
        );
    await read('ch0', 0);
    clock.advance(const Duration(seconds: 20));
    await read('ch0', 10, prevPos: 0);
    expect(result().pagesRead, 10);
    // 1999ms buys no page; the next millisecond completes one page.
    clock.advance(const Duration(milliseconds: 1999));
    await read('ch1', 50, prevPos: 0);
    expect(result().pagesRead, 10);
    clock.advance(const Duration(milliseconds: 1));
    await read('ch2', 50, prevPos: 0);
    expect(result().pagesRead, 11);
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
