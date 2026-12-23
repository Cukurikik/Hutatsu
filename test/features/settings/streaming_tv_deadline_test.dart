import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/streaming_service.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/settings/streaming_services_screen_tv.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// RB4 siklus 30: TV streaming-services load/open that hang or
/// throw must hit the deadline with an honest error + Retry instead
/// of spinning forever, swallowing OK, or opening an empty see-all
/// as if the browse had succeeded.
///
/// RB4 siklus 32 (jarum review31 #2+#3): see-all load-more hits
/// the same deadline, see-all detail OK ganda pushes once, and
/// the file doc no longer promises a held-OK pin that does not
/// exist.
const _svc = StreamingService(
  id: EntityNumericId(8),
  name: 'Netflix',
  logoPath: null,
  priority: 0,
);

const _item = MediaItem(
  id: EntityId('m1'),
  title: 'A Film',
  url: WebUrl('https://example.com/film'),
  type: ProviderType.anime,
  sourceId: SourceId('src'),
);

Widget _harness({
  required Future<List<StreamingService>> Function() list,
  Future<List<dynamic>> Function()? browse,
  Future<List<MediaItem>> Function(int page)? loadMore,
  Route<dynamic>? Function(RouteSettings settings)? onGenerateRoute,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  onGenerateRoute: onGenerateRoute,
  home: StreamingServicesScreenTv(
    actionTimeout: const Duration(milliseconds: 100),
    listOverride: list,
    browseOverride: browse == null
        ? null
        : () async => (await browse()).cast(),
    loadMoreOverride: loadMore,
  ),
);

void main() {
  testWidgets('list hang hits deadline: honest error + Retry, '
      'retry then lists services', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _harness(
        list: () {
          calls++;
          return calls == 1
              ? Completer<List<StreamingService>>().future
              : Future.value(const [_svc]);
        },
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('tv-service-8')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('browse throw on open: honest error, no empty see-all', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        list: () async => const [_svc],
        browse: () async => throw StateError('metadata down'),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tv-service-8')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-service-8')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('busy guard: repeat OK while browse hangs runs it once', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _harness(
        list: () async => const [_svc],
        browse: () {
          calls++;
          return Completer<List<dynamic>>().future;
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tv-service-8')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tv-service-8')));
    await tester.pump();
    expect(calls, 1);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
  });

  testWidgets('see-all load-more hang hits deadline instead of '
      'spinning forever', (tester) async {
    SeeAllTvRouteArgs? captured;
    await tester.pumpWidget(
      _harness(
        list: () async => const [_svc],
        browse: () async => const [_item],
        loadMore: (_) => Completer<List<MediaItem>>().future,
        onGenerateRoute: (settings) {
          if (settings.arguments is SeeAllTvRouteArgs) {
            captured = settings.arguments as SeeAllTvRouteArgs;
          }
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('See all page')),
          );
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tv-service-8')));
    await tester.pump();
    await tester.pump();
    expect(captured, isNotNull);
    final next = captured!.onLoadMore!(2);
    final expectation = expectLater(next, throwsA(isA<TimeoutException>()));
    await tester.pump(const Duration(milliseconds: 150));
    await expectation;
    expect(tester.takeException(), isNull);
  });

  testWidgets('see-all detail busy guard: repeat OK pushes detail once', (
    tester,
  ) async {
    SeeAllTvRouteArgs? captured;
    var detailPushes = 0;
    await tester.pumpWidget(
      _harness(
        list: () async => const [_svc],
        browse: () async => const [_item],
        onGenerateRoute: (settings) {
          if (settings.arguments is SeeAllTvRouteArgs) {
            captured = settings.arguments as SeeAllTvRouteArgs;
          } else {
            detailPushes++;
          }
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('Pushed page')),
          );
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tv-service-8')));
    await tester.pump();
    await tester.pump();
    expect(captured, isNotNull);
    captured!.onTap(_item);
    captured!.onTap(_item);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(detailPushes, 1);
    expect(tester.takeException(), isNull);
  });
}
