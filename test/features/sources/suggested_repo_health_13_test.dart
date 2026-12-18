import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

/// Health 1.3 core tests in their own file: the full health test
/// file also pulls the section widget and every localisation, and
/// its compiler OOMs on the 2 GiB Daytona2 box — this file imports
/// only the checker, the smallest graph that still covers
/// the 429/blacklist logic; even that OOMs the compiler on
/// Daytona2, so it runs at merge on a >=8 GiB machine.
/// The widget badge test stays in suggested_repo_health_test.dart.
class _FakeIndexAdapter implements HttpClientAdapter {
  _FakeIndexAdapter(this.handler);
  final ({int status, String body}) Function(Uri url) handler;
  final List<Uri> requests = [];
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options.uri);
    final result = handler(options.uri);
    return ResponseBody.fromString(result.body, result.status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }
  @override
  void close({bool force = false}) {}
}

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.handler);
  final Future<({int status, String body, Map<String, String> headers})>
      Function(Uri url) handler;
  final List<Uri> requests = [];
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options.uri);
    final result = await handler(options.uri);
    return ResponseBody.fromString(result.body, result.status, headers: {
      for (final e in result.headers.entries) e.key: [e.value],
    });
  }
  @override
  void close({bool force = false}) {}
}

SuggestedRepo _repo(SuggestedRepoFormat format, String url,
        {String name = 'Repo'}) =>
    SuggestedRepo(
      name: name,
      format: format,
      kind: SuggestedRepoKind.streaming,
      url: url,
      nsfw: SuggestedRepoNsfw.unverified,
    );

SuggestedRepoHealthChecker _checker(HttpClientAdapter adapter,
    {FakeClock? clock}) {
  final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
    ..httpClientAdapter = adapter;
  return SuggestedRepoHealthChecker(
    dio: dio,
    clock: clock ?? FakeClock(DateTime.utc(2026, 12, 13)),
  );
}

String _json(Object? value) => jsonEncode(value);

void main() {
  group('health 1.3: blacklist, 429 Retry-After, blocked', () {
    test('blacklist hosts report blocked with zero fetches', () async {
      final adapter = _FakeIndexAdapter(
        (_) => (status: 200, body: '[{"name":"Ext"}]'),
      );
      final checker = _checker(adapter);
      for (final url in [
        'https://animeindo.cloud/index.json',
        'https://www.animeindo.cloud/index.json',
        'https://animeindo.cloud./index.json',
        'http://myanimeku.com/index.json',
        'https://cdn.myanimeku.com/index.json',
      ]) {
        final repo = _repo(SuggestedRepoFormat.mangayomi, url);
        expect(checker.peek(repo), SuggestedRepoHealth.blocked, reason: url);
        expect(await checker.check(repo), SuggestedRepoHealth.blocked,
            reason: url);
      }
      expect(adapter.requests, isEmpty,
          reason: 'blacklisted host is never fetched');
      // A lookalike host is not blacklisted.
      final ok = _repo(
        SuggestedRepoFormat.mangayomi,
        'https://bukanmyanimeku.com/index.json',
      );
      expect(checker.peek(ok), isNull);
      expect(await checker.check(ok), SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(1));
    });

    test('redirect and plugin-list onto blacklist are blocked, unfetched',
        () async {
      final redirect = _ScriptedAdapter(
        (_) async => (
          status: 302,
          body: '',
          headers: {'location': 'https://animeindo.cloud/index.json'},
        ),
      );
      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = redirect;
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: FakeClock(DateTime.utc(2026, 12, 13)),
      );
      expect(
        await checker.check(
          _repo(
            SuggestedRepoFormat.mangayomi,
            'https://redir.example/index.json',
          ),
        ),
        SuggestedRepoHealth.blocked,
      );
      expect(redirect.requests, hasLength(1),
          reason: 'only the first hop was fetched');

      final cs = _FakeIndexAdapter(
        (_) => (
          status: 200,
          body: _json({
            'pluginLists': ['https://myanimeku.com/plugins.json'],
          }),
        ),
      );
      expect(
        await _checker(cs).check(
          _repo(
            SuggestedRepoFormat.cloudstream,
            'https://cs.example/repo.json',
          ),
        ),
        SuggestedRepoHealth.blocked,
      );
      expect(cs.requests, hasLength(1),
          reason: 'plugin list on blacklist never fetched');
    });

    test('Retry-After seconds extends cooldown and retryAtFor reports it',
        () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 13, 0));
      final adapter = _ScriptedAdapter(
        (_) async => (
          status: 429,
          body: 'slow',
          headers: {'retry-after': '21600'},
        ),
      );
      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = adapter;
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: clock,
      );
      final repo = _repo(
        SuggestedRepoFormat.mangayomi,
        'https://retry.example/a.json',
      );
      final other = _repo(
        SuggestedRepoFormat.mangayomi,
        'https://retry.example/b.json',
        name: 'Other',
      );
      expect(await checker.check(repo), SuggestedRepoHealth.rateLimited);
      expect(checker.retryAtFor(repo), DateTime.utc(2026, 12, 13, 6));
      clock.advance(const Duration(hours: 2));
      expect(await checker.check(other), SuggestedRepoHealth.rateLimited);
      expect(adapter.requests, hasLength(1),
          reason: 'Retry-After 6h honoured past the 1h floor');
      clock.advance(const Duration(hours: 4, minutes: 1));
      expect(checker.retryAtFor(repo), isNull);
      expect(await checker.check(other), SuggestedRepoHealth.rateLimited);
      expect(adapter.requests, hasLength(2), reason: 'retried after 6h');
    });

    test('Retry-After HTTP-date honoured; short/malformed keeps 1h floor',
        () async {
      Future<DateTime?> retryAt(String header) async {
        final clock = FakeClock(DateTime.utc(2026, 12, 13, 0));
        final adapter = _ScriptedAdapter(
          (_) async => (
            status: 429,
            body: '',
            headers: {'retry-after': header},
          ),
        );
        final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
          ..httpClientAdapter = adapter;
        final checker = SuggestedRepoHealthChecker(dio: dio, clock: clock);
        final repo = _repo(
          SuggestedRepoFormat.mangayomi,
          'https://date.example/a.json',
        );
        expect(await checker.check(repo), SuggestedRepoHealth.rateLimited);
        return checker.retryAtFor(repo);
      }

      // 2026-12-13 is a Sunday; weekday name is not cross-checked.
      expect(await retryAt('Sun, 13 Dec 2026 03:00:00 GMT'),
          DateTime.utc(2026, 12, 13, 3));
      expect(await retryAt('60'), DateTime.utc(2026, 12, 13, 1),
          reason: 'shorter than floor never shortens politeness');
      expect(await retryAt('soon'), DateTime.utc(2026, 12, 13, 1));
      expect(await retryAt('-5'), DateTime.utc(2026, 12, 13, 1));
      expect(await retryAt('Sun, 13 Dec 2026 00:00:00 GMT'),
          DateTime.utc(2026, 12, 13, 1),
          reason: 'past date keeps the floor');
      expect(await retryAt('2592000'), DateTime.utc(2026, 12, 20),
          reason: '30 days capped at 7 days');
      expect(await retryAt('999999999999999'), DateTime.utc(2026, 12, 20),
          reason: 'absurd delta-seconds capped, never wraps negative');
    });

    test('base index: 403 on every form is blocked, 429 wins over 403',
        () async {
      SuggestedRepo base() => _repo(
        SuggestedRepoFormat.aniyomi,
        'https://base2.example/repo',
      );
      final blocked = _FakeIndexAdapter((_) => (status: 403, body: 'no'));
      expect(await _checker(blocked).check(base()),
          SuggestedRepoHealth.blocked);
      final mixed = _FakeIndexAdapter(
        (url) => url.path.endsWith('index.min.json')
            ? (status: 403, body: 'no')
            : (status: 429, body: 'slow'),
      );
      expect(await _checker(mixed).check(base()),
          SuggestedRepoHealth.rateLimited);
      // A healthy later form still wins over an earlier 403.
      final healed = _FakeIndexAdapter(
        (url) => url.path.endsWith('index.min.json')
            ? (status: 403, body: 'no')
            : (status: 200, body: '[{"name":"Ext"}]'),
      );
      expect(await _checker(healed).check(base()),
          SuggestedRepoHealth.healthy);
    });
  });

}
