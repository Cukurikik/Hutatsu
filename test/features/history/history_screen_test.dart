import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/history/history_screen.dart';

class _Watch implements WatchHistory {
  final entries = <HistoryEntry>[];
  @override
  List<HistoryEntry> all() => List.of(entries);
  @override
  bool hasMoreCloudPages({ProfileId? forProfileId}) => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Read implements ReadHistory {
  final entries = <ReadEntry>[];
  @override
  List<ReadEntry> all() => List.of(entries);
  @override
  bool hasMoreCloudPages(ProviderType type, {ProfileId? forProfileId}) =>
      false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements CatalogueRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MyList implements MyListStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Watch watch;
  late _Read read;

  setUp(() {
    watch = _Watch();
    read = _Read();
    final sl = GetIt.instance;
    sl.registerSingleton<WatchHistory>(watch);
    sl.registerSingleton<ReadHistory>(read);
    sl.registerSingleton<CatalogueRepository>(_Repo());
    sl.registerSingleton<MyListStore>(_MyList());
  });

  tearDown(() async => GetIt.instance.reset());

  testWidgets(
    'history tab reflects entries recorded while it stays mounted',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // The dock keeps History mounted in an IndexedStack: first visit is
      // empty, then the user watches/reads elsewhere and comes back.
      await tester.pumpWidget(
        const MaterialApp(home: HistoryScreen(showBack: false)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fresh Show'), findsNothing);

      watch.entries.add(
        HistoryEntry(
          sourceId: const SourceId('oploverz'),
          showId: const ShowId('fresh-show'),
          showTitle: 'Fresh Show',
          showUrl: const ShowUrl('https://oploverz.xin/series/fresh-show'),
          category: 'sub',
          episodeId: const EpisodeId('fresh-show:1'),
          episodeNumber: 1,
          episodeUrl: const EpisodeUrl(
            'https://oploverz.xin/series/fresh-show/episode/1',
          ),
          position: const Duration(minutes: 5),
          duration: const Duration(minutes: 24),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      WatchHistory.revision.value++;
      await tester.pumpAndSettle();
      expect(find.text('Fresh Show'), findsOneWidget);
      await expectLater(
        find.byType(HistoryScreen),
        matchesGoldenFile('goldens/history_after_watch.png'),
      );

      // Removal elsewhere (e.g. Continue Watching) must also reflect.
      watch.entries.clear();
      WatchHistory.revision.value++;
      await tester.pumpAndSettle();
      expect(find.text('Fresh Show'), findsNothing);
    },
  );
}
