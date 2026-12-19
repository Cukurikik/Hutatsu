// UR4 Detail scroll rhythm: pinned season/range navigation on long
// episode lists, synopsis toggle only when the text overflows, and
// edge fades on horizontal rails that can still scroll.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/detail/detail_episodes_header.dart';
import 'package:hutatsu/features/detail/detail_overview_tab.dart';
import 'package:hutatsu/features/detail/detail_scroll_rhythm.dart';
import 'package:hutatsu/features/detail/episode_filter.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: home),
  ),
);

/// (fadeLeft, fadeRight) from the fade widget's state key.
(bool, bool) _fadeEdges(WidgetTester tester) {
  final mask = tester.widget<ShaderMask>(find.byType(ShaderMask).first);
  final key = (mask.key! as ValueKey<String>).value;
  final parts = key.split('-');
  return (parts[3] == 'true', parts[4] == 'true');
}

void main() {
  group('pinned episode navigation policy', () {
    test('long list in a tall viewport pins', () {
      expect(
        detailEpisodeNavPinned(total: 25, viewportHeight: 800),
        isTrue,
      );
      expect(
        detailEpisodeNavPinned(total: 500, viewportHeight: 560),
        isTrue,
      );
    });

    test('short list or short viewport scrolls away', () {
      expect(
        detailEpisodeNavPinned(total: 24, viewportHeight: 800),
        isFalse,
      );
      expect(
        detailEpisodeNavPinned(total: 500, viewportHeight: 559),
        isFalse,
      );
      expect(detailEpisodeNavPinned(total: 1, viewportHeight: 800), isFalse);
    });

    test('extent is header plus one row per chip rail', () {
      expect(
        detailEpisodeNavExtent(
          textScaler: TextScaler.noScaling,
          chipRows: 0,
        ),
        70,
      );
      expect(
        detailEpisodeNavExtent(
          textScaler: TextScaler.noScaling,
          chipRows: 2,
        ),
        166,
      );
    });

    test('no season pill means no pill padding in the extent', () {
      final withPill = detailEpisodeNavExtent(
        textScaler: const TextScaler.linear(2),
        chipRows: 0,
      );
      final labelOnly = detailEpisodeNavExtent(
        textScaler: const TextScaler.linear(2),
        chipRows: 0,
        hasSeasonPill: false,
      );
      expect(labelOnly, lessThan(withPill));
      expect(labelOnly, 70, reason: '48dp circles still set the row');
    });

    test('extent grows with text scale instead of clipping the pill', () {
      final normal = detailEpisodeNavExtent(
        textScaler: TextScaler.noScaling,
        chipRows: 1,
      );
      final large = detailEpisodeNavExtent(
        textScaler: const TextScaler.linear(2),
        chipRows: 1,
      );
      expect(large, greaterThan(normal));
    });
  });

  group('synopsis overflow', () {
    bool overflows(String text, {double width = 320}) =>
        detailSynopsisOverflows(
          text: text,
          style: const TextStyle(fontSize: 15, height: 1.35),
          maxWidth: width,
          direction: TextDirection.ltr,
          scaler: TextScaler.noScaling,
        );

    test('short and empty synopses do not overflow', () {
      expect(overflows('A short story.'), isFalse);
      expect(overflows(''), isFalse);
      expect(overflows('   '), isFalse);
    });

    test('a long synopsis overflows four lines', () {
      expect(overflows('word ' * 200), isTrue);
    });

    test('the same text can fit wide and overflow narrow', () {
      final text = 'word ' * 30;
      expect(overflows(text, width: 1200), isFalse);
      expect(overflows(text, width: 160), isTrue);
    });
  });

  group('horizontal rail fade', () {
    Widget rail(int items) => SizedBox(
      width: 200,
      height: 50,
      child: DetailHorizontalFade(
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: items,
          itemBuilder: (_, i) => SizedBox(width: 80, child: Text('item $i')),
        ),
      ),
    );

    testWidgets('overflowing rail fades only the forward edge at rest', (
      tester,
    ) async {
      await tester.pumpWidget(_app(rail(10)));
      await tester.pump();
      final (left, right) = _fadeEdges(tester);
      expect(left, isFalse, reason: 'nothing before item 0');
      expect(right, isTrue, reason: 'more to the right');
    });

    testWidgets('scrolled to the end fades only the back edge', (
      tester,
    ) async {
      await tester.pumpWidget(_app(rail(10)));
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(-2000, 0));
      await tester.pumpAndSettle();
      final (left, right) = _fadeEdges(tester);
      expect(left, isTrue);
      expect(right, isFalse);
    });

    testWidgets('a rail that fits never fades', (tester) async {
      await tester.pumpWidget(_app(rail(2)));
      await tester.pump();
      final (left, right) = _fadeEdges(tester);
      expect(left, isFalse);
      expect(right, isFalse);
    });
  });

  group('pinned bar over a long list', () {
    Widget pinned({double textScale = 1}) {
      final extent = detailEpisodeNavExtent(
        textScaler: TextScaler.linear(textScale),
        chipRows: 1,
      );
      return _app(
        CustomScrollView(
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: DetailPinnedNavDelegate(
                extent: extent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
                      onJump: () {},
                    ),
                    RangeChips(
                      count: 4,
                      selected: 0,
                      episodeRanges: true,
                      labelFor: (i) => '${i * 50 + 1}–${(i + 1) * 50}',
                      onSelect: (_) {},
                    ),
                  ],
                ),
              ),
            ),
            SliverList.builder(
              itemCount: 100,
              itemBuilder: (_, i) =>
                  SizedBox(height: 60, child: Text('Episode ${i + 1}')),
            ),
          ],
        ),
        textScale: textScale,
      );
    }

    testWidgets('season and range stay put while episodes scroll under', (
      tester,
    ) async {
      await tester.pumpWidget(pinned());
      await tester.pumpAndSettle();
      expect(find.text('Season 2'), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(find.text('Season 2'), findsOneWidget);
      expect(find.text('51–100'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Season 2')).dy,
        lessThan(80),
        reason: 'the bar is pinned at the top, not scrolled away',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('large text does not overflow the pinned extent', (
      tester,
    ) async {
      await tester.pumpWidget(pinned(textScale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(find.text('Season 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('overview synopsis toggle', () {
    Widget overview(String synopsis) => _app(
      OverviewTab(
        cast: const [],
        relations: const [],
        seasons: const [],
        onOpenRelation: (_) {},
        onOpenPerson: (_) {},
        details: const SizedBox.shrink(),
        castLabel: 'Cast',
        synopsis: synopsis,
        genres: const [],
      ),
    );

    testWidgets('short synopsis has no dead Read more toggle', (tester) async {
      await tester.pumpWidget(overview('A short story.'));
      await tester.pumpAndSettle();
      expect(find.text('A short story.'), findsOneWidget);
      expect(find.text('Read more'), findsNothing);
    });

    testWidgets('long synopsis expands and collapses in place', (
      tester,
    ) async {
      await tester.pumpWidget(overview('word ' * 200));
      await tester.pumpAndSettle();
      expect(find.text('Read more'), findsOneWidget);
      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      expect(find.text('See less'), findsOneWidget);
      await tester.tap(find.text('See less'));
      await tester.pumpAndSettle();
      expect(find.text('Read more'), findsOneWidget);
    });

    testWidgets('a new title starts collapsed again', (tester) async {
      await tester.pumpWidget(overview('word ' * 200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      expect(find.text('See less'), findsOneWidget);
      await tester.pumpWidget(overview('other ' * 200));
      await tester.pumpAndSettle();
      expect(find.text('Read more'), findsOneWidget);
      expect(find.text('See less'), findsNothing);
    });
  });
}
