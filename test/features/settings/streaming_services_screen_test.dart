import 'dart:io';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/metadata/streaming_providers.dart';
import 'package:hutatsu/core/metadata/streaming_service.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/streaming_prefs.dart';
import 'package:hutatsu/features/settings/streaming_services_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// A 1x1 transparent GIF. `Image.network` in a widget test otherwise hits the
/// real HttpClient, which never completes under the test binding and hangs
/// `pumpAndSettle` for the whole file.
final _pixel = Uint8List.fromList([
  0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00, 0x80, 0x00,
  0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0x21, 0xF9, 0x04, 0x01, 0x00,
  0x00, 0x00, 0x00, 0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00,
  0x00, 0x02, 0x02, 0x44, 0x01, 0x00, 0x3B,
]);

class _StubImageHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? _) => _StubClient();
}

class _StubClient implements HttpClient {
  @override
  bool autoUncompress = true;
  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _StubRequest(url);

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _StubRequest implements HttpClientRequest {
  _StubRequest(this.uri);
  @override
  final Uri uri;
  @override
  final HttpHeaders headers = _StubHeaders();

  @override
  Future<HttpClientResponse> close() async => _StubResponse();

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _StubHeaders implements HttpHeaders {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _StubResponse implements HttpClientResponse {
  @override
  int get statusCode => 200;
  @override
  int get contentLength => _pixel.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(_pixel).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, dynamic> _providers() => {
  'results': [
    {
      'provider_id': 8,
      'provider_name': 'Netflix',
      'logo_path': '/n.png',
      'display_priority': 0,
    },
    {
      'provider_id': 283,
      'provider_name': 'Crunchyroll',
      'logo_path': '/c.png',
      'display_priority': 5,
    },
  ],
};

Widget harness() => const MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: StreamingServicesScreen(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    HttpOverrides.global = _StubImageHttpOverrides();
    dir = await Directory.systemTemp.createTemp('streaming_screen');
    Hive.init(dir.path);
    await StreamingPrefs.init();
    StreamingPrefs.deviceRegion = () => 'IN';
    sl.registerSingleton<StreamingProvidersService>(
      StreamingProvidersService((path, params) async => _providers()),
    );
  });

  tearDown(() async {
    HttpOverrides.global = null;
    StreamingPrefs.resetDeviceRegionForTest();
    await sl.reset();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets('lists the services for the region', (t) async {
    await t.pumpWidget(harness());
    await t.pumpAndSettle();
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Crunchyroll'), findsOneWidget);
  });

  testWidgets('says plainly that this is browsing, not streaming', (t) async {
    await t.pumpWidget(harness());
    await t.pumpAndSettle();
    expect(
      find.textContaining('play through your own sources'),
      findsOneWidget,
    );
  });

  testWidgets('an empty provider list shows the empty state, not a blank page',
      (t) async {
    await sl.reset();
    sl.registerSingleton<StreamingProvidersService>(
      StreamingProvidersService(
        (path, params) async => {'results': <dynamic>[]},
      ),
    );
    await t.pumpWidget(harness());
    await t.pumpAndSettle();
    expect(find.textContaining('No services listed'), findsOneWidget);
  });

  // The provider list is cached per region. Changing the region without
  // clearing it would show the old country's services under the new name.
  test('clearCache drops the cached list so a new region refetches', () async {
    var hits = 0;
    final svc = StreamingProvidersService((path, params) async {
      hits++;
      return _providers();
    });
    await svc.list('IN');
    await svc.list('IN');
    expect(hits, 2);
    svc.clearCache();
    await svc.list('IN');
    expect(hits, 4);
  });

  testWidgets('the grid asks for the stored region, not the device one',
      (t) async {
    await t.runAsync(() => StreamingPrefs.setRegion('GB'));
    final asked = <String>[];
    await sl.reset();
    sl.registerSingleton<StreamingProvidersService>(
      StreamingProvidersService((path, params) async {
        asked.add('${params['watch_region']}');
        return _providers();
      }),
    );
    await t.pumpWidget(harness());
    await t.pumpAndSettle();
    expect(asked, everyElement('GB'));
  });

  // RB4 siklus 33 (jarum review32 #3): phone twin of the TV
  // deadline/busy/honest-error guards (siklus 30+32).
  const svc = StreamingService(
    id: EntityNumericId(8),
    name: 'Netflix',
    logoPath: null,
    priority: 0,
  );
  const film = MediaItem(
    id: EntityId('m1'),
    title: 'A Film',
    url: WebUrl('https://example.com/film'),
    type: ProviderType.anime,
    sourceId: SourceId('src'),
  );

  Widget deadlineHarness({
    required Future<List<StreamingService>> Function() list,
    Future<List<MediaItem>> Function()? browse,
    Future<List<MediaItem>> Function(int page)? loadMore,
    Route<dynamic>? Function(RouteSettings settings)? onGenerateRoute,
  }) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    onGenerateRoute: onGenerateRoute,
    home: StreamingServicesScreen(
      actionTimeout: const Duration(milliseconds: 100),
      listOverride: list,
      browseOverride: browse,
      loadMoreOverride: loadMore,
    ),
  );

  testWidgets('list throw: honest error + Retry, retry lists services', (
    t,
  ) async {
    var calls = 0;
    await t.pumpWidget(
      deadlineHarness(
        list: () async {
          calls++;
          if (calls == 1) throw StateError('metadata down');
          return const [svc];
        },
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await t.pump();
    await t.pump();
    expect(find.byKey(const ValueKey('service-8')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('browse throw on open: honest error, no empty see-all', (
    t,
  ) async {
    await t.pumpWidget(
      deadlineHarness(
        list: () async => const [svc],
        browse: () async => throw StateError('metadata down'),
      ),
    );
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const ValueKey('service-8')));
    await t.pump();
    await t.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.byKey(const ValueKey('service-8')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('busy guard + deadline: repeat tap while browse hangs '
      'runs it once, then honest error', (t) async {
    var calls = 0;
    await t.pumpWidget(
      deadlineHarness(
        list: () async => const [svc],
        browse: () {
          calls++;
          return Completer<List<MediaItem>>().future;
        },
      ),
    );
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const ValueKey('service-8')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('service-8')));
    await t.pump();
    expect(calls, 1);
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('see-all load-more hang hits deadline; detail tap '
      'ganda pushes once', (t) async {
    SeeAllRouteArgs? captured;
    var detailPushes = 0;
    await t.pumpWidget(
      deadlineHarness(
        list: () async => const [svc],
        browse: () async => const [film],
        loadMore: (_) => Completer<List<MediaItem>>().future,
        onGenerateRoute: (settings) {
          if (settings.arguments is SeeAllRouteArgs) {
            captured = settings.arguments as SeeAllRouteArgs;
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
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const ValueKey('service-8')));
    await t.pump();
    await t.pump();
    expect(captured, isNotNull);
    final next = captured!.onLoadMore!(2);
    final expectation = expectLater(next, throwsA(isA<TimeoutException>()));
    await t.pump(const Duration(milliseconds: 150));
    await expectation;
    captured!.onTap(film);
    captured!.onTap(film);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(detailPushes, 1);
    expect(t.takeException(), isNull);
  });

  // RB4 siklus 34 (jarum review33 #4): the deadline does not
  // cancel the fetch underneath (no CancelToken in the browseMore
  // chain), so pin the safe boundary instead: a late completion
  // after timeout+retry is discarded — exactly one see-all push.
  testWidgets('late browse completion after deadline is discarded, '
      'retry pushes once', (t) async {
    final late = Completer<List<MediaItem>>();
    var calls = 0;
    var pushes = 0;
    await t.pumpWidget(
      deadlineHarness(
        list: () async => const [svc],
        browse: () {
          calls++;
          return calls == 1 ? late.future : Future.value(const [film]);
        },
        onGenerateRoute: (settings) {
          pushes++;
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('Pushed page')),
          );
        },
      ),
    );
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const ValueKey('service-8')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(pushes, 0);

    // Retry while the first fetch is still running underneath.
    await t.tap(find.byKey(const ValueKey('service-8')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(calls, 2);
    expect(pushes, 1);
    expect(find.text('Pushed page'), findsOneWidget);

    // The stale fetch finally lands: discarded, no second push.
    late.complete(const [film]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(pushes, 1);
    expect(find.text('Pushed page'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  // RB4 siklus 34 (jarum review33 #4): a late ERROR after the
  // deadline is likewise discarded — no unhandled error, and the
  // screen stays retryable.
  testWidgets('late browse error after deadline is discarded', (t) async {
    final late = Completer<List<MediaItem>>();
    var calls = 0;
    await t.pumpWidget(
      deadlineHarness(
        list: () async => const [svc],
        browse: () {
          calls++;
          return calls == 1 ? late.future : Future.value(const [film]);
        },
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const Scaffold(body: Text('Pushed page')),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const ValueKey('service-8')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    expect(find.text('Something went wrong'), findsOneWidget);

    late.completeError(StateError('late metadata failure'));
    await t.pump();
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('service-8')), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('service-8')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(calls, 2);
    expect(find.text('Pushed page'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
