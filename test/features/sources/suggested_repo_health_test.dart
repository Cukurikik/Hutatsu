import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/tv/tv_list_focusable.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repo_section.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

/// Fake index/manifest transport: canned (status, body) per URL,
/// recording every request and the peak concurrency per host and
/// overall, so politeness claims are measured, not asserted.
class _FakeIndexAdapter implements HttpClientAdapter {
  _FakeIndexAdapter(this.handler, {this.delay = Duration.zero});

  final ({int status, String body}) Function(Uri url) handler;
  final Duration delay;
  final List<Uri> requests = [];
  int active = 0;
  int maxActive = 0;
  final Map<String, int> _hostActive = {};
  final Map<String, int> hostMaxActive = {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    active++;
    if (active > maxActive) maxActive = active;
    final host = options.uri.host;
    final hostActive = (_hostActive[host] ?? 0) + 1;
    _hostActive[host] = hostActive;
    if (hostActive > (hostMaxActive[host] ?? 0)) {
      hostMaxActive[host] = hostActive;
    }
    try {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      final result = handler(options.uri);
      return ResponseBody.fromString(
        result.body,
        result.status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    } finally {
      active--;
      _hostActive[host] = hostActive - 1;
    }
  }

  @override
  void close({bool force = false}) {}
}

SuggestedRepo _repo(
  SuggestedRepoFormat format,
  String url, {
  String name = 'Repo',
}) => SuggestedRepo(
  name: name,
  format: format,
  kind: SuggestedRepoKind.streaming,
  url: url,
  nsfw: SuggestedRepoNsfw.unverified,
);

SuggestedRepoHealthChecker _checker(
  _FakeIndexAdapter adapter, {
  FakeClock? clock,
  Duration requestTimeout = const Duration(seconds: 10),
}) {
  final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
    ..httpClientAdapter = adapter;
  return SuggestedRepoHealthChecker(
    dio: dio,
    clock: clock ?? FakeClock(DateTime.utc(2026, 12, 13)),
    requestTimeout: requestTimeout,
  );
}

String _json(Object? value) => jsonEncode(value);

// Ronde 48: suggested-repository health checks. Lazy and explicit
// (button tap only, never on dialog open), index/manifest fetches
// only, honest healthy/broken/unknown, TTL-cached, polite per host.
void main() {
  group('status mapping', () {
    test('healthy index shapes per format', () async {
      final cases = <(SuggestedRepo, String)>[
        (
          _repo(SuggestedRepoFormat.hutatsu, 'https://a.example/index.json'),
          _json({
            'sources': [
              {'id': 's1', 'nsfw': false},
            ],
          }),
        ),
        (
          _repo(SuggestedRepoFormat.mangayomi, 'https://b.example/index.json'),
          _json([
            {'name': 'Ext', 'isNsfw': false},
          ]),
        ),
        (
          _repo(
            SuggestedRepoFormat.lnreader,
            'https://c.example/plugins.min.json',
          ),
          _json([
            {'id': 'p1'},
          ]),
        ),
        (
          _repo(SuggestedRepoFormat.stremio, 'https://d.example/manifest.json'),
          _json({
            'id': 'org.example.addon',
            'resources': ['stream'],
            'behaviorHints': {'adult': false},
          }),
        ),
      ];
      for (final (repo, body) in cases) {
        final adapter = _FakeIndexAdapter((_) => (status: 200, body: body));
        expect(
          await _checker(adapter).check(repo),
          SuggestedRepoHealth.healthy,
          reason: repo.format.name,
        );
        expect(adapter.requests, hasLength(1), reason: repo.format.name);
      }
    });

    test('404 and 403 are broken, 502 and 429 are unknown', () async {
      for (final (status, expected) in [
        (404, SuggestedRepoHealth.broken),
        (403, SuggestedRepoHealth.broken),
        (502, SuggestedRepoHealth.unknown),
        (429, SuggestedRepoHealth.unknown),
      ]) {
        final adapter = _FakeIndexAdapter(
          (_) => (status: status, body: 'nope'),
        );
        final repo = _repo(
          SuggestedRepoFormat.mangayomi,
          'https://h$status.example/index.json',
        );
        expect(await _checker(adapter).check(repo), expected,
            reason: 'HTTP $status');
      }
    });

    test('malformed JSON and wrong shape are broken, empty is unknown',
        () async {
      final cases = <(String, SuggestedRepoHealth)>[
        ('{"unterminated', SuggestedRepoHealth.broken),
        (_json({'not': 'a list'}), SuggestedRepoHealth.broken),
        (_json(const []), SuggestedRepoHealth.unknown),
      ];
      for (final (body, expected) in cases) {
        final adapter = _FakeIndexAdapter((_) => (status: 200, body: body));
        final repo = _repo(
          SuggestedRepoFormat.mangayomi,
          'https://shape.example/index.json',
        );
        expect(await _checker(adapter).check(repo), expected, reason: body);
      }
    });

    test('timeout and network failure are unknown, never broken', () async {
      final slow = _FakeIndexAdapter(
        (_) => (status: 200, body: '[]'),
        delay: const Duration(milliseconds: 300),
      );
      final repo = _repo(
        SuggestedRepoFormat.lnreader,
        'https://slow.example/plugins.min.json',
      );
      expect(
        await _checker(
          slow,
          requestTimeout: const Duration(milliseconds: 30),
        ).check(repo),
        SuggestedRepoHealth.unknown,
      );

      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = _ThrowingAdapter();
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: FakeClock(DateTime.utc(2026, 12, 13)),
      );
      expect(await checker.check(repo), SuggestedRepoHealth.unknown);
    });

    test('stremio manifest now adult or configuration-required is broken',
        () async {
      for (final hints in [
        {'adult': true},
        {'configurationRequired': true},
      ]) {
        final adapter = _FakeIndexAdapter(
          (_) => (
            status: 200,
            body: _json({
              'id': 'org.example.addon',
              'resources': ['stream'],
              'behaviorHints': hints,
            }),
          ),
        );
        final repo = _repo(
          SuggestedRepoFormat.stremio,
          'https://gate.example/manifest.json',
        );
        expect(await _checker(adapter).check(repo),
            SuggestedRepoHealth.broken,
            reason: '$hints');
      }
    });

    test('all-NSFW index no longer meets the criteria; mixed stays healthy',
        () async {
      final all = _FakeIndexAdapter(
        (_) => (
          status: 200,
          body: _json([
            {'name': 'A', 'isNsfw': true},
            {'name': 'B', 'isNsfw': true},
          ]),
        ),
      );
      final mixed = _FakeIndexAdapter(
        (_) => (
          status: 200,
          body: _json([
            {'name': 'A', 'isNsfw': true},
            {'name': 'B', 'isNsfw': false},
          ]),
        ),
      );
      final repo = _repo(
        SuggestedRepoFormat.mangayomi,
        'https://nsfw.example/index.json',
      );
      expect(await _checker(all).check(repo), SuggestedRepoHealth.broken);
      expect(await _checker(mixed).check(repo), SuggestedRepoHealth.healthy);
    });
  });

  group('cloudstream depth', () {
    SuggestedRepo cs() => _repo(
      SuggestedRepoFormat.cloudstream,
      'https://cs.example/repo.json',
    );

    test('healthy needs repo.json and a parseable first plugin list',
        () async {
      final adapter = _FakeIndexAdapter(
        (url) => url.path.endsWith('plugins.json')
            ? (
                status: 200,
                body: _json([
                  {'name': 'P', 'tvTypes': ['Movie']},
                ]),
              )
            : (
                status: 200,
                body: _json({
                  'name': 'CS',
                  'pluginLists': ['https://cs.example/plugins.json'],
                }),
              ),
      );
      expect(await _checker(adapter).check(cs()),
          SuggestedRepoHealth.healthy);
      expect(adapter.requests.map((u) => u.path),
          ['/repo.json', '/plugins.json']);
    });

    test('malformed plugin list is broken even when repo.json is fine',
        () async {
      // The ronde-46 Vietnamese trap: repo.json parses, the catalogue
      // behind it does not, so the loader would show empty.
      final adapter = _FakeIndexAdapter(
        (url) => url.path.endsWith('plugins.json')
            ? (status: 200, body: '[{"name": "unterminated')
            : (
                status: 200,
                body: _json({
                  'pluginLists': ['https://cs.example/plugins.json'],
                }),
              ),
      );
      expect(await _checker(adapter).check(cs()), SuggestedRepoHealth.broken);
    });

    test('missing pluginLists is broken, empty pluginLists is unknown',
        () async {
      for (final (body, expected) in [
        (_json({'name': 'CS'}), SuggestedRepoHealth.broken),
        (_json({'pluginLists': const []}), SuggestedRepoHealth.unknown),
      ]) {
        final adapter = _FakeIndexAdapter((_) => (status: 200, body: body));
        expect(await _checker(adapter).check(cs()), expected, reason: body);
        expect(adapter.requests, hasLength(1), reason: body);
      }
    });

    test('all-NSFW plugin list fails the criteria', () async {
      final adapter = _FakeIndexAdapter(
        (url) => url.path.endsWith('plugins.json')
            ? (
                status: 200,
                body: _json([
                  {'name': 'P', 'tvTypes': ['NSFW']},
                ]),
              )
            : (
                status: 200,
                body: _json({
                  'pluginLists': ['https://cs.example/plugins.json'],
                }),
              ),
      );
      expect(await _checker(adapter).check(cs()), SuggestedRepoHealth.broken);
    });

    test('re-verified eclipsia and Vietnamese shapes check healthy',
        () async {
      // Ronde-48 live evidence, replayed through the fake: both
      // repo.json 200 with a parseable plugin list (5 and 7 plugins,
      // none NSFW-flagged) — the entries now in the suggestion list.
      for (final name in ['Eclipsia', 'Vietnamese Extension']) {
        final repo = kSuggestedRepos.firstWhere((r) => r.name == name);
        final adapter = _FakeIndexAdapter(
          (url) => url.path.endsWith('plugins.json')
              ? (
                  status: 200,
                  body: _json([
                    {'name': 'P1', 'tvTypes': ['Movie']},
                  ]),
                )
              : (
                  status: 200,
                  body: _json({
                    'name': name,
                    'pluginLists': [
                      'https://${Uri.parse(repo.url).host}/plugins.json',
                    ],
                  }),
                ),
        );
        expect(await _checker(adapter).check(repo),
            SuggestedRepoHealth.healthy,
            reason: name);
      }
    });
  });

  group('aniyomi/mihon base index', () {
    SuggestedRepo base() => _repo(
      SuggestedRepoFormat.mihon,
      'https://base.example/repo',
    );

    test('index.min 404 falls through to a healthy index.json', () async {
      // The Suwayomi shape from ronde 45.
      final adapter = _FakeIndexAdapter(
        (url) => url.path.endsWith('index.json')
            ? (
                status: 200,
                body: _json([
                  {'name': 'Ext'},
                ]),
              )
            : (status: 404, body: 'nope'),
      );
      expect(await _checker(adapter).check(base()),
          SuggestedRepoHealth.healthy);
      expect(adapter.requests.map((u) => u.path),
          ['/repo/index.min.json', '/repo/index.json']);
    });

    test('every form 404 is broken after three fetches', () async {
      final adapter = _FakeIndexAdapter((_) => (status: 404, body: 'nope'));
      expect(await _checker(adapter).check(base()),
          SuggestedRepoHealth.broken);
      expect(adapter.requests, hasLength(3));
    });

    test('429 on the first form stops the host and stays unknown', () async {
      final adapter = _FakeIndexAdapter((_) => (status: 429, body: 'slow'));
      expect(await _checker(adapter).check(base()),
          SuggestedRepoHealth.unknown);
      // Host cooldown: index.json and index.pb are never fetched.
      expect(adapter.requests, hasLength(1));
    });
  });

  group('cache, TTL, politeness', () {
    test('fresh result is served with zero fetches until the 24h TTL',
        () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 13));
      final adapter = _FakeIndexAdapter(
        (_) => (
          status: 200,
          body: _json([
            {'name': 'Ext'},
          ]),
        ),
      );
      final checker = _checker(adapter, clock: clock);
      final repo = _repo(
        SuggestedRepoFormat.mangayomi,
        'https://ttl.example/index.json',
      );
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(1));
      clock.advance(const Duration(hours: 23, minutes: 59));
      expect(checker.peek(repo), SuggestedRepoHealth.healthy);
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(1), reason: 'still fresh');
      clock.advance(const Duration(minutes: 2));
      expect(checker.peek(repo), isNull, reason: 'TTL expired');
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(2), reason: 'rechecked');
    });

    test('unknown result retries after its shorter 1h TTL', () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 13));
      final adapter = _FakeIndexAdapter((_) => (status: 502, body: 'down'));
      final checker = _checker(adapter, clock: clock);
      final repo = _repo(
        SuggestedRepoFormat.stremio,
        'https://flaky.example/manifest.json',
      );
      expect(await checker.check(repo), SuggestedRepoHealth.unknown);
      clock.advance(const Duration(minutes: 59));
      expect(await checker.check(repo), SuggestedRepoHealth.unknown);
      expect(adapter.requests, hasLength(1), reason: 'unknown still fresh');
      clock.advance(const Duration(minutes: 2));
      expect(await checker.check(repo), SuggestedRepoHealth.unknown);
      expect(adapter.requests, hasLength(2), reason: 'retried after 1h');
    });

    test('429 cools the whole host down for other entries', () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 13));
      final adapter = _FakeIndexAdapter((_) => (status: 429, body: 'slow'));
      final checker = _checker(adapter, clock: clock);
      final first = _repo(
        SuggestedRepoFormat.mangayomi,
        'https://limited.example/a.json',
        name: 'First',
      );
      final second = _repo(
        SuggestedRepoFormat.mangayomi,
        'https://limited.example/b.json',
        name: 'Second',
      );
      expect(await checker.check(first), SuggestedRepoHealth.unknown);
      expect(await checker.check(second), SuggestedRepoHealth.unknown);
      expect(adapter.requests, hasLength(1),
          reason: 'second entry never fetched during cooldown');
      clock.advance(const Duration(hours: 1, minutes: 1));
      expect(await checker.check(second), SuggestedRepoHealth.unknown);
      expect(adapter.requests, hasLength(2),
          reason: 'host retried after cooldown');
    });

    test('concurrent checks of one entry share a single fetch', () async {
      final adapter = _FakeIndexAdapter(
        (_) => (
          status: 200,
          body: _json([
            {'name': 'Ext'},
          ]),
        ),
        delay: const Duration(milliseconds: 30),
      );
      final checker = _checker(adapter);
      final repo = _repo(
        SuggestedRepoFormat.mangayomi,
        'https://once.example/index.json',
      );
      final results = await Future.wait([
        checker.check(repo),
        checker.check(repo),
        checker.check(repo),
      ]);
      expect(results, everyElement(SuggestedRepoHealth.healthy));
      expect(adapter.requests, hasLength(1));
    });

    test('checkAll caps host concurrency and serialises per host', () async {
      final adapter = _FakeIndexAdapter(
        (_) => (
          status: 200,
          body: _json([
            {'name': 'Ext'},
          ]),
        ),
        delay: const Duration(milliseconds: 25),
      );
      final checker = _checker(adapter);
      final repos = [
        for (var i = 0; i < 6; i++)
          _repo(
            SuggestedRepoFormat.mangayomi,
            'https://host$i.example/index.json',
            name: 'Host $i',
          ),
        for (var i = 0; i < 3; i++)
          _repo(
            SuggestedRepoFormat.mangayomi,
            'https://shared.example/$i.json',
            name: 'Shared $i',
          ),
      ];
      final seen = <String, SuggestedRepoHealth>{};
      await checker.checkAll(
        repos,
        onResult: (repo, health) => seen[repo.name] = health,
      );
      expect(seen, hasLength(9));
      expect(seen.values, everyElement(SuggestedRepoHealth.healthy));
      expect(adapter.maxActive, lessThanOrEqualTo(3),
          reason: 'at most three hosts at once');
      expect(adapter.maxActive, greaterThan(1),
          reason: 'hosts do run in parallel');
      expect(adapter.hostMaxActive['shared.example'], 1,
          reason: 'one host never sees a burst');
    });
  });

  group('section widget', () {
    Widget wrap(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

    List<SuggestedRepo> threeRepos() => [
      _repo(
        SuggestedRepoFormat.mangayomi,
        'https://ok.example/index.json',
        name: 'Healthy Repo',
      ),
      _repo(
        SuggestedRepoFormat.mangayomi,
        'https://gone.example/index.json',
        name: 'Broken Repo',
      ),
      _repo(
        SuggestedRepoFormat.mangayomi,
        'https://flaky.example/index.json',
        name: 'Unknown Repo',
      ),
    ];

    _FakeIndexAdapter threeAdapter() => _FakeIndexAdapter((url) {
      return switch (url.host) {
        'ok.example' => (
          status: 200,
          body: _json([
            {'name': 'Ext'},
          ]),
        ),
        'gone.example' => (status: 404, body: 'nope'),
        _ => (status: 502, body: 'down'),
      };
    });

    testWidgets(
      'opening fetches nothing; check badges all three states, '
      'broken stays tappable',
      (tester) async {
        final adapter = threeAdapter();
        SuggestedRepo? tapped;
        await tester.pumpWidget(
          wrap(
            SuggestedRepoSection(
              repos: threeRepos(),
              onAdd: (repo) => tapped = repo,
              healthChecker: _checker(adapter),
            ),
          ),
        );
        expect(adapter.requests, isEmpty, reason: 'open fetches nothing');
        expect(find.text('Available'), findsNothing);
        expect(find.text('Unavailable'), findsNothing);
        expect(find.text('Availability unknown'), findsNothing);

        await tester.tap(find.text('Check availability'));
        await tester.pumpAndSettle();

        expect(find.text('Available'), findsOneWidget);
        expect(find.text('Unavailable'), findsOneWidget);
        expect(find.text('Availability unknown'), findsOneWidget);

        // Broken is badged, never removed or blocked: Add still works.
        await tester.tap(find.text('Broken Repo'));
        expect(tapped?.name, 'Broken Repo');
      },
    );

    testWidgets('fresh cached badges render on open with zero fetches',
        (tester) async {
      final adapter = threeAdapter();
      final checker = _checker(adapter);
      // runAsync: a bare await on the checker inside the widget
      // test's fake-async zone never completes.
      await tester.runAsync(() => checker.checkAll(threeRepos()));
      expect(adapter.requests, hasLength(3));

      await tester.pumpWidget(
        wrap(
          SuggestedRepoSection(
            repos: threeRepos(),
            onAdd: (_) {},
            healthChecker: checker,
          ),
        ),
      );
      expect(find.text('Available'), findsOneWidget);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(adapter.requests, hasLength(3),
          reason: 'reopen within TTL fetches nothing');

      await tester.tap(find.text('Check availability'));
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(3),
          reason: 're-check within TTL fetches nothing');
    });

    testWidgets(
      'TV check button is a focus stop, status joins the semantic '
      'label, tile height does not shift',
      (tester) async {
        final adapter = threeAdapter();
        await tester.pumpWidget(
          wrap(
            SuggestedRepoSection(
              repos: threeRepos(),
              isTv: true,
              onAdd: (_) {},
              healthChecker: _checker(adapter),
            ),
          ),
        );
        // Check button + three tiles.
        expect(find.byType(TvListFocusable), findsNWidgets(4));
        final heightBefore =
            tester.getSize(find.byType(SuggestedRepoSection)).height;

        await tester.tap(find.text('Check availability'));
        // Bounded pumps, not pumpAndSettle: TV focus animation
        // never settles in the host tester.
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        expect(find.text('Unavailable'), findsOneWidget);
        final labels = tester
            .widgetList<TvListFocusable>(find.byType(TvListFocusable))
            .map((w) => w.semanticLabel)
            .toList();
        expect(labels, contains('Broken Repo, Unavailable'));
        expect(labels, contains('Healthy Repo, Available'));
        expect(
          tester.getSize(find.byType(SuggestedRepoSection)).height,
          heightBefore,
          reason: 'badge row height is reserved before results land',
        );
      },
    );
  });

  group('sweep', () {
    test('health code carries no observability or error reporting', () {
      for (final path in [
        'lib/features/sources/suggested_repo_health.dart',
        'lib/features/sources/suggested_repo_section.dart',
      ]) {
        final text = File(path).readAsStringSync();
        for (final forbidden in [
          'ErrorReporting',
          'CrashReports',
          'debugPrint',
          'breadcrumb',
          'Observability',
        ]) {
          expect(text, isNot(contains(forbidden)),
              reason: '$path: $forbidden');
        }
      }
    });
  });
}

class _ThrowingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
    );
  }

  @override
  void close({bool force = false}) {}
}
