import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/search/algolia_catalog_search.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/algolia_catalog_section.dart';

class _FakeSearch extends AlgoliaCatalogSearch {
  _FakeSearch(this.handler, {this.configured = true})
    : super(Dio(), gate: () => true);

  Future<AlgoliaSearchResult> Function(String query) handler;
  final bool configured;
  int calls = 0;

  @override
  bool get isConfigured => configured;

  @override
  Future<AlgoliaSearchResult> search(
    String query, {
    int limit = 20,
    CancelToken? cancelToken,
  }) {
    calls++;
    return handler(query);
  }
}

MediaItem _item(String title) => MediaItem(
  id: EntityId('id-$title'),
  title: title,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: SourceId('catalog-source'),
);

Widget _host(
  _FakeSearch search, {
  String query = 'frieren',
  void Function(MediaItem item)? onOpen,
}) => MaterialApp(
  home: Scaffold(
    body: AlgoliaCatalogSection(
      query: query,
      search: search,
      tagsFor: (_) => const [],
      openDetail: onOpen ?? (_) {},
      showInfo: (_) {},
    ),
  ),
);

void main() {
  // RevealItem (inside the poster row) reads AppMode from DI.
  setUp(() => sl.registerSingleton<AppMode>(const AppMode(isTv: false)));
  tearDown(() => sl.unregister<AppMode>());
  testWidgets('unconfigured renders nothing and never calls the seam', (
    tester,
  ) async {
    final search = _FakeSearch(
      (_) async => const AlgoliaSearchResult(AlgoliaSearchStatus.ok),
      configured: false,
    );
    await tester.pumpWidget(_host(search));
    await tester.pump();
    expect(search.calls, 0);
    expect(find.text('Global catalog'), findsNothing);
    expect(find.byType(SizedBox), findsWidgets);
  });

  testWidgets('ok results render the group and tap opens the item', (
    tester,
  ) async {
    MediaItem? opened;
    final search = _FakeSearch(
      (_) async => AlgoliaSearchResult(AlgoliaSearchStatus.ok, [
        _item('Frieren'),
        _item('Frieren Season 2'),
      ]),
    );
    await tester.pumpWidget(_host(search, onOpen: (item) => opened = item));
    await tester.pumpAndSettle();
    expect(find.text('Global catalog'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Frieren'), findsOneWidget);
    await tester.tap(find.text('Frieren'));
    expect(opened?.title, 'Frieren');
  });

  testWidgets('gated and empty results stay hidden', (tester) async {
    for (final status in [
      AlgoliaSearchStatus.gated,
      AlgoliaSearchStatus.notConfigured,
      AlgoliaSearchStatus.ok,
    ]) {
      final search = _FakeSearch((_) async => AlgoliaSearchResult(status));
      await tester.pumpWidget(_host(search));
      await tester.pumpAndSettle();
      expect(find.text('Global catalog'), findsNothing, reason: '$status');
    }
  });

  testWidgets('failed lookup is honest and retry can recover', (
    tester,
  ) async {
    var attempt = 0;
    final search = _FakeSearch((_) async {
      attempt++;
      return attempt == 1
          ? const AlgoliaSearchResult(AlgoliaSearchStatus.failed)
          : AlgoliaSearchResult(AlgoliaSearchStatus.ok, [_item('Frieren')]);
    });
    await tester.pumpWidget(_host(search));
    await tester.pumpAndSettle();
    expect(find.text('Global catalog'), findsOneWidget);
    expect(
      find.text('The global catalog could not be reached.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(search.calls, 2);
    expect(find.text('Frieren'), findsOneWidget);
  });

  testWidgets('a newer query wins over a stale in-flight lookup', (
    tester,
  ) async {
    final stale = Completer<AlgoliaSearchResult>();
    final search = _FakeSearch(
      (query) => query == 'old'
          ? stale.future
          : Future.value(
              AlgoliaSearchResult(AlgoliaSearchStatus.ok, [_item('New Hit')]),
            ),
    );
    await tester.pumpWidget(_host(search, query: 'old'));
    await tester.pump();
    await tester.pumpWidget(_host(search, query: 'new'));
    await tester.pumpAndSettle();
    expect(find.text('New Hit'), findsOneWidget);
    stale.complete(
      AlgoliaSearchResult(AlgoliaSearchStatus.ok, [_item('Old Hit')]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Old Hit'), findsNothing);
    expect(find.text('New Hit'), findsOneWidget);
  });

  testWidgets('too-short query never calls the seam', (tester) async {
    final search = _FakeSearch(
      (_) async => const AlgoliaSearchResult(AlgoliaSearchStatus.ok),
    );
    await tester.pumpWidget(_host(search, query: ' f '));
    await tester.pump();
    expect(search.calls, 0);
    expect(find.text('Global catalog'), findsNothing);
  });
}
