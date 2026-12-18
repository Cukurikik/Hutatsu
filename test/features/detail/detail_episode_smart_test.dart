import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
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
      expect(session.highest?.id, '2');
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

    test('highest ignores fractional and numberless rows', () async {
      final session = await applyBulkMark(
        [ep('a', 12.5), ep('b', null), ep('c', 9)],
        isReading: false,
        sourceId: SourceId('s'),
        showId: ShowId('show'),
      );
      expect(session.highest?.id, 'c');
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
  });
}
