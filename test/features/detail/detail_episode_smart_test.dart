import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_bulk_mark.dart';
import 'package:hutatsu/features/detail/detail_episode_rows.dart';
import 'package:hutatsu/features/detail/detail_episodes_header.dart';
import 'package:hutatsu/features/detail/episode_filter.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Episode ep(String id, double? number, {String? unavailable}) => Episode(
  id: EntityId(id),
  title: 'Episode $id',
  number: number,
  url: WebUrl('/$id'),
  unavailable: unavailable,
);

Widget app(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: child),
);

/// Mutable owner/profile identity for the bulk-mark race tests.
class _FakeProfiles implements ViewerProfileStore {
  String owner = 'owner-a';
  String profile = 'profile-1';

  @override
  String get ownerKey => owner;

  @override
  ProfileId get dataProfileId => ProfileId(profile);

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// ResumeStore that flips the active profile right after its first
/// bulk write / restore, simulating a switch mid-apply / mid-undo.
/// Bucket keying follows the same fake, so a leaked write would land
/// in the other profile's bucket and the test would see it there.
class _FlippingResumeStore extends ResumeStore {
  _FlippingResumeStore(this.profiles, {required this.flipOnWrite})
    : super(currentProfileId: () => profiles.profile);

  final _FakeProfiles profiles;
  final bool flipOnWrite;
  var writes = 0;
  var restores = 0;

  @override
  Future<void> setWatched(
    SourceId sourceId,
    ShowId showId,
    EpisodeId episodeId, {
    required bool watched,
  }) async {
    await super.setWatched(sourceId, showId, episodeId, watched: watched);
    writes++;
    if (flipOnWrite && writes == 1) profiles.profile = 'profile-2';
  }

  @override
  Future<void> restoreMark(
    SourceId sourceId,
    ShowId showId,
    EpisodeId episodeId,
    ResumeMark? mark,
  ) async {
    await super.restoreMark(sourceId, showId, episodeId, mark);
    restores++;
    if (!flipOnWrite && restores == 1) profiles.profile = 'profile-2';
  }
}

void main() {
  group('sortEpisodesSmart', () {
    test('ascending fixes a newest-first source list', () {
      final eps = [ep('3', 3), ep('1', 1), ep('2', 2)];
      expect(
        sortEpisodesSmart(eps, EpisodeSortDirection.ascending).map((e) => e.id),
        ['1', '2', '3'],
      );
      expect(
        sortEpisodesSmart(
          eps,
          EpisodeSortDirection.descending,
        ).map((e) => e.id),
        ['3', '2', '1'],
      );
    });

    test('decimals sort between whole numbers', () {
      final eps = [ep('2', 2), ep('s', 1.5), ep('1', 1)];
      expect(
        sortEpisodesSmart(eps, EpisodeSortDirection.ascending).map((e) => e.id),
        ['1', 's', '2'],
      );
    });

    test('duplicate numbers keep source order in both directions', () {
      final eps = [ep('a1', 1), ep('b1', 1), ep('a2', 2), ep('b2', 2)];
      expect(
        sortEpisodesSmart(
          eps,
          EpisodeSortDirection.descending,
        ).map((e) => e.id),
        ['a2', 'b2', 'a1', 'b1'],
      );
    });

    test('numberless rows keep their list position as the key', () {
      final eps = [ep('x', null), ep('y', null), ep('z', null)];
      expect(
        sortEpisodesSmart(eps, EpisodeSortDirection.ascending).map((e) => e.id),
        ['x', 'y', 'z'],
      );
      expect(
        sortEpisodesSmart(
          eps,
          EpisodeSortDirection.descending,
        ).map((e) => e.id),
        ['z', 'y', 'x'],
      );
    });
  });

  group('filterUnfinished / adjacentSeason', () {
    test('partly-watched and unavailable rows stay, finished go', () {
      final eps = [ep('1', 1), ep('2', 2), ep('3', 3, unavailable: 'Airs soon')];
      final kept = filterUnfinished(eps, (e) => e.id == '1');
      expect(kept.map((e) => e.id), ['2', '3']);
    });

    test('season jump stops at both ends instead of wrapping', () {
      expect(adjacentSeason([1, 2, 3], 1, -1), isNull);
      expect(adjacentSeason([1, 2, 3], 1, 1), 2);
      expect(adjacentSeason([3, 1, 2], 3, 1), isNull);
      expect(adjacentSeason([1, 2, 3], 9, 1), isNull);
    });
  });

  group('episodeRangeIndex descending exact multiples', () {
    test('total=100 descending: every index lands inside its slice', () {
      for (var i = 0; i < 100; i++) {
        final range = episodeRangeIndex(i, total: 100, reversed: true);
        final slice = episodeRangeSlice(range, 100, reversed: true);
        expect(i, greaterThanOrEqualTo(slice.start), reason: 'index $i');
        expect(i, lessThan(slice.end), reason: 'index $i');
      }
      // 51-100 first, then 1-50: the boundary is at local index 50.
      expect(episodeRangeIndex(49, total: 100, reversed: true), 0);
      expect(episodeRangeIndex(50, total: 100, reversed: true), 1);
      expect(episodeRangeIndex(99, total: 100, reversed: true), 1);
    });

    test('total=50 and total=150 descending boundaries', () {
      expect(episodeRangeIndex(49, total: 50, reversed: true), 0);
      expect(episodeRangeIndex(49, total: 150, reversed: true), 0);
      expect(episodeRangeIndex(50, total: 150, reversed: true), 1);
      expect(episodeRangeIndex(99, total: 150, reversed: true), 1);
      expect(episodeRangeIndex(100, total: 150, reversed: true), 2);
      expect(episodeRangeIndex(149, total: 150, reversed: true), 2);
    });
  });

  group('bulk mark + undo', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('bulk_mark');
      Hive.init(dir.path);
      await ResumeStore.init();
      await ReadStore.init();
      await sl.reset();
      sl.registerSingleton<ResumeStore>(ResumeStore());
      sl.registerSingleton<ReadStore>(ReadStore());
    });

    tearDown(() async {
      await sl.reset();
      await Hive.deleteFromDisk();
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });

    test('targets skip finished, unavailable and duplicate ids', () async {
      final eps = [
        ep('1', 1),
        ep('2', 2),
        ep('2', 2),
        ep('3', 3, unavailable: 'Airs soon'),
        ep('4', 4),
      ];
      await sl<ResumeStore>().setWatched(
        SourceId('s'),
        ShowId('show'),
        EpisodeId('4'),
        watched: true,
      );
      final targets = bulkMarkTargets(
        eps,
        isReading: false,
        sourceId: SourceId('s'),
        showId: ShowId('show'),
      );
      expect(targets.map((e) => e.id), ['1', '2']);
    });

    test('undo restores a half-watched position exactly', () async {
      final store = sl<ResumeStore>();
      await store.save(
        SourceId('s'),
        ShowId('show'),
        EpisodeId('1'),
        const Duration(minutes: 10),
        const Duration(minutes: 24),
      );
      final eps = [ep('1', 1), ep('2', 2)];
      final session = await applyBulkMark(
        eps,
        isReading: false,
        sourceId: SourceId('s'),
        showId: ShowId('show'),
      );
      expect(session.count, 2);
      expect(session.scrobbleTarget?.id, '2');
      expect(
        store.get(SourceId('s'), ShowId('show'), EpisodeId('1'))?.finished,
        isTrue,
      );

      expect(await session.undo(), isTrue);
      final restored = store.get(SourceId('s'), ShowId('show'), EpisodeId('1'));
      expect(restored?.position, const Duration(minutes: 10));
      expect(restored?.duration, const Duration(minutes: 24));
      expect(restored?.markedWatched, isFalse);
      expect(restored?.finished, isFalse);
      // The episode with no prior mark has no mark again.
      expect(store.get(SourceId('s'), ShowId('show'), EpisodeId('2')), isNull);
    });

    test('reading undo restores page position and drops the flag', () async {
      final store = sl<ReadStore>();
      await store.save(
        SourceId('s'),
        ShowId('show'),
        ChapterId('1'),
        pos: 12,
        total: 40,
      );
      final session = await applyBulkMark(
        [ep('1', 1), ep('2', 2)],
        isReading: true,
        sourceId: SourceId('s'),
        showId: ShowId('show'),
      );
      expect(store.finished(SourceId('s'), ShowId('show'), ChapterId('1')), isTrue);

      expect(await session.undo(), isTrue);
      expect(store.get(SourceId('s'), ShowId('show'), ChapterId('1'))?.pos, 12);
      expect(store.finished(SourceId('s'), ShowId('show'), ChapterId('1')), isFalse);
      expect(store.snapshot(SourceId('s'), ShowId('show'), ChapterId('2')).existed, isFalse);
    });

    test('scrobble target ignores fractional and numberless rows', () async {
      final session = await applyBulkMark(
        [ep('a', 12.5), ep('b', null), ep('c', 9)],
        isReading: false,
        sourceId: SourceId('s'),
        showId: ShowId('show'),
      );
      expect(session.scrobbleTarget?.id, 'c');
    });

    test(
      'scrobble is the scope maximum finished, not the highest changed',
      () async {
        // Chapters 41-50 already read; bulk-marking 1-40 must scrobble
        // 50 once, never rewind the tracker to 40.
        final scope = [for (var i = 1; i <= 50; i++) ep('$i', i.toDouble())];
        final store = sl<ReadStore>();
        for (var i = 41; i <= 50; i++) {
          await store.setRead(
            SourceId('s'),
            ShowId('show'),
            ChapterId('$i'),
            read: true,
          );
        }
        final targets = bulkMarkTargets(
          scope,
          isReading: true,
          sourceId: SourceId('s'),
          showId: ShowId('show'),
        );
        expect(targets.length, 40);
        final session = await applyBulkMark(
          targets,
          isReading: true,
          sourceId: SourceId('s'),
          showId: ShowId('show'),
          scope: scope,
        );
        expect(session.aborted, isFalse);
        expect(session.count, 40);
        expect(session.scrobbleTarget?.id, '50');
      },
    );

    test('profile switch mid-apply aborts remaining writes', () async {
      final profiles = _FakeProfiles();
      final store = _FlippingResumeStore(profiles, flipOnWrite: true);
      sl.unregister<ResumeStore>();
      sl.registerSingleton<ResumeStore>(store);
      sl.registerSingleton<ViewerProfileStore>(profiles);
      addTearDown(() => sl.unregister<ViewerProfileStore>());

      final session = await applyBulkMark(
        [ep('1', 1), ep('2', 2), ep('3', 3)],
        isReading: false,
        sourceId: SourceId('s'),
        showId: ShowId('show'),
        scope: [ep('1', 1), ep('2', 2), ep('3', 3)],
      );
      expect(session.aborted, isTrue);
      expect(session.count, 1);
      expect(session.scrobbleTarget, isNull);
      // Nothing leaked into profile-2's bucket.
      for (final id in ['1', '2', '3']) {
        expect(
          store.get(SourceId('s'), ShowId('show'), EpisodeId(id)),
          isNull,
          reason: 'profile-2 must not hold episode $id',
        );
      }
      // Back on profile-1 only the first write landed, and its undo
      // still works from the partial session.
      profiles.profile = 'profile-1';
      expect(
        store.get(SourceId('s'), ShowId('show'), EpisodeId('1'))?.finished,
        isTrue,
      );
      expect(store.get(SourceId('s'), ShowId('show'), EpisodeId('2')), isNull);
      expect(store.get(SourceId('s'), ShowId('show'), EpisodeId('3')), isNull);
      expect(await session.undo(), isTrue);
      expect(store.get(SourceId('s'), ShowId('show'), EpisodeId('1')), isNull);
    });

    test('profile switch mid-undo aborts remaining restores', () async {
      final profiles = _FakeProfiles();
      final store = _FlippingResumeStore(profiles, flipOnWrite: false);
      sl.unregister<ResumeStore>();
      sl.registerSingleton<ResumeStore>(store);
      sl.registerSingleton<ViewerProfileStore>(profiles);
      addTearDown(() => sl.unregister<ViewerProfileStore>());

      final session = await applyBulkMark(
        [ep('1', 1), ep('2', 2), ep('3', 3)],
        isReading: false,
        sourceId: SourceId('s'),
        showId: ShowId('show'),
      );
      expect(session.aborted, isFalse);
      expect(session.count, 3);

      expect(await session.undo(), isFalse);
      // Nothing was restored into profile-2's bucket.
      for (final id in ['1', '2', '3']) {
        expect(
          store.get(SourceId('s'), ShowId('show'), EpisodeId(id)),
          isNull,
          reason: 'profile-2 must not hold episode $id',
        );
      }
      // Profile-1: first restore landed, the rest still marked.
      profiles.profile = 'profile-1';
      expect(store.get(SourceId('s'), ShowId('show'), EpisodeId('1')), isNull);
      expect(
        store.get(SourceId('s'), ShowId('show'), EpisodeId('2'))?.finished,
        isTrue,
      );
      expect(
        store.get(SourceId('s'), ShowId('show'), EpisodeId('3'))?.finished,
        isTrue,
      );
      // Switching back lets the same session finish the undo.
      expect(await session.undo(), isTrue);
      expect(store.get(SourceId('s'), ShowId('show'), EpisodeId('2')), isNull);
      expect(store.get(SourceId('s'), ShowId('show'), EpisodeId('3')), isNull);
    });
  });

  group('header + rows', () {
    setUp(() async {
      await sl.reset();
      // TV mode hides the per-row download icons (and their store deps).
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    });
    tearDown(() async => sl.reset());

    testWidgets('season step buttons jump and disable at the ends', (
      tester,
    ) async {
      int? picked;
      await tester.pumpWidget(
        app(
          EpisodesHeader(
            hasMultipleSeasons: true,
            seasons: const [1, 2, 3],
            currentSeason: 1,
            onSelectSeason: (s) => picked = s,
            sortDirection: EpisodeSortDirection.ascending,
            onSelectSortDirection: (_) {},
            unwatchedOnly: false,
            onToggleUnwatchedOnly: () {},
            bookmarkedOnly: false,
            grid: false,
            onToggleView: () {},
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('Next season'));
      expect(picked, 2);
      // Previous is disabled on season 1: tapping it picks nothing.
      picked = null;
      await tester.tap(find.bySemanticsLabel('Previous season'));
      expect(picked, isNull);
    });

    testWidgets('menu states sort, filter and bulk actions', (tester) async {
      EpisodeSortDirection? direction;
      var toggled = false;
      var bulk = false;
      await tester.pumpWidget(
        app(
          EpisodesHeader(
            hasMultipleSeasons: false,
            seasons: const [1],
            currentSeason: 1,
            onSelectSeason: (_) {},
            sortDirection: EpisodeSortDirection.ascending,
            onSelectSortDirection: (d) => direction = d,
            unwatchedOnly: false,
            onToggleUnwatchedOnly: () => toggled = true,
            bookmarkedOnly: false,
            grid: false,
            onToggleView: () {},
            onBulkMark: () => bulk = true,
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Sort ascending'), findsOneWidget);
      expect(find.text('Unwatched only'), findsOneWidget);
      expect(find.text('Mark all as watched'), findsOneWidget);
      await tester.tap(find.text('Sort descending'));
      await tester.pumpAndSettle();
      expect(direction, EpisodeSortDirection.descending);

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unwatched only'));
      await tester.pumpAndSettle();
      expect(toggled, isTrue);

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark all as watched'));
      await tester.pumpAndSettle();
      expect(bulk, isTrue);
    });

    testWidgets('episode and chapter rows show exact progress percent', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          Column(
            children: [
              EpisodeRow(
                ep: ep('1', 1),
                epNum: 1,
                displayTitle: 'First',
                coverUrl: ImageUrl(''),
                coverHeaders: null,
                isWatched: false,
                isInProgress: true,
                isResume: false,
                fraction: 0.42,
                onTap: () {},
                onDownload: () {},
                sourceId: SourceId('s'),
                showId: ShowId('show'),
              ),
              ChapterRow(
                ep: ep('2', 2),
                number: 2,
                displayTitle: 'Chapter 2',
                coverUrl: ImageUrl(''),
                coverHeaders: null,
                isRead: false,
                isInProgress: true,
                fraction: 0.3,
                onTap: () {},
                onDownload: () {},
                sourceId: SourceId('s'),
                downloadSourceId: SourceId('s'),
              ),
            ],
          ),
        ),
      );
      expect(find.textContaining('42% watched'), findsOneWidget);
      expect(find.text('30% read'), findsOneWidget);
    });

    testWidgets('grid tile hides a 0% progress label', (tester) async {
      await tester.pumpWidget(
        app(
          SizedBox(
            width: 80,
            height: 80,
            child: EpisodeGridTile(
              number: 7,
              isWatched: false,
              isInProgress: true,
              isResume: false,
              isFiller: false,
              highlight: false,
              fraction: 0,
              onTap: () {},
            ),
          ),
        ),
      );
      expect(find.text('0%'), findsNothing);
    });

    testWidgets('season step buttons are 48dp touch targets', (tester) async {
      await tester.pumpWidget(
        app(
          EpisodesHeader(
            hasMultipleSeasons: true,
            seasons: const [1, 2, 3],
            currentSeason: 2,
            onSelectSeason: (_) {},
            sortDirection: EpisodeSortDirection.ascending,
            onSelectSortDirection: (_) {},
            unwatchedOnly: false,
            onToggleUnwatchedOnly: () {},
            bookmarkedOnly: false,
            grid: false,
            onToggleView: () {},
          ),
        ),
      );
      final size = tester.getSize(find.bySemanticsLabel('Next season'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });
}
