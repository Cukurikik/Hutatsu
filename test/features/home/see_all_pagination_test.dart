import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/features/home/see_all_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(
  EntityId id, {
  String? url,
  String sourceId = 'ani:1',
  String? title,
}) => MediaItem(
  id: EntityId(id),
  title: title ?? id,
  // Null cover keeps PosterCard on its placeholder — no network in tests.
  cover: null,
  url: WebUrl(url ?? 'https://x.test/$id'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
);

List<MediaItem> _page(int start, int count) => [
  for (var i = start; i < start + count; i++) _item(EntityId('m$i')),
];

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  setUp(() {
    if (sl.isRegistered<AppMode>()) sl.unregister<AppMode>();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
  });

  tearDown(() {
    if (sl.isRegistered<AppMode>()) sl.unregister<AppMode>();
  });

  testWidgets('onLoadMore == null keeps a fixed list (no pagination)', (
    tester,
  ) async {
    var loadCalls = 0;
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Fixed',
          items: _page(0, 30),
          onTap: (_) {},
          onLoadMore: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No loading spinner is ever attached in the non-paginating configuration.
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // Dragging to the bottom must NOT fetch anything.
    await tester.fling(find.byType(GridView), const Offset(0, -4000), 4000);
    await tester.pumpAndSettle();
    expect(loadCalls, 0);
  });

  testWidgets('lazyFixedList reveals a fixed list in batches on scroll', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Lazy JS',
          items: _page(0, 50),
          onTap: (_) {},
          lazyFixedList: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    GridView grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.childrenDelegate as SliverChildBuilderDelegate).childCount,
      24,
    );

    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pumpAndSettle();
    grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.childrenDelegate as SliverChildBuilderDelegate).childCount,
      greaterThan(24),
    );

    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pumpAndSettle();
    grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.childrenDelegate as SliverChildBuilderDelegate).childCount,
      50,
    );
  });

  testWidgets('appends the next page and dedupes already-seen items', (
    tester,
  ) async {
    final pagesRequested = <int>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Paged',
          items: _page(0, 30), // page 1: m0..m29
          onTap: (_) {},
          onLoadMore: (page) async {
            pagesRequested.add(page);
            if (page == 2) {
              // Overlaps page 1 by one item (m29) to exercise dedupe.
              return [_item(EntityId('m29')), ..._page(30, 20)]; // m30..m49 + dup
            }
            return const []; // page 3 → end of list
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll to the bottom to trip the near-end threshold.
    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pumpAndSettle();

    // Page 2 was requested and its NEW items appended (dup m29 dropped):
    // 30 (page 1) + 20 unique (m30..m49, the leading m29 deduped) = 50.
    expect(pagesRequested.contains(2), isTrue);
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.childCount, 50);
  });

  testWidgets('stops paging once a page returns nothing new', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'EndSoon',
          items: _page(0, 30),
          onTap: (_) {},
          onLoadMore: (page) async {
            calls++;
            return const []; // immediately end
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Fling to bottom a few times; the empty first response sets _end, so no
    // matter how often we reach the bottom afterwards it never fetches again.
    for (var i = 0; i < 3; i++) {
      await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
      await tester.pumpAndSettle();
    }
    expect(calls, 1);
  });

  testWidgets('service catalogue search and filter controls are available', (
    tester,
  ) async {
    final queries = <String>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 2),
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            queries.add('$query/$page');
            return MediaItemPage(items: _page(20, 1), hasMore: false);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // RB4 siklus 38: the 2-item first page fits without
    // scrolling, so the index trigger auto-requests the
    // empty-query catalogue page 2 on open (contract pinned).
    expect(queries, ['/2']);
    expect(find.byKey(const ValueKey('see-all-search')), findsOneWidget);
    expect(find.byKey(const ValueKey('see-all-filter')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('see-all-search-field')),
      'Dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(queries, ['/2', 'Dune/1']);

    await tester.tap(find.byKey(const ValueKey('see-all-filter')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('GENRES'), findsOneWidget);
    expect(find.text('YEAR'), findsOneWidget);
    expect(find.text('FORMAT'), findsOneWidget);
    expect(find.text('STATUS'), findsNothing);
  });

  testWidgets('an empty service search page can continue to later pages', (
    tester,
  ) async {
    final pagesRequested = <int>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 2),
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            pagesRequested.add(page);
            // Empty-query page 2 is the catalogue browse the
            // index trigger auto-requests on open (siklus 38);
            // only the submitted Dune page 1 is empty here.
            return query.isNotEmpty && page == 1
                ? const MediaItemPage(items: [], hasMore: true)
                : MediaItemPage(items: _page(20, 1), hasMore: false);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('see-all-search-field')),
      'Dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    // [2] = index-trigger catalogue page on open, [1] = Dune.
    expect(pagesRequested, [2, 1]);
    expect(find.byKey(const ValueKey('see-all-next-page')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('see-all-next-page')));
    await tester.pumpAndSettle();
    expect(pagesRequested, [2, 1, 2]);
    expect(find.text('m20'), findsOneWidget);
  });

  // R63: identity is (sourceId, catalogueKind, tagged id/url). The old
  // _keyOf ignored sourceId, so this page-2 item was swallowed.
  testWidgets('same id from another source is not a duplicate', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Paged',
          items: _page(0, 30),
          onTap: (_) {},
          onLoadMore: (page) async => page == 2
              ? [
                  _item(
                    EntityId('m0'),
                    sourceId: 'mihon:x',
                    title: 'Other Source',
                  ),
                ]
              : const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pumpAndSettle();
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.childrenDelegate as SliverChildBuilderDelegate).childCount,
      31,
    );
  });

  // R63: a true duplicate (same source+id) whose url changed is still a
  // duplicate, and a page of only duplicates ends paging.
  testWidgets('duplicate with a changed url ends paging', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Paged',
          items: _page(0, 30),
          onTap: (_) {},
          onLoadMore: (page) async {
            calls++;
            return [
              _item(EntityId('m0'), url: 'https://x.test/m0?token=new'),
            ];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
      await tester.pumpAndSettle();
    }
    expect(calls, 1);
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.childrenDelegate as SliverChildBuilderDelegate).childCount,
      30,
    );
  });

  // R63: in onSearch mode hasMore is authoritative — an all-duplicate
  // page with hasMore true must NOT end paging.
  testWidgets('search duplicate page with hasMore keeps paging', (
    tester,
  ) async {
    final pagesRequested = <int>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 2),
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            pagesRequested.add(page);
            return switch (page) {
              1 => MediaItemPage(items: _page(20, 1), hasMore: true),
              2 => MediaItemPage(
                items: [
                  _item(EntityId('m20'), url: 'https://x.test/m20?tok=2'),
                ],
                hasMore: true,
              ),
              _ => MediaItemPage(items: _page(21, 1), hasMore: false),
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('see-all-search-field')),
      'Dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    // Siklus 38 index trigger: the short grid auto-requests
    // ''/2 then ''/3 on open; Dune/1 leaves a 1-item grid
    // that auto-requests Dune/2 (the dup page, hasMore true
    // keeps paging) and then Dune/3 — no tap or scroll. The
    // dup page not ending paging is exactly this test's
    // subject, now proven through the auto chain.
    expect(pagesRequested, [2, 3, 1, 2, 3]);
    expect(find.byKey(const ValueKey('see-all-next-page')), findsNothing);
    expect(find.text('m21'), findsOneWidget);
  });

  // R63 lazyFixedList: the raw offset must advance past a fully
  // duplicate batch instead of ending before later unique items.
  testWidgets('lazyFixedList skips a duplicate batch to later items', (
    tester,
  ) async {
    final items = [
      ..._page(0, 24),
      ..._page(0, 24), // whole second batch duplicates the first
      ..._page(24, 10),
    ];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Lazy JS',
          items: items,
          onTap: (_) {},
          lazyFixedList: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
      await tester.pumpAndSettle();
    }
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.childrenDelegate as SliverChildBuilderDelegate).childCount,
      34,
    );
  });

  // RB4 siklus 34 (jarum review33 #1): phone twin of the TV
  // load-more failure state — honest footer + Retry, no silent
  // end, no scroll auto-retry, Retry refetches the same page.
  testWidgets('load-more failure shows Retry, retry refetches same page', (
    tester,
  ) async {
    final requestedPages = <int>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Paged',
          items: _page(0, 30),
          onTap: (_) {},
          onLoadMore: (page) async {
            requestedPages.add(page);
            if (requestedPages.length == 1) {
              throw StateError('metadata down');
            }
            return requestedPages.length == 2
                ? _page(30, 5)
                : const <MediaItem>[];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pumpAndSettle();

    expect(requestedPages, [2]);
    expect(find.text('Failed to load'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('see-all-load-more-retry')),
      findsOneWidget,
    );

    // Scrolling again must not hammer the down source.
    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pumpAndSettle();
    expect(requestedPages, [2]);

    await tester.tap(find.byKey(const ValueKey('see-all-load-more-retry')));
    await tester.pumpAndSettle();
    expect(requestedPages, [2, 2]);
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.childrenDelegate as SliverChildBuilderDelegate).childCount,
      35,
    );
    expect(find.byKey(const ValueKey('see-all-load-more-retry')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus 34 (jarum review33 #1): a failed first search page
  // is an honest error with Retry, never a fake "No results".
  testWidgets('search failure shows Retry, retry runs same query', (
    tester,
  ) async {
    final queries = <String>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 3),
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            queries.add('$query/$page');
            // The index trigger auto-requests ''/2 on open
            // (siklus 38); only the first submitted Dune
            // page fails, which is this test's subject.
            if (query == 'Dune' && page == 1 && queries.length == 2) {
              throw StateError('metadata down');
            }
            return query.isEmpty
                ? const MediaItemPage(items: [], hasMore: false)
                : MediaItemPage(items: _page(99, 1), hasMore: false);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('see-all-search-field')),
      'Dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(queries, ['/2', 'Dune/1']);
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('No results'), findsNothing);
    expect(find.byKey(const ValueKey('see-all-query-retry')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('see-all-query-retry')));
    await tester.pumpAndSettle();
    expect(queries, ['/2', 'Dune/1', 'Dune/1']);
    expect(find.text('m99'), findsOneWidget);
    expect(find.byKey(const ValueKey('see-all-query-retry')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus 35: a hung next-page fetch hits the see-all
  // deadline and lands in the honest Retry state instead of
  // spinning forever (callers without their own timeout).
  testWidgets('hung load-more deadline shows Retry, retry refetches', (
    tester,
  ) async {
    final requestedPages = <int>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Paged',
          items: _page(0, 30),
          onTap: (_) {},
          actionTimeout: const Duration(milliseconds: 50),
          onLoadMore: (page) {
            requestedPages.add(page);
            if (requestedPages.length == 1) {
              return Completer<List<MediaItem>>().future; // hangs
            }
            return Future.value(_page(30, 5));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpAndSettle();

    expect(requestedPages, [2]);
    expect(
      find.byKey(const ValueKey('see-all-load-more-retry')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('see-all-load-more-retry')));
    await tester.pumpAndSettle();
    expect(requestedPages, [2, 2]);
    expect(find.byKey(const ValueKey('see-all-load-more-retry')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus 35: load-more pages the SUBMITTED query, not the
  // live text field edited without submitting.
  testWidgets('load-more uses submitted query after unsubmitted edit', (
    tester,
  ) async {
    final calls = <String>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 3),
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            calls.add('$query:$page');
            return MediaItemPage(
              items: page == 1 ? _page(0, 30) : _page(30, 5),
              hasMore: page == 1,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('see-all-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('see-all-search-field')),
      'Dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    // ':2' = index-trigger catalogue page on open (siklus 38).
    expect(calls, [':2', 'Dune:1']);

    // Edit without submitting, then page: still Dune page 2.
    await tester.enterText(
      find.byKey(const ValueKey('see-all-search-field')),
      'Other',
    );
    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pumpAndSettle();
    expect(calls, [':2', 'Dune:1', 'Dune:2']);
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus 38 (jarum review37): phone twin of the TV
  // index trigger — a 1-item first page fits without
  // scrolling, so no scroll ever fires; page 2 must be
  // requested from the built index instead.
  testWidgets('short onLoadMore grid index-loads page 2 without scroll', (
    tester,
  ) async {
    final pagesRequested = <int>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Paged',
          items: _page(0, 1),
          onTap: (_) {},
          onLoadMore: (page) async {
            pagesRequested.add(page);
            return page == 2 ? _page(1, 1) : const [];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Still short after page 2, so the trigger chains page 3
    // (empty = end) instead of leaving a 2-item grid stuck.
    expect(pagesRequested, [2, 3], reason: 'auto pages, no scroll/search');
    expect(find.text('m1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus 38: search-only short grid index-loads through
  // onSearch with the empty (catalogue) query — the contract
  // documented on SeeAllScreen.onSearch, pinned here. A
  // failure there must not auto-retry from the index trigger.
  testWidgets('short search-only grid index-loads empty-query page 2 once', (
    tester,
  ) async {
    final calls = <String>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 1),
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            calls.add('$query/$page');
            throw StateError('metadata down');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, ['/2'], reason: 'exactly one auto request, no hammer');
    expect(find.text('Failed to load'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('see-all-load-more-retry')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus44 (jarum review38 #1): a short grid whose
  // search pages are all empty/duplicate with hasMore=true
  // must not auto-chain fetches without bound. Sparse
  // paging stays legal (R63): the manual next-page button
  // still continues after the automatic chain stops.
  testWidgets('empty hasMore pages stop auto-chain, manual continues', (
    tester,
  ) async {
    final pagesRequested = <int>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 1),
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            pagesRequested.add(page);
            return const MediaItemPage(items: [], hasMore: true);
          },
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(pagesRequested.length, lessThanOrEqualTo(3),
        reason: 'auto chain capped, got $pagesRequested');
    expect(find.byKey(const ValueKey('see-all-next-page')), findsOneWidget,
        reason: 'manual sparse paging still offered');
    final before = pagesRequested.length;
    await tester.tap(find.byKey(const ValueKey('see-all-next-page')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(pagesRequested.length, before + 1,
        reason: 'manual tap fetches exactly one more page');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus44 (jarum review38 #5): lazyFixedList on a
  // very large screen where the first batch fits without
  // scrolling must reveal more batches until scrollable or
  // exhausted; on a normal screen it stays scroll-only
  // (the batch test above still sees exactly 24 first).
  testWidgets('lazyFixedList huge screen reveals past first batch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Lazy JS',
          items: _page(0, 50),
          onTap: (_) {},
          lazyFixedList: true,
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.childrenDelegate as SliverChildBuilderDelegate).childCount,
      greaterThan(24),
      reason: 'no scroll possible, so reveal must not stall at 24',
    );
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus45 (jarum review44 #2): after the auto cap, a
  // manual next-page tap that is also no-fresh fetches exactly
  // one page and does NOT revive the automatic chain (counter
  // keeps rising); a new query (the _runQuery path a filter
  // change with the same query also takes) resets the counter
  // so its own sparse chain gets a fresh cap budget.
  testWidgets('manual no-fresh does not revive auto chain, query resets',
      (tester) async {
    final requested = <String>[];
    await tester.pumpWidget(
      _wrap(
        SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 1),
          onTap: (_) {},
          filterKind: ZKind.movie,
          onSearch: (query, filters, page) async {
            requested.add('$query/$page');
            return page == 1
                ? MediaItemPage(items: _page(100, 1), hasMore: true)
                : const MediaItemPage(items: [], hasMore: true);
          },
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(requested.length, lessThanOrEqualTo(3),
        reason: 'auto chain capped, got $requested');
    for (var tap = 0; tap < 2; tap++) {
      final before = requested.length;
      await tester.tap(find.byKey(const ValueKey('see-all-next-page')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(requested.length, before + 1,
          reason: 'manual tap $tap: one page, no auto revive, '
              'got $requested');
    }
    await tester.tap(find.byKey(const ValueKey('see-all-search')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(
      find.byKey(const ValueKey('see-all-search-field')),
      'dune',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final dune = requested.where((r) => r.startsWith('dune/')).toList();
    expect(dune.length, greaterThan(1),
        reason: 'new query resets the no-fresh counter, got $requested');
    expect(dune.length, lessThanOrEqualTo(4),
        reason: 'reset budget is still capped (page 1 + 3), got $dune');
    expect(tester.takeException(), isNull);
  });
}
