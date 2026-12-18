import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_sheets.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  setUp(() => sl.registerSingleton<AppMode>(const AppMode(isTv: false)));
  tearDown(() => sl.unregister<AppMode>());

  testWidgets(
    'season sheet defaults to unwatched and shows the storage budget',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final episodes = List.generate(
        6,
        (i) => Episode(
          id: EntityId('e${i + 1}'),
          title: 'Episode ${i + 1}',
          number: (i + 1).toDouble(),
          url: WebUrl('https://example.test/e${i + 1}'),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: DownloadSheet(
              title: 'Show',
              episodesBySeason: {1: episodes},
              initialSeason: 1,
              initialCategory: 'sub',
              availableCategories: const ['sub'],
              coverUrl: ImageUrl(''),
              coverHeaders: null,
              resolve: (_) async => const [],
              resolveEpisodes: (_) async => {1: episodes},
              finishedIds: {EntityId('e1'), EntityId('e2')},
              unavailableIds: {EntityId('e3')},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 6 episodes, 2 finished + 1 downloaded skipped by default.
      expect(find.text('3 of 6 episodes'), findsOneWidget);
      expect(find.text('Storage budget'), findsOneWidget);
      expect(find.text('No limit'), findsOneWidget);
      expect(
        find.text('Watched and downloaded episodes are skipped'),
        findsOneWidget,
      );

      // No solid size estimate (no sources), so picking a budget must
      // not silently drop episodes.
      await tester.tap(find.text('1 GB'));
      await tester.pumpAndSettle();
      expect(find.text('3 of 6 episodes'), findsOneWidget);
    },
  );
}
