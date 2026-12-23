import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/home/see_all_screen_tv.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  const item1 = MediaItem(
    id: EntityId('1'),
    title: 'Attack on Titan',
    url: WebUrl('/aot'),
    type: ProviderType.anime,
    sourceId: SourceId('test'),
  );
  const item2 = MediaItem(
    id: EntityId('2'),
    title: 'Demon Slayer',
    url: WebUrl('/ds'),
    type: ProviderType.anime,
    sourceId: SourceId('test'),
  );

  testWidgets(
    'SeeAllScreenTv renders poster cards and first card has autofocus',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: AppRoutes.onGenerateRoute,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SeeAllScreenTv(
            title: 'Top Anime',
            items: const [item1, item2],
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Title is visible in the app bar.
      expect(find.text('Top Anime'), findsOneWidget);

      // Both poster titles are rendered as poster cards.
      expect(find.text('Attack on Titan'), findsOneWidget);
      expect(find.text('Demon Slayer'), findsOneWidget);

      // At least 2 TvFocusable cards are present.
      final focusables = tester
          .widgetList<TvFocusable>(find.byType(TvFocusable))
          .toList();
      expect(focusables.length, greaterThanOrEqualTo(2));

      // The very first poster has autofocus (Back in the app bar does not).
      final focused = tester
          .widgetList<TvFocusable>(find.byType(TvFocusable))
          .where((w) => w.autofocus);
      expect(focused, isNotEmpty);
    },
  );

  testWidgets('SeeAllScreenTv calls onTap with the correct item on OK-key', (
    tester,
  ) async {
    MediaItem? tapped;

    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Top Anime',
          items: const [item1, item2],
          onTap: (item) => tapped = item,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Trigger onTap on the autofocused poster (not the Back control).
    final poster = tester
        .widgetList<TvFocusable>(find.byType(TvFocusable))
        .firstWhere((w) => w.autofocus);
    poster.onTap!();

    expect(tapped, equals(item1));
  });

  testWidgets('searchable service grid opens search and runs its query', (
    tester,
  ) async {
    final queries = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            queries.add('$query/$page');
            // RB4 siklus 37: the short search-only grid now
            // index-loads catalogue page 2 (empty query) on
            // open, like scroll already did; end it there so
            // the search below is the only user query.
            return query.isEmpty
                ? const MediaItemPage(items: [], hasMore: false)
                : const MediaItemPage(items: [item2], hasMore: false);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('tv-see-all-search')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-see-all-filter')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tv-see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('tv-see-all-search-field')),
      'Dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(queries, ['/2', 'Dune/1'],
        reason: 'initial index-load, then the user search');

    await tester.tap(find.byKey(const ValueKey('tv-see-all-filter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tv-meta-filter-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-meta-filter-status')), findsNothing);
  });

  testWidgets('TV service search can advance past an empty result page', (
    tester,
  ) async {
    final requestedPages = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            requestedPages.add(page);
            // Siklus 37 index-load asks catalogue page 2 first
            // (empty query): end the catalogue there so the
            // searched empty page below is what advances.
            if (query.isEmpty) {
              return const MediaItemPage(items: [], hasMore: false);
            }
            return page == 1
                ? const MediaItemPage(items: [], hasMore: true)
                : const MediaItemPage(items: [item2], hasMore: false);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tv-see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('tv-see-all-search-field')),
      'Dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(requestedPages, [2, 1],
        reason: 'initial index-load, then search page 1');
    expect(find.byKey(const ValueKey('tv-see-all-next-page')), findsOneWidget);
    tester
        .widget<TvFocusable>(find.byKey(const ValueKey('tv-see-all-next-page')))
        .onTap!();
    await tester.pumpAndSettle();

    expect(requestedPages, [2, 1, 2]);
    expect(find.text('Demon Slayer'), findsOneWidget);
  });

  // R63: same id from another source is a different title (the old
  // _keyOf ignored sourceId and swallowed it).
  testWidgets('SeeAllScreenTv keeps same-id item from another source', (
    tester,
  ) async {
    const other = MediaItem(
      id: EntityId('1'),
      title: 'Other Source Show',
      url: WebUrl('/other'),
      type: ProviderType.anime,
      sourceId: SourceId('mihon:x'),
    );
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Top Anime',
          items: const [item1],
          onTap: (_) {},
          onLoadMore: (page) async =>
              page == 2 ? const [other] : const <MediaItem>[],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Other Source Show'), findsOneWidget);
  });

  // RB4 siklus 33 (jarum review32 #1): a failed next page is not
  // the end of the catalogue — honest footer + Retry, and Retry
  // refetches the same page instead of pagination dying silently.
  testWidgets('load-more failure shows Retry footer, retry appends page', (
    tester,
  ) async {
    final requestedPages = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Top Anime',
          items: const [item1],
          onTap: (_) {},
          onLoadMore: (page) async {
            requestedPages.add(page);
            if (requestedPages.length == 1) {
              throw StateError('metadata down');
            }
            return requestedPages.length == 2
                ? const [item2]
                : const <MediaItem>[];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requestedPages, [2]);
    expect(find.text('Failed to load'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('tv-see-all-load-more-retry')),
      findsOneWidget,
    );
    expect(find.text('Demon Slayer'), findsNothing);

    tester
        .widget<TvFocusable>(
          find.byKey(const ValueKey('tv-see-all-load-more-retry')),
        )
        .onTap!();
    await tester.pumpAndSettle();

    // Retry refetched page 2 (not page 3); the short grid then
    // auto-continues to page 3, which returns empty and ends.
    expect(requestedPages, [2, 2, 3]);
    expect(find.text('Demon Slayer'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('tv-see-all-load-more-retry')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus 34 (jarum review33 #1): a failed first search page
  // is an honest error with a D-pad Retry, never fake "No results".
  testWidgets('search failure shows Retry, retry runs same query', (
    tester,
  ) async {
    final queries = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            queries.add('$query/$page');
            // Siklus 37 initial index-load (empty query) ends
            // cleanly; the first searched page is the failure.
            if (query.isEmpty) {
              return const MediaItemPage(items: [], hasMore: false);
            }
            if (queries.where((q) => q.startsWith('Dune')).length == 1) {
              throw StateError('metadata down');
            }
            return const MediaItemPage(items: [item2], hasMore: false);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tv-see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('tv-see-all-search-field')),
      'Dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(queries, ['/2', 'Dune/1']);
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('No results'), findsNothing);
    expect(
      find.byKey(const ValueKey('tv-see-all-query-retry')),
      findsOneWidget,
    );

    tester
        .widget<TvFocusable>(find.byKey(const ValueKey('tv-see-all-query-retry')))
        .onTap!();
    await tester.pumpAndSettle();
    expect(queries, ['/2', 'Dune/1', 'Dune/1']);
    expect(find.text('Demon Slayer'), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-see-all-query-retry')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus 37 (jarum mundur siklus36, klaim RB6 lepas):
  // a search-only grid whose first page fits without scrolling
  // must index-load page 2 through onSearch, as _onScroll and
  // _loadMore already allowed. Before, _maybeLoadFromIndex
  // required onLoadMore and pagination stuck on page 1.
  testWidgets('search-only short grid index-loads page 2', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            calls.add('$query/$page');
            return const MediaItemPage(items: [item2], hasMore: false);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(calls, ['/2'],
        reason: 'page 2 auto-requested, no scroll or search');
    expect(find.text('Attack on Titan'), findsOneWidget);
    expect(find.text('Demon Slayer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus45 (jarum review44 #2): the TV index trigger
  // has no extent guard (D-pad prefetch is deliberate), so
  // empty/duplicate hasMore=true pages chained fetches
  // without bound while the last cells stayed built. The
  // phone cap (siklus44) must mirror here: auto chain stops
  // after 3 no-fresh pages, manual next still continues
  // exactly one page per tap without reviving the chain.
  testWidgets('TV empty hasMore pages stop auto-chain, manual continues',
      (tester) async {
    final requestedPages = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            requestedPages.add(page);
            return const MediaItemPage(items: [], hasMore: true);
          },
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(requestedPages.length, lessThanOrEqualTo(3),
        reason: 'TV auto chain capped, got $requestedPages');
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsOneWidget,
        reason: 'manual sparse paging still offered');
    final before = requestedPages.length;
    tester
        .widget<TvFocusable>(
            find.byKey(const ValueKey('tv-see-all-next-page')))
        .onTap!();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(requestedPages.length, before + 1,
        reason: 'manual tap fetches exactly one more page, '
            'got $requestedPages');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus46 (jarum review45 #2): after the no-fresh cap
  // stops the auto chain, the manual next-page button must
  // be reachable by D-pad from the last grid cell -- an
  // overlay button focus cannot reach is a dead grid on TV.
  // A new query must also reset the cap counter (phone
  // twin), so its sparse pages get a fresh auto budget.
  testWidgets('TV next-page reachable by D-pad after cap, query resets cap',
      (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            calls.add('$query/$page');
            if (query == 'x' && page == 1) {
              return const MediaItemPage(items: [item2], hasMore: true);
            }
            return const MediaItemPage(items: [], hasMore: true);
          },
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.length, lessThanOrEqualTo(3),
        reason: 'auto chain capped first, got $calls');
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsOneWidget);
    // D-pad down from the focused poster must land on the
    // next-page button, not trap in the grid.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 300));
    final focusContext = FocusManager.instance.primaryFocus?.context;
    var onNextPage = false;
    focusContext?.visitAncestorElements((element) {
      if (element.widget.key == const ValueKey('tv-see-all-next-page')) {
        onNextPage = true;
        return false;
      }
      return true;
    });
    expect(onNextPage, isTrue,
        reason: 'arrowDown from last cell reaches next-page');
    // New query resets the no-fresh counter: page 1 fresh,
    // then the auto chain gets a fresh budget of 3.
    tester
        .widget<TvFocusable>(
            find.byKey(const ValueKey('tv-see-all-search')))
        .onTap!();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'x');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.where((c) => c.startsWith('x/')).toList(),
        ['x/1', 'x/2', 'x/3', 'x/4'],
        reason: 'query change reset cap counter, got $calls');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus47 (jarum review46 #2): pin filter-change cap
  // reset directly (not inferred from the shared _runQuery
  // path), focus after tapping next-page, and arrowRight
  // from the last cell. Source/extension change builds a
  // new route/widget (late final items), so no in-place
  // reset exists to pin.
  testWidgets('TV filter change resets cap, next-page tap keeps focus',
      (tester) async {
    final calls = <String>[];
    var filtered = false;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            calls.add('$query/$page');
            if (filtered && page == 1) {
              return const MediaItemPage(items: [item2], hasMore: true);
            }
            return const MediaItemPage(items: [], hasMore: true);
          },
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.length, lessThanOrEqualTo(3),
        reason: 'auto chain capped first, got $calls');
    // arrowRight from the only/last cell must not trap:
    // siklus48 (jarum review47 #4) pin the exact landing --
    // the next-page button, probed live, not just non-null.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    bool focusOnKey(String key) {
      var found = false;
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
        if (element.widget.key == ValueKey(key)) {
          found = true;
          return false;
        }
        return true;
      });
      return found;
    }

    expect(focusOnKey('tv-see-all-next-page'), isTrue,
        reason: 'arrowRight from last cell lands on next-page');
    // Filter change (Apply) resets the no-fresh counter:
    // fresh page 1, then a fresh auto budget of 3.
    filtered = true;
    final before = calls.length;
    tester
        .widget<TvFocusable>(
            find.byKey(const ValueKey('tv-see-all-filter')))
        .onTap!();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tv-meta-filter-apply')));
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.sublist(before), ['/1', '/2', '/3', '/4'],
        reason: 'filter change reset cap counter, got $calls');
    // Tap next-page (manual sparse paging): one more page,
    // and focus is not lost when the button rebuilds.
    final beforeTap = calls.length;
    tester
        .widget<TvFocusable>(
            find.byKey(const ValueKey('tv-see-all-next-page')))
        .onTap!();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.length, beforeTap + 1,
        reason: 'next-page tap fetches exactly one page, got $calls');
    expect(focusOnKey('tv-see-all-next-page'), isTrue,
        reason: 'focus stays exactly on next-page after tap');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus49 (jarum review48 #4): D-pad centre/enter
  // activation from the focused next-page button (not a
  // tap / onTap call) fetches exactly one page; on the
  // last page the button unmounts and focus lands back on
  // the first poster -- alive (enter taps it), never on a
  // dead node. Probed live before pinning.
  testWidgets('TV D-pad enter pages once, last page focus on poster',
      (tester) async {
    final calls = <String>[];
    var manual = false;
    MediaItem? tapped;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (item) => tapped = item,
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            calls.add('$query/$page');
            if (manual) {
              return const MediaItemPage(items: [item2], hasMore: false);
            }
            return const MediaItemPage(items: [], hasMore: true);
          },
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    bool focusOnKey(String key) {
      var found = false;
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
        if (element.widget.key == ValueKey(key)) {
          found = true;
          return false;
        }
        return true;
      });
      return found;
    }

    expect(focusOnKey('tv-see-all-next-page'), isTrue,
        reason: 'arrowRight lands on next-page before enter');
    manual = true;
    final before = calls.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.length, before + 1,
        reason: 'D-pad enter fetches exactly one page, got $calls');
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsNothing,
        reason: 'last page: next-page button is gone');
    expect(FocusManager.instance.primaryFocus, isNotNull,
        reason: 'focus is not lost with the unmounted button');
    expect(focusOnKey('tv-see-all-next-page'), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tapped, equals(item1),
        reason: 'focus landed on the first poster, enter taps it');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus50 (jarum review49 #4a-#4c): probed live at a
  // wide 1920x1080 TV viewport. select (DPAD_CENTER) pages
  // exactly like enter; arrowRight from the first poster on
  // the last page moves to the second poster (the siklus49
  // no-move note was a narrow-viewport artefact); repeated
  // enter while the manual fetch is in flight fetches
  // exactly one page.
  testWidgets('TV select pages, wide arrowRight moves, enter spam once',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    var manual = false;
    final gate = Completer<void>();
    MediaItem? tapped;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (item) => tapped = item,
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            calls.add('$query/$page');
            if (manual) {
              await gate.future;
              return const MediaItemPage(items: [item2], hasMore: false);
            }
            return const MediaItemPage(items: [], hasMore: true);
          },
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    bool focusOnKey(String key) {
      var found = false;
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
        if (element.widget.key == ValueKey(key)) {
          found = true;
          return false;
        }
        return true;
      });
      return found;
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    expect(focusOnKey('tv-see-all-next-page'), isTrue);
    manual = true;
    final before = calls.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls.length, before + 1,
        reason: 'select+enter spam during fetch = one page, got $calls');
    gate.complete();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('tv-see-all-next-page')), findsNothing,
        reason: 'last page after select: button gone');
    // Focus is on the first poster; wide-viewport arrowRight
    // reaches the second poster, enter taps it.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tapped, equals(item2),
        reason: 'arrowRight poster1->poster2 at TV width');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus50 (jarum review49 #4d): last page arriving
  // empty while focus sits on next-page lands focus on the
  // first poster (alive, enter taps it); a truly empty grid
  // is not a focus trap -- arrowDown reaches the header.
  testWidgets('TV empty last page and empty grid keep live focus',
      (tester) async {
    var manual = false;
    MediaItem? tapped;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [item1],
          onTap: (item) => tapped = item,
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async => manual
              ? const MediaItemPage(items: [], hasMore: false)
              : const MediaItemPage(items: [], hasMore: true),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    manual = true;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('tv-see-all-next-page')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tapped, equals(item1),
        reason: 'empty last page: focus alive on first poster');
    expect(tester.takeException(), isNull);

    // Truly empty grid: arrowDown must reach a header control.
    // Unmount first -- same-type pumpWidget would keep the
    // previous state (late-final items) and not be empty.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: const [],
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async =>
              const MediaItemPage(items: [], hasMore: false),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 300));
    var onSearch = false;
    FocusManager.instance.primaryFocus?.context
        ?.visitAncestorElements((element) {
      if (element.widget.key == const ValueKey('tv-see-all-search')) {
        onSearch = true;
        return false;
      }
      return true;
    });
    expect(onSearch, isTrue,
        reason: 'empty grid arrowDown reaches header search');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus51 (jarum review50 #4b/#4e): select-only spam
  // while gated fetches one page, and total pages after the
  // gate releases is exactly that one manual page (sparse
  // auto-chain already exhausted in setup); focus stays
  // alive on a poster afterwards.
  testWidgets('TV select spam gated fetches exactly one page total',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    var manual = false;
    final gate = Completer<void>();
    MediaItem? tapped;
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: AppRoutes.onGenerateRoute,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SeeAllScreenTv(
        title: 'Netflix',
        items: const [item1],
        onTap: (item) => tapped = item,
        filterKind: ZKind.movie,
        onSearch: (query, filters, page) async {
          calls.add('$query/$page');
          if (manual) {
            await gate.future;
            return const MediaItemPage(items: [item2], hasMore: false);
          }
          return const MediaItemPage(items: [], hasMore: true);
        },
      ),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    manual = true;
    final before = calls.length;
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.length, before + 1,
        reason: 'select spam during fetch = one page, got $calls');
    gate.complete();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.length, before + 1,
        reason: 'no extra page after gate release, got $calls');
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tapped, equals(item1),
        reason: 'focus alive on first poster after select spam');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus52 (jarum review51 #4): row-end wrap, narrow
  // viewport columns, and viewport shrink while focus sits
  // on next-page. Probed live first: arrowRight at a row
  // end does NOT wrap (focus stays), arrowDown reaches the
  // same column next row, arrowLeft at row start stays;
  // 600px wide is 4 columns; shrinking 1920->800 with focus
  // on next-page keeps focus alive and enter still pages.
  testWidgets('TV row ends do not wrap, narrow grid columns',
      (tester) async {
    MediaItem item(int n) => MediaItem(
          id: EntityId('$n'),
          title: 'Item$n',
          url: WebUrl('/$n'),
          type: ProviderType.anime,
          sourceId: const SourceId('test'),
        );
    Future<void> pumpGrid(Size size, void Function(MediaItem) onTap) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SeeAllScreenTv(
          title: 'Netflix',
          items: [for (var i = 1; i <= 20; i++) item(i)],
          onTap: onTap,
        ),
      ));
      await tester.pumpAndSettle();
    }

    addTearDown(tester.view.reset);
    MediaItem? tapped;
    Future<String?> keyEnter(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 200));
      return tapped?.title;
    }

    await pumpGrid(const Size(1920, 1080), (m) => tapped = m);
    for (var i = 0; i < 5; i++) {
      await keyEnter(LogicalKeyboardKey.arrowRight);
    }
    expect(tapped?.title, 'Item6', reason: 'row end at TV width');
    expect(await keyEnter(LogicalKeyboardKey.arrowRight), 'Item6',
        reason: 'arrowRight at row end does not wrap');
    expect(await keyEnter(LogicalKeyboardKey.arrowDown), 'Item12',
        reason: 'arrowDown same column next row');
    for (var i = 0; i < 5; i++) {
      await keyEnter(LogicalKeyboardKey.arrowLeft);
    }
    expect(tapped?.title, 'Item7', reason: 'row start second row');
    expect(await keyEnter(LogicalKeyboardKey.arrowLeft), 'Item7',
        reason: 'arrowLeft at row start does not wrap');
    expect(tester.takeException(), isNull);
    // Narrow split-screen width: 4 columns, same end rules.
    tapped = null;
    await pumpGrid(const Size(600, 800), (m) => tapped = m);
    for (var i = 0; i < 3; i++) {
      await keyEnter(LogicalKeyboardKey.arrowRight);
    }
    expect(tapped?.title, 'Item4', reason: 'narrow row end');
    expect(await keyEnter(LogicalKeyboardKey.arrowRight), 'Item4',
        reason: 'narrow arrowRight at row end stays');
    expect(await keyEnter(LogicalKeyboardKey.arrowDown), 'Item8',
        reason: 'narrow arrowDown next row');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus53 (jarum review52 #4): query shrink while
  // focus sits on next-page. Probed live first: the list
  // shrank, next-page vanished and results rendered with
  // no exception, but focus died in the scope -- enter and
  // arrows never reached the result poster, so a remote
  // user was stranded after submitting a search. Focus
  // must land on the first result; empty results fall
  // back to the search toggle, a failed query to Retry.
  testWidgets('TV query shrink from next-page focus lands on result',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    bool focusOnKey(String key) {
      var found = false;
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
        if (element.widget.key == ValueKey(key)) {
          found = true;
          return false;
        }
        return true;
      });
      return found;
    }

    MediaItem? tapped;
    final calls = <String>[];
    var zFails = true;
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: AppRoutes.onGenerateRoute,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SeeAllScreenTv(
        title: 'Netflix',
        items: const [item1],
        onTap: (item) => tapped = item,
        onSearch: (query, filters, page) async {
          calls.add('$query/$page');
          if (query == 'x') {
            return const MediaItemPage(items: [item2], hasMore: false);
          }
          if (query == 'y') {
            return const MediaItemPage(items: [], hasMore: false);
          }
          if (query == 'z') {
            if (zFails) throw StateError('boom');
            return const MediaItemPage(items: [item2], hasMore: false);
          }
          return const MediaItemPage(items: [], hasMore: true);
        },
      ),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    expect(focusOnKey('tv-see-all-next-page'), isTrue,
        reason: 'focus on next-page before the query shrink');
    await tester.tap(find.byKey(const ValueKey('tv-see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'x');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsNothing,
        reason: 'query shrink removes next-page, got $calls');
    expect(find.text('Demon Slayer'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tapped, equals(item2),
        reason: 'focus lands on first result after query shrink');
    // Empty result: focus falls back to the search toggle,
    // never dead in the scope.
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'y');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Demon Slayer'), findsNothing);
    expect(focusOnKey('tv-see-all-search'), isTrue,
        reason: 'empty query focus falls back to search toggle');
    expect(tester.takeException(), isNull);
    // Failed query: focus lands on Retry; enter retries and
    // the recovered result takes focus.
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'z');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tv-see-all-query-retry')),
        findsOneWidget);
    expect(focusOnKey('tv-see-all-query-retry'), isTrue,
        reason: 'failed query focus lands on Retry');
    zFails = false;
    tapped = null;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Demon Slayer'), findsOneWidget,
        reason: 'retry after focus recovery, got $calls');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tapped, equals(item2),
        reason: 'recovered result takes focus after retry');
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV shrink viewport with focus on next-page',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    var manual = false;
    MediaItem? tapped;
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: AppRoutes.onGenerateRoute,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SeeAllScreenTv(
        title: 'Netflix',
        items: const [item1],
        onTap: (item) => tapped = item,
        onSearch: (query, filters, page) async {
          calls.add('$query/$page');
          return manual
              ? const MediaItemPage(items: [item2], hasMore: false)
              : const MediaItemPage(items: [], hasMore: true);
        },
      ),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    // Shrink to split-screen while focus is on next-page.
    tester.view.physicalSize = const Size(800, 600);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull,
        reason: 'shrink with next-page focus does not crash');
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsOneWidget,
        reason: 'next-page survives viewport shrink');
    manual = true;
    final before = calls.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls.length, before + 1,
        reason: 'enter after shrink pages once, got $calls');
    expect(find.byKey(const ValueKey('tv-see-all-next-page')),
        findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tapped, equals(item1),
        reason: 'focus alive on poster after shrink + last page');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus54 (jarum review53 #4): query submitted
  // from a deep scroll -- many results, so the first
  // tile is lazy and may not be built when the
  // post-frame focus request fires. Focus must still
  // land on the first result (enter taps it), never
  // dead in the scope or stranded deep in the grid.
  testWidgets('TV query from deep scroll lands on first result',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    MediaItem gen(String prefix, int i) => MediaItem(
          id: EntityId('$prefix$i'),
          title: '$prefix $i',
          url: WebUrl('/$prefix$i'),
          type: ProviderType.anime,
          sourceId: SourceId('test'),
        );
    MediaItem? tapped;
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: AppRoutes.onGenerateRoute,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SeeAllScreenTv(
        title: 'Netflix',
        items: [for (var i = 0; i < 60; i++) gen('Old', i)],
        onTap: (item) => tapped = item,
        onSearch: (query, filters, page) async => query == 'x'
            ? MediaItemPage(
                items: [for (var i = 0; i < 60; i++) gen('New', i)],
                hasMore: false)
            : const MediaItemPage(items: [], hasMore: false),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Old 0'), findsOneWidget);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Old 0'), findsNothing,
        reason: 'deep scroll: first tile unbuilt before query');
    await tester.tap(find.byKey(const ValueKey('tv-see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'x');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('New 0'), findsOneWidget,
        reason: 'query results start at the top from deep scroll');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tapped?.title, 'New 0',
        reason: 'focus lands on first result from deep scroll');
    expect(tester.takeException(), isNull);
  });
  // RB4 siklus55 (jarum review54 #4a): jumpTo(0) ran
  // BEFORE the dead-focus check. Decided deliberately:
  // new results start at the top (siklus54), and a gated
  // query passes empty-grid frames that release the deep
  // offset anyway -- but live focus is never stolen, and
  // the jump itself is now behind the dead-focus check
  // so a same-frame refill cannot drag scroll either
  // (next test).
  testWidgets('TV gated query with live focus keeps focus, top',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    bool focusOnKey(String key) {
      var found = false;
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
        if (element.widget.key == ValueKey(key)) {
          found = true;
          return false;
        }
        return true;
      });
      return found;
    }

    MediaItem gen(String prefix, int i) => MediaItem(
          id: EntityId('$prefix$i'),
          title: '$prefix $i',
          url: WebUrl('/$prefix$i'),
          type: ProviderType.anime,
          sourceId: SourceId('test'),
        );
    final gate = Completer<MediaItemPage>();
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: AppRoutes.onGenerateRoute,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SeeAllScreenTv(
        title: 'Netflix',
        items: [for (var i = 0; i < 60; i++) gen('Old', i)],
        onTap: (_) {},
        onSearch: (query, filters, page) => gate.future,
      ),
    ));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Old 0'), findsNothing,
        reason: 'deep scroll before the gated query');
    await tester.tap(find.byKey(const ValueKey('tv-see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'x');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    // While the query loads, the user D-pads to the search
    // toggle: live focus, not dead in the scope.
    tester
        .widget<TvFocusable>(
            find.byKey(const ValueKey('tv-see-all-search')))
        .focusNode!
        .requestFocus();
    await tester.pump();
    expect(focusOnKey('tv-see-all-search'), isTrue,
        reason: 'live focus on the toggle while query loads');
    gate.complete(MediaItemPage(
      items: [for (var i = 0; i < 60; i++) gen('New', i)],
      hasMore: false,
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(focusOnKey('tv-see-all-search'), isTrue,
        reason: 'query outcome does not steal live focus');
    expect(find.text('New 0'), findsOneWidget,
        reason: 'new results start at the top after empty frames');
  });

  // Same-frame refill (instant source): no empty-grid
  // frame releases the offset, so this is where the
  // pre-siklus55 jumpTo-before-dead-check dragged the
  // scroll under live focus. Anti-steal covers scroll.
  testWidgets('TV instant query with live focus keeps deep scroll',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    bool focusOnKey(String key) {
      var found = false;
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
        if (element.widget.key == ValueKey(key)) {
          found = true;
          return false;
        }
        return true;
      });
      return found;
    }

    MediaItem gen(String prefix, int i) => MediaItem(
          id: EntityId('$prefix$i'),
          title: '$prefix $i',
          url: WebUrl('/$prefix$i'),
          type: ProviderType.anime,
          sourceId: SourceId('test'),
        );
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: AppRoutes.onGenerateRoute,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SeeAllScreenTv(
        title: 'Netflix',
        items: [for (var i = 0; i < 60; i++) gen('Old', i)],
        onTap: (_) {},
        onSearch: (query, filters, page) async => MediaItemPage(
          items: [for (var i = 0; i < 60; i++) gen('New', i)],
          hasMore: false,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Old 0'), findsNothing,
        reason: 'deep scroll before the instant query');
    await tester.tap(find.byKey(const ValueKey('tv-see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'x');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    // Live focus before any frame: the refill lands in
    // the same frame batch, offset still deep.
    tester
        .widget<TvFocusable>(
            find.byKey(const ValueKey('tv-see-all-search')))
        .focusNode!
        .requestFocus();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(focusOnKey('tv-see-all-search'), isTrue,
        reason: 'instant query does not steal live focus');
    expect(find.text('New 0'), findsNothing,
        reason: 'live focus: jumpTo does not drag scroll');
    expect(find.textContaining('New '), findsWidgets,
        reason: 'deep results on screen at the kept offset');
  });

  // RB4 siklus55 (jarum review54 #4b): empty and failed
  // outcomes from a deep scroll. The retry/toggle live
  // outside the lazy grid, so focus must land on them
  // even though the first tile was never built.
  testWidgets('TV empty and failed query from deep scroll focus',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    bool focusOnKey(String key) {
      var found = false;
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
        if (element.widget.key == ValueKey(key)) {
          found = true;
          return false;
        }
        return true;
      });
      return found;
    }

    MediaItem gen(String prefix, int i) => MediaItem(
          id: EntityId('$prefix$i'),
          title: '$prefix $i',
          url: WebUrl('/$prefix$i'),
          type: ProviderType.anime,
          sourceId: SourceId('test'),
        );
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: AppRoutes.onGenerateRoute,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SeeAllScreenTv(
        title: 'Netflix',
        items: [for (var i = 0; i < 60; i++) gen('Old', i)],
        onTap: (_) {},
        onSearch: (query, filters, page) async {
          if (query == 'y') {
            return const MediaItemPage(items: [], hasMore: false);
          }
          if (query == 'z') throw StateError('boom');
          return MediaItemPage(
            items: [for (var i = 0; i < 60; i++) gen('New', i)],
            hasMore: false,
          );
        },
      ),
    ));
    await tester.pumpAndSettle();
    Future<void> deepScroll() async {
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }

    await deepScroll();
    expect(find.text('Old 0'), findsNothing,
        reason: 'deep scroll before the empty query');
    await tester.tap(find.byKey(const ValueKey('tv-see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'y');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(focusOnKey('tv-see-all-search'), isTrue,
        reason: 'empty from deep scroll focuses the toggle');
    // Back to a full grid, deep again, then fail.
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'x');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('New 0'), findsOneWidget,
        reason: 'full results restart at the top');
    await deepScroll();
    expect(find.text('New 0'), findsNothing,
        reason: 'deep scroll before the failed query');
    await tester.enterText(
        find.byKey(const ValueKey('tv-see-all-search-field')), 'z');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('tv-see-all-query-retry')),
        findsOneWidget);
    expect(focusOnKey('tv-see-all-query-retry'), isTrue,
        reason: 'failed from deep scroll focuses Retry');
  });

}
