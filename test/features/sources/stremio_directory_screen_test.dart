import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/tv/tv_list_focusable.dart';
import 'package:hutatsu/features/sources/stremio_directory_screen.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';

// Ronde 50 widget surface: opening, searching, filtering, and
// scrolling the directory fetch and install nothing; the only
// network action is one entry's Check button. One tap installs
// through the manual path exactly; placeholder entries confirm
// first; adult entries follow the 18+ toggle; Added is inert and
// not a TV focus stop.
String _fixtureJson() => jsonEncode([
  {'name': 'Alpha Stream', 'url': 'https://alpha.example/manifest.json'},
  {
    'name': 'Adultone',
    'url': 'https://adult.example/manifest.json',
    'signals': ['adult-name'],
  },
  {
    'name': 'Torrentio Clone',
    'url': 'https://tor.example/manifest.json',
    'signals': ['torrent-name'],
  },
  {
    'name': 'Placehold',
    'url': 'https://place.example/%7B%7D/manifest.json',
    'signals': ['placeholder-config'],
  },
  {
    'name': 'Gamma Subtitles',
    'url': 'https://gamma.example/manifest.json',
    'signals': ['subtitle-name'],
  },
]);

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ({int status, String body}) Function(Uri url) handler;
  final List<Uri> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    final result = handler(options.uri);
    return ResponseBody.fromString(
      result.body,
      result.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late List<String> installs;
  late Set<String> addedUrls;
  late _FakeAdapter adapter;
  late SuggestedRepoHealthChecker checker;

  setUp(() {
    installs = [];
    addedUrls = {};
    adapter = _FakeAdapter(
      (url) => (
        status: 200,
        body: jsonEncode({
          'id': 'org.example.addon',
          'resources': ['stream'],
          'behaviorHints': <String, Object?>{},
        }),
      ),
    );
    final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
      ..httpClientAdapter = adapter;
    checker = SuggestedRepoHealthChecker(
      dio: dio,
      clock: FakeClock(DateTime.utc(2026, 12, 13)),
    );
  });

  Widget app({
    bool isTv = false,
    bool nsfw = false,
    Future<String> Function()? load,
  }) => MaterialApp(
    home: StremioDirectoryScreen(
      isTv: isTv,
      nsfwEnabledOverride: nsfw,
      loadDirectory: load ?? () async => _fixtureJson(),
      healthChecker: checker,
      isAdded: (entry) => addedUrls.contains(entry.url),
      onInstall: (url) async {
        installs.add(url);
        addedUrls.add(url);
      },
    ),
  );

  Future<void> pumpPhone(
    WidgetTester tester, {
    bool nsfw = false,
    Future<String> Function()? load,
    Size size = const Size(900, 1600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(nsfw: nsfw, load: load));
    await tester.pumpAndSettle();
  }

  testWidgets('opening, searching, filtering fetch and install nothing',
      (tester) async {
    await pumpPhone(tester);
    expect(find.text('Alpha Stream'), findsOneWidget);
    expect(find.text('Adultone'), findsNothing);
    expect(find.text('4 addons'), findsOneWidget);
    expect(find.textContaining('suspected'), findsWidgets);
    expect(installs, isEmpty);
    expect(adapter.requests, isEmpty);
    await tester.enterText(find.byType(TextField), 'adultone');
    await tester.pumpAndSettle();
    expect(find.text('Adultone'), findsNothing);
    expect(
      find.text('No addons match your search or filter.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'gamma');
    await tester.pumpAndSettle();
    expect(find.text('Gamma Subtitles'), findsOneWidget);
    expect(find.text('Alpha Stream'), findsNothing);
    expect(adapter.requests, isEmpty);
    expect(installs, isEmpty);
  });

  testWidgets('toggle on shows adult badged, flip re-gates instantly',
      (tester) async {
    await pumpPhone(tester, nsfw: true);
    expect(find.text('Adultone'), findsOneWidget);
    expect(find.text('18+ (suspected)'), findsWidgets);
    expect(find.text('5 addons'), findsOneWidget);
    await tester.pumpWidget(app(nsfw: false));
    await tester.pumpAndSettle();
    expect(find.text('Adultone'), findsNothing);
    expect(find.text('4 addons'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('one tap installs exactly once, tile flips Added inert',
      (tester) async {
    await pumpPhone(tester);
    await tester.tap(find.text('Alpha Stream'));
    await tester.pumpAndSettle();
    expect(installs, ['https://alpha.example/manifest.json']);
    expect(find.text('Added'), findsOneWidget);
    await tester.tap(find.text('Alpha Stream'));
    await tester.pumpAndSettle();
    expect(installs, hasLength(1));
    expect(adapter.requests, isEmpty);
  });

  testWidgets('placeholder confirms before install, cancel installs '
      'nothing', (tester) async {
    await pumpPhone(tester);
    await tester.tap(find.text('Placehold'));
    await tester.pumpAndSettle();
    expect(find.text('Placeholder configuration'), findsOneWidget);
    expect(installs, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(installs, isEmpty);
    await tester.tap(find.text('Placehold'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Install anyway'));
    await tester.pumpAndSettle();
    expect(installs, ['https://place.example/%7B%7D/manifest.json']);
  });

  testWidgets('check button fetches one manifest, badges proven adult '
      'away while toggle is off', (tester) async {
    adapter = _FakeAdapter(
      (url) => (
        status: 200,
        body: jsonEncode({
          'id': 'org.example.alpha',
          'resources': ['stream'],
          'behaviorHints': {'adult': true},
        }),
      ),
    );
    final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
      ..httpClientAdapter = adapter;
    checker = SuggestedRepoHealthChecker(
      dio: dio,
      clock: FakeClock(DateTime.utc(2026, 12, 13)),
    );
    await pumpPhone(tester);
    expect(adapter.requests, isEmpty);
    final checkButtons = find.text('Check');
    await tester.tap(checkButtons.first);
    await tester.pumpAndSettle();
    expect(adapter.requests, hasLength(1));
    // The manifest proved adult: with the toggle off the entry is
    // gone immediately, no extra fetch.
    expect(find.text('Alpha Stream'), findsNothing);
    expect(installs, isEmpty);
  });

  testWidgets('broken health still installs through the manual path',
      (tester) async {
    adapter = _FakeAdapter((url) => (status: 404, body: ''));
    final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
      ..httpClientAdapter = adapter;
    checker = SuggestedRepoHealthChecker(
      dio: dio,
      clock: FakeClock(DateTime.utc(2026, 12, 13)),
    );
    await pumpPhone(tester);
    await tester.tap(find.text('Check').first);
    await tester.pumpAndSettle();
    expect(find.text('Unavailable'), findsOneWidget);
    await tester.tap(find.text('Alpha Stream'));
    await tester.pumpAndSettle();
    expect(installs, ['https://alpha.example/manifest.json']);
  });

  testWidgets('damaged asset shows load failure, no crash', (tester) async {
    await pumpPhone(tester, load: () async => throw StateError('missing'));
    expect(
      find.textContaining('could not be loaded'),
      findsOneWidget,
    );
    expect(installs, isEmpty);
  });

  testWidgets('narrow phone with badges does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: app(nsfw: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Torrentio Clone'), findsOneWidget);
  });

  testWidgets('long directory builds only visible tiles', (tester) async {
    final many = jsonEncode([
      for (var i = 0; i < 557; i++)
        {
          'name': 'Addon $i',
          'url': 'https://host$i.example/manifest.json',
        },
    ]);
    await pumpPhone(tester, load: () async => many);
    expect(find.text('557 addons'), findsOneWidget);
    final tiles = find.byType(InkWell).evaluate().length;
    expect(tiles, lessThan(40));
    expect(adapter.requests, isEmpty);
  });

  testWidgets('TV: tiles and check are focus stops, Added is not, '
      'Select installs once', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addedUrls.add('https://gamma.example/manifest.json');
    await tester.pumpWidget(app(isTv: true, nsfw: true));
    await tester.pumpAndSettle();
    expect(find.text('Adultone'), findsOneWidget);
    // 4 installable tiles + 5 check buttons are focus stops; the
    // Added tile is not one.
    expect(find.byType(TvListFocusable), findsNWidgets(9));
    await tester.tap(find.text('Alpha Stream'));
    await tester.pumpAndSettle();
    expect(installs, ['https://alpha.example/manifest.json']);
    expect(adapter.requests, isEmpty);
  });
}
