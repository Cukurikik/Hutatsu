import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/see_all_screen.dart';

MediaItem _item(String id) => MediaItem(
  id: EntityId(id),
  title: id,
  cover: null,
  url: WebUrl('https://x.test/$id'),
  type: ProviderType.anime,
  sourceId: const SourceId('ani:1'),
);

List<MediaItem> _page(int start, int count) => [
  for (var i = start; i < start + count; i++) _item('m$i'),
];

void main() {
  setUp(() {
    if (sl.isRegistered<AppMode>()) sl.unregister<AppMode>();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
  });
  tearDown(() {
    if (sl.isRegistered<AppMode>()) sl.unregister<AppMode>();
  });

  testWidgets('failed next page offers Retry, not a silent end', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SeeAllScreen(
          title: 'Paged',
          items: _page(0, 30),
          onTap: (_) {},
          onLoadMore: (page) async {
            calls++;
            if (calls == 1) throw StateError('source down');
            return _page(30, 5);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(
      find.byKey(const ValueKey('see-all-load-more-retry')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('see-all-load-more-retry')));
    await tester.pumpAndSettle();
    expect(calls, 2);
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.childCount, 35);
  });

  testWidgets('hung next page times out into Retry', (tester) async {
    final never = Completer<List<MediaItem>>();
    await tester.pumpWidget(
      MaterialApp(
        home: SeeAllScreen(
          title: 'Hung',
          items: _page(0, 30),
          onTap: (_) {},
          actionTimeout: const Duration(milliseconds: 100),
          onLoadMore: (page) => never.future,
        ),
      ),
    );
    await tester.pump();
    await tester.fling(find.byType(GridView), const Offset(0, -6000), 6000);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.byKey(const ValueKey('see-all-load-more-retry')),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('failed catalogue search offers Retry and recovers', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SeeAllScreen(
          title: 'Netflix',
          items: _page(0, 2),
          onTap: (_) {},
          onSearch: (query, filters, page) async {
            calls++;
            // Typing debounce + submit both search (2 calls);
            // both fail so the honest Retry state is what shows.
            if (calls <= 2) throw StateError('catalogue down');
            return MediaItemPage(items: _page(20, 3), hasMore: false);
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
    expect(find.byKey(const ValueKey('see-all-query-retry')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('see-all-query-retry')));
    await tester.pumpAndSettle();
    expect(calls, 3);
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.childCount, 3);
  });
}
