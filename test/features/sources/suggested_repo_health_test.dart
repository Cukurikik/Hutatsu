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
  HttpClientAdapter adapter, {
  FakeClock? clock,
  Duration requestTimeout = const Duration(seconds: 10),
  int maxBodyBytes = SuggestedRepoHealthChecker.defaultMaxBodyBytes,
}) {
  final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
    ..httpClientAdapter = adapter;
  return SuggestedRepoHealthChecker(
    dio: dio,
    clock: clock ?? FakeClock(DateTime.utc(2026, 12, 13)),
    requestTimeout: requestTimeout,
    maxBodyBytes: maxBodyBytes,
  );
}

/// Scripted transport for the ronde-48 fix tests: async handler
/// (gates via [Completer]) plus response headers (redirects).
class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.handler);

  final Future<({int status, String body, Map<String, String> headers})>
  Function(Uri url)
  handler;
  final List<Uri> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    final result = await handler(options.uri);
    return ResponseBody.fromString(
      result.body,
      result.status,
      headers: {
        for (final e in result.headers.entries) e.key: [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

({int status, String body, Map<String, String> headers}) _ok(String body) =>
    (status: 200, body: body, headers: const {});

/// Bounded wait until the scripted transport has seen [count]
/// requests: Dio's pipeline takes several turns to reach the
/// adapter, so one zero-delay flush is not enough.
Future<void> _untilRequests(_ScriptedAdapter adapter, int count) async {
  for (var i = 0; i < 200 && adapter.requests.length < count; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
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

    test('404 broken, 403 blocked, 502 unknown, 429 rate-limited',
        () async {
      for (final (status, expected) in [
        (404, SuggestedRepoHealth.broken),
        (401, SuggestedRepoHealth.blocked),
        (403, SuggestedRepoHealth.blocked),
        (451, SuggestedRepoHealth.blocked),
        (502, SuggestedRepoHealth.unknown),
        (429, SuggestedRepoHealth.rateLimited),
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

    test('429 on the first form stops the host, rate-limited', () async {
      final adapter = _FakeIndexAdapter((_) => (status: 429, body: 'slow'));
      expect(await _checker(adapter).check(base()),
          SuggestedRepoHealth.rateLimited);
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
      expect(await checker.check(first), SuggestedRepoHealth.rateLimited);
      expect(await checker.check(second), SuggestedRepoHealth.rateLimited);
      expect(adapter.requests, hasLength(1),
          reason: 'second entry never fetched during cooldown');
      clock.advance(const Duration(hours: 1, minutes: 1));
      expect(await checker.check(second), SuggestedRepoHealth.rateLimited);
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

    testWidgets(
      '429 and blacklist badge distinctly; blacklist needs no fetch',
      (tester) async {
        final adapter = _FakeIndexAdapter(
          (_) => (status: 429, body: 'slow'),
        );
        await tester.pumpWidget(
          wrap(
            SuggestedRepoSection(
              repos: [
                _repo(
                  SuggestedRepoFormat.mangayomi,
                  'https://limited2.example/index.json',
                  name: 'Limited Repo',
                ),
                _repo(
                  SuggestedRepoFormat.mangayomi,
                  'https://animeindo.cloud/index.json',
                  name: 'Blacklist Repo',
                ),
              ],
              onAdd: (_) {},
              healthChecker: _checker(adapter),
            ),
          ),
        );
        // Blacklist is a standing fact: badged on open, zero fetches.
        expect(find.text('Blocked'), findsOneWidget);
        expect(find.text('Rate limited (429)'), findsNothing);
        expect(adapter.requests, isEmpty);

        await tester.tap(find.text('Check availability'));
        await tester.pumpAndSettle();

        expect(find.text('Rate limited (429)'), findsOneWidget);
        expect(find.text('Blocked'), findsOneWidget);
        expect(find.text('Unavailable'), findsNothing,
            reason: '429/blacklist are never rendered as dead');
        expect(adapter.requests, hasLength(1),
            reason: 'only the non-blacklist repo was fetched');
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


  // Ronde-48 review fixes: the four MEDIUM findings. Each test
  // here locks behaviour a reviewer probe proved was unguarded or
  // missing.
  group('url equivalence cache key', () {
    test('mihon base, index spelling, and mirror share one status',
        () async {
      final adapter = _FakeIndexAdapter(
        (url) => url.path.endsWith('index.min.json')
            ? (
                status: 200,
                body: _json([
                  {'name': 'Ext', 'nsfw': 0},
                ]),
              )
            : (status: 404, body: 'nope'),
      );
      final checker = _checker(adapter);
      final base = _repo(
        SuggestedRepoFormat.mihon,
        'https://raw.githubusercontent.com/o/r/main/repo',
      );
      expect(await checker.check(base), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(1));
      // Same repository, other spellings: cached status, no fetch.
      for (final spelling in [
        'https://raw.githubusercontent.com/o/r/main/repo/',
        'https://raw.githubusercontent.com/o/r/main/repo/index.min.json',
        'https://raw.githubusercontent.com/o/r/main/repo/index.pb',
        'https://cdn.jsdelivr.net/gh/o/r@main/repo',
        'https://github.com/o/r/raw/main/repo',
      ]) {
        final equivalent = _repo(SuggestedRepoFormat.mihon, spelling);
        expect(checker.peek(equivalent), SuggestedRepoHealth.healthy,
            reason: spelling);
        expect(await checker.check(equivalent),
            SuggestedRepoHealth.healthy,
            reason: spelling);
      }
      expect(adapter.requests, hasLength(1),
          reason: 'equivalent spellings never refetch');
    });

    test('cloudstream refs/heads and http spellings share one status',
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
                  'pluginLists': ['https://cs.example/plugins.json'],
                }),
              ),
      );
      final checker = _checker(adapter);
      final repo = _repo(
        SuggestedRepoFormat.cloudstream,
        'https://raw.githubusercontent.com/o/r/refs/heads/builds/repo.json',
      );
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(2));
      for (final spelling in [
        'https://raw.githubusercontent.com/o/r/builds/repo.json',
        'http://raw.githubusercontent.com/o/r/builds/repo.json',
        'https://raw.githubusercontent.com/O/R/builds/repo.json',
      ]) {
        final equivalent =
            _repo(SuggestedRepoFormat.cloudstream, spelling);
        expect(checker.peek(equivalent), SuggestedRepoHealth.healthy,
            reason: spelling);
        expect(await checker.check(equivalent),
            SuggestedRepoHealth.healthy,
            reason: spelling);
      }
      expect(adapter.requests, hasLength(2),
          reason: 'equivalent spellings never refetch');
    });

    test('stremio manifest and bare spellings share one status', () async {
      final adapter = _FakeIndexAdapter(
        (_) => (
          status: 200,
          body: _json({
            'id': 'org.example.addon',
            'resources': ['stream'],
          }),
        ),
      );
      final checker = _checker(adapter);
      final repo = _repo(
        SuggestedRepoFormat.stremio,
        'https://addon.example/manifest.json',
      );
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(1));
      for (final spelling in [
        'https://addon.example',
        'https://addon.example/',
        'http://addon.example/manifest.json',
      ]) {
        final equivalent = _repo(SuggestedRepoFormat.stremio, spelling);
        expect(checker.peek(equivalent), SuggestedRepoHealth.healthy,
            reason: spelling);
        expect(await checker.check(equivalent),
            SuggestedRepoHealth.healthy,
            reason: spelling);
      }
      expect(adapter.requests, hasLength(1),
          reason: 'equivalent spellings never refetch');
    });
  });

  group('index.pb path', () {
    SuggestedRepo base() => _repo(
      SuggestedRepoFormat.aniyomi,
      'https://base.example/repo',
    );

    test('healthy pb proves health when both JSON forms 404', () async {
      final adapter = _FakeIndexAdapter(
        (url) => url.path.endsWith('index.pb')
            ? (status: 200, body: 'protobuf-bytes')
            : (status: 404, body: 'nope'),
      );
      expect(await _checker(adapter).check(base()),
          SuggestedRepoHealth.healthy);
      expect(adapter.requests.map((u) => u.path), [
        '/repo/index.min.json',
        '/repo/index.json',
        '/repo/index.pb',
      ]);
    });

    test('HTML or empty pb is broken, 502 pb is unknown', () async {
      for (final (body, status, expected) in [
        ('<html>not found</html>', 200, SuggestedRepoHealth.broken),
        ('', 200, SuggestedRepoHealth.broken),
        ('down', 502, SuggestedRepoHealth.unknown),
      ]) {
        final adapter = _FakeIndexAdapter(
          (url) => url.path.endsWith('index.pb')
              ? (status: status, body: body)
              : (status: 404, body: 'nope'),
        );
        expect(await _checker(adapter).check(base()), expected,
            reason: 'pb $status "$body"');
        expect(adapter.requests, hasLength(3), reason: 'pb $status');
      }
    });
  });

  group('TTL exact boundary', () {
    test('fresh one second before the TTL, expired exactly at it',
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
      clock.advance(const Duration(hours: 24) - const Duration(seconds: 1));
      expect(checker.peek(repo), SuggestedRepoHealth.healthy,
          reason: 'one second before 24h is still fresh');
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(1));
      clock.advance(const Duration(seconds: 1));
      expect(checker.peek(repo), isNull,
          reason: 'exactly at the 24h TTL the result is expired');
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(2), reason: 'rechecked at TTL');
    });

    test('unknown TTL also expires exactly at one hour', () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 13));
      final adapter = _FakeIndexAdapter((_) => (status: 502, body: 'down'));
      final checker = _checker(adapter, clock: clock);
      final repo = _repo(
        SuggestedRepoFormat.stremio,
        'https://flaky.example/manifest.json',
      );
      expect(await checker.check(repo), SuggestedRepoHealth.unknown);
      clock.advance(const Duration(hours: 1) - const Duration(seconds: 1));
      expect(checker.peek(repo), SuggestedRepoHealth.unknown,
          reason: 'one second before 1h is still fresh');
      expect(await checker.check(repo), SuggestedRepoHealth.unknown);
      expect(adapter.requests, hasLength(1));
      clock.advance(const Duration(seconds: 1));
      expect(checker.peek(repo), isNull,
          reason: 'exactly at the 1h TTL the unknown is expired');
      expect(await checker.check(repo), SuggestedRepoHealth.unknown);
      expect(adapter.requests, hasLength(2), reason: 'retried at TTL');
    });
  });

  group('aniyomi/mihon NSFW proportion', () {
    SuggestedRepo base() => _repo(
      SuggestedRepoFormat.mihon,
      'https://base.example/repo',
    );

    test('all-NSFW index is broken in both flag spellings', () async {
      for (final entries in [
        [
          {'name': 'A', 'nsfw': 1},
          {'name': 'B', 'nsfw': 1},
        ],
        [
          {'name': 'A', 'contentWarning': 'CONTENT_WARNING_NSFW'},
          {'name': 'B', 'contentWarning': 'CONTENT_WARNING_MIXED'},
        ],
      ]) {
        final adapter = _FakeIndexAdapter(
          (url) => url.path.endsWith('index.min.json')
              ? (status: 200, body: _json(entries))
              : (status: 404, body: 'nope'),
        );
        expect(await _checker(adapter).check(base()),
            SuggestedRepoHealth.broken,
            reason: '$entries');
        // index.pb is not fetched: it carries the same entries and
        // cannot prove a mixed index over the proven all-NSFW one.
        expect(adapter.requests.map((u) => u.path),
            ['/repo/index.min.json', '/repo/index.json'],
            reason: '$entries');
      }
    });

    test('mixed index stays healthy', () async {
      final adapter = _FakeIndexAdapter(
        (_) => (
          status: 200,
          body: _json([
            {'name': 'A', 'nsfw': 1},
            {'name': 'B', 'nsfw': 0},
          ]),
        ),
      );
      expect(await _checker(adapter).check(base()),
          SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(1));
    });

    test('all-NSFW stub does not override a healthy index.json', () async {
      final adapter = _FakeIndexAdapter(
        (url) => url.path.endsWith('index.min.json')
            ? (
                status: 200,
                body: _json([
                  {'name': 'Stub', 'nsfw': 1},
                ]),
              )
            : (
                status: 200,
                body: _json([
                  {'name': 'A', 'nsfw': 0},
                ]),
              ),
      );
      expect(await _checker(adapter).check(base()),
          SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(2));
    });
  });

  group('plugin list fetch boundary', () {
    SuggestedRepo cs() => _repo(
      SuggestedRepoFormat.cloudstream,
      'https://cs.example/repo.json',
    );

    _FakeIndexAdapter pointingAt(String pluginUrl) => _FakeIndexAdapter(
      (url) => url.path.endsWith('repo.json')
          ? (
              status: 200,
              body: _json({
                'pluginLists': [pluginUrl],
              }),
            )
          : (
              status: 200,
              body: _json([
                {'name': 'P', 'tvTypes': ['Movie']},
              ]),
            ),
    );

    test('off-boundary plugin URLs are never fetched, verdict unknown',
        () async {
      // A repo pointing at http/LAN/loopback is not proven dead —
      // but the checker must not GET it either. Unknown, and the
      // only request is the curated repo.json itself.
      for (final pluginUrl in [
        'http://cs.example/plugins.json',
        'https://127.0.0.1/plugins.json',
        'https://10.0.0.5/plugins.json',
        'https://192.168.1.1/plugins.json',
        'https://172.16.0.1/plugins.json',
        'https://169.254.1.1/plugins.json',
        'https://100.64.0.1/plugins.json',
        'https://[::1]/plugins.json',
        'https://[fd00::1]/plugins.json',
        'https://[fe80::1]/plugins.json',
        'https://[::ffff:127.0.0.1]/plugins.json',
        'https://localhost/plugins.json',
        'https://printer.local/plugins.json',
        'https://user:pass@cs.example/plugins.json',
        'https://cs.example:8443/plugins.json',
        'plugins.json',
        'ftp://cs.example/plugins.json',
      ]) {
        final adapter = pointingAt(pluginUrl);
        expect(await _checker(adapter).check(cs()),
            SuggestedRepoHealth.unknown,
            reason: pluginUrl);
        expect(adapter.requests.map((u) => u.path), ['/repo.json'],
            reason: '$pluginUrl must never be fetched');
      }
    });

    test('public https plugin list at the range edge still fetches',
        () async {
      // 172.32.0.1 is just outside the private 172.16.0.0/12.
      final adapter = pointingAt('https://172.32.0.1/plugins.json');
      expect(await _checker(adapter).check(cs()),
          SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(2));
    });

    test('oversize body is abandoned as unknown, cap is 16 MiB', () async {
      expect(SuggestedRepoHealthChecker.defaultMaxBodyBytes,
          16 * 1024 * 1024);
      final big = _json([
        {'name': 'P' * 200, 'tvTypes': ['Movie']},
      ]);
      final adapter = _FakeIndexAdapter(
        (url) => url.path.endsWith('plugins.json')
            ? (status: 200, body: big)
            : (
                status: 200,
                body: _json({
                  'pluginLists': ['https://cs.example/plugins.json'],
                }),
              ),
      );
      expect(
        await _checker(adapter, maxBodyBytes: 64).check(cs()),
        SuggestedRepoHealth.unknown,
        reason: 'oversize plugin list proves nothing either way',
      );
      expect(adapter.requests, hasLength(2));
    });

    test('redirect off the boundary is refused, on it is followed',
        () async {
      for (final (location, expected, requests) in [
        ('http://127.0.0.1/plugins.json', SuggestedRepoHealth.unknown, 2),
        ('https://192.168.1.1/plugins.json',
            SuggestedRepoHealth.unknown, 2),
        ('https://cdn.example/plugins.json',
            SuggestedRepoHealth.healthy, 3),
      ]) {
        final adapter = _ScriptedAdapter((url) async {
          if (url.path.endsWith('repo.json')) {
            return _ok(_json({
              'pluginLists': ['https://cs.example/plugins.json'],
            }));
          }
          if (url.host == 'cs.example') {
            return (
              status: 302,
              body: '',
              headers: {'location': location},
            );
          }
          return _ok(_json([
            {'name': 'P', 'tvTypes': ['Movie']},
          ]));
        });
        expect(await _checker(adapter).check(cs()), expected,
            reason: location);
        expect(adapter.requests, hasLength(requests), reason: location);
        expect(
          adapter.requests.any((u) => u.host == '127.0.0.1' ||
              u.host == '192.168.1.1'),
          isFalse,
          reason: '$location must never be fetched',
        );
      }
    });

    test('redirect loop stops at the hop cap as unknown', () async {
      final adapter = _ScriptedAdapter((url) async {
        if (url.path.endsWith('repo.json')) {
          return _ok(_json({
            'pluginLists': ['https://cs.example/plugins.json'],
          }));
        }
        return (
          status: 302,
          body: '',
          headers: {'location': 'https://cs.example/plugins.json'},
        );
      });
      expect(await _checker(adapter).check(cs()),
          SuggestedRepoHealth.unknown);
      // repo.json + first plugin fetch + 3 redirect hops.
      expect(adapter.requests, hasLength(5));
    });
  });

  group('cancellation on surface close', () {
    test('cancel between entries starts no new fetch; proven result '
        'stays cached', () async {
      final gate = Completer<void>();
      final adapter = _ScriptedAdapter((url) async {
        if (url.path.endsWith('a.json')) await gate.future;
        return _ok(_json([
          {'name': 'Ext'},
        ]));
      });
      final checker = _checker(adapter);
      final repos = [
        _repo(SuggestedRepoFormat.mangayomi,
            'https://one.example/a.json', name: 'A'),
        _repo(SuggestedRepoFormat.mangayomi,
            'https://one.example/b.json', name: 'B'),
        _repo(SuggestedRepoFormat.mangayomi,
            'https://one.example/c.json', name: 'C'),
      ];
      final token = SuggestedRepoHealthCheckToken();
      final results = <String>[];
      final run = checker.checkAll(
        repos,
        token: token,
        onResult: (repo, health) => results.add(repo.name),
      );
      // Let the first (serial, same-host) fetch get in flight.
      await _untilRequests(adapter, 1);
      expect(adapter.requests, hasLength(1));
      token.cancel();
      gate.complete();
      await run;
      expect(adapter.requests, hasLength(1),
          reason: 'no fetch starts after cancellation');
      expect(results, isEmpty,
          reason: 'a closed surface receives no results');
      expect(checker.peek(repos[0]), SuggestedRepoHealth.healthy,
          reason: 'the in-flight fetch proved its result into cache');
      expect(checker.peek(repos[1]), isNull);
      expect(checker.peek(repos[2]), isNull);
    });

    test('cancel mid-entry stops the next hop and caches nothing',
        () async {
      final gate = Completer<void>();
      var gated = true;
      final adapter = _ScriptedAdapter((url) async {
        if (url.path.endsWith('repo.json')) {
          if (gated) await gate.future;
          return _ok(_json({
            'pluginLists': ['https://cs.example/plugins.json'],
          }));
        }
        return _ok(_json([
          {'name': 'P', 'tvTypes': ['Movie']},
        ]));
      });
      final checker = _checker(adapter);
      final repo = _repo(
        SuggestedRepoFormat.cloudstream,
        'https://cs.example/repo.json',
      );
      final token = SuggestedRepoHealthCheckToken();
      final run = checker.checkAll([repo], token: token);
      await _untilRequests(adapter, 1);
      expect(adapter.requests, hasLength(1));
      token.cancel();
      gate.complete();
      await run;
      expect(adapter.requests.map((u) => u.path), ['/repo.json'],
          reason: 'plugin list hop never starts after cancellation');
      expect(checker.peek(repo), isNull,
          reason: 'a cancelled entry caches no unknown');
      // And a later check is free to prove it properly.
      gated = false;
      expect(await checker.check(repo), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(3));
    });

    test('a live surface joining a cancelled check retries its own',
        () async {
      final gate = Completer<void>();
      var gated = true;
      final adapter = _ScriptedAdapter((url) async {
        if (url.path.endsWith('repo.json')) {
          if (gated) await gate.future;
          return _ok(_json({
            'pluginLists': ['https://cs.example/plugins.json'],
          }));
        }
        return _ok(_json([
          {'name': 'P', 'tvTypes': ['Movie']},
        ]));
      });
      final checker = _checker(adapter);
      final repo = _repo(
        SuggestedRepoFormat.cloudstream,
        'https://cs.example/repo.json',
      );
      final closingToken = SuggestedRepoHealthCheckToken();
      final closingResults = <SuggestedRepoHealth>[];
      final closing = checker.checkAll(
        [repo],
        token: closingToken,
        onResult: (_, health) => closingResults.add(health),
      );
      await Future<void>.delayed(Duration.zero);
      final liveResults = <SuggestedRepoHealth>[];
      final live = checker.checkAll(
        [repo],
        token: SuggestedRepoHealthCheckToken(),
        onResult: (_, health) => liveResults.add(health),
      );
      await Future<void>.delayed(Duration.zero);
      // The first surface closes mid-entry; the second must not
      // inherit its cancellation.
      closingToken.cancel();
      gated = false;
      gate.complete();
      await Future.wait([closing, live]);
      expect(closingResults, isEmpty);
      expect(liveResults, [SuggestedRepoHealth.healthy]);
      expect(adapter.requests.map((u) => u.path),
          ['/repo.json', '/repo.json', '/plugins.json'],
          reason: 'live surface re-ran the entry under its own token');
    });

    testWidgets('disposing the section stops its check run',
        (tester) async {
      final gate = Completer<void>();
      final adapter = _ScriptedAdapter((url) async {
        if (url.path.endsWith('a.json')) await gate.future;
        return _ok(_json([
          {'name': 'Ext'},
        ]));
      });
      final checker = _checker(adapter);
      final repos = [
        _repo(SuggestedRepoFormat.mangayomi,
            'https://one.example/a.json', name: 'A'),
        _repo(SuggestedRepoFormat.mangayomi,
            'https://one.example/b.json', name: 'B'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SuggestedRepoSection(
              repos: repos,
              onAdd: (_) {},
              healthChecker: checker,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Check availability'));
      for (var i = 0; i < 50 && adapter.requests.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(adapter.requests, hasLength(1),
          reason: 'same-host entries are serial; B not started');
      // Close the surface mid-check, then let A answer.
      await tester.pumpWidget(const SizedBox.shrink());
      gate.complete();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(adapter.requests, hasLength(1),
          reason: 'no fetch starts after the section is disposed');
      expect(checker.peek(repos[0]), SuggestedRepoHealth.healthy,
          reason: 'proven in-flight result may stay cached');
      expect(checker.peek(repos[1]), isNull);
    });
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
