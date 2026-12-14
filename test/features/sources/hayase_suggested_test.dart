// Ronde 58: Hayase suggested indexes + health verdicts.
// Fixture indexes only — nothing real is fetched (fake Dio
// adapter), no extension code is ever requested for a
// suggestion or a health check, and the NZB index is absent
// on purpose (NZB is filtered out of v1).

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body, {this.status = 200});
  final String body;
  final int status;
  final List<Uri> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

SuggestedRepo _hayaseRepo(String url) => SuggestedRepo(
  name: 'Fixture',
  format: SuggestedRepoFormat.hayase,
  kind: SuggestedRepoKind.anime,
  url: url,
  nsfw: SuggestedRepoNsfw.unverified,
);

const _url = 'https://exten.example.test/index.json';

Map<String, dynamic> _entry(String id, String type) => {
  'manifestVersion': 2,
  'id': id,
  'name': id,
  'version': '1.0.0',
  'type': type,
  'accuracy': 'high',
  'media': 'sub',
  'languages': ['en'],
  'code': 'https://exten.example.test/code/$id.js',
};

void main() {
  group('hayase suggestion data', () {
    test('four indexes, hentai mixed, rest unverified, no nzb', () {
      final repos = suggestedReposFor(SuggestedRepoFormat.hayase);
      expect(repos, hasLength(4));
      expect(repos.map((r) => r.url), [
        'https://exten.pages.dev/index.json',
        'https://exten.pages.dev/dub/index.json',
        'https://exten.pages.dev/multi/index.json',
        'https://exten.pages.dev/hentai/index.json',
      ]);
      expect(repos.map((r) => r.nsfw), [
        SuggestedRepoNsfw.unverified,
        SuggestedRepoNsfw.unverified,
        SuggestedRepoNsfw.unverified,
        SuggestedRepoNsfw.mixed,
      ]);
      for (final repo in repos) {
        expect(repo.url, isNot(contains('/nzb/')), reason: repo.name);
        expect(repo.kind, SuggestedRepoKind.anime, reason: repo.name);
      }
    });

    test('added check: spelling variants agree, indexes distinct', () {
      final sub = suggestedReposFor(SuggestedRepoFormat.hayase).first;
      expect(
        isSuggestedRepoAdded(sub, [
          'http://EXTEN.PAGES.DEV/index.json?x=1',
        ]),
        isTrue,
      );
      expect(
        isSuggestedRepoAdded(sub, [
          'https://exten.pages.dev/dub/index.json',
        ]),
        isFalse,
      );
    });
  });

  group('hayase health verdicts', () {
    Future<({SuggestedRepoHealth health, List<Uri> requests})> verdict(
      String body, {
      int status = 200,
    }) async {
      final adapter = _FakeAdapter(body, status: status);
      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = adapter;
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: FakeClock(DateTime.utc(2026, 12, 14)),
      );
      final health = await checker.check(_hayaseRepo(_url));
      return (health: health, requests: adapter.requests);
    }

    test('one torrent entry is healthy; code never fetched', () async {
      final r = await verdict(
        jsonEncode([_entry('a', 'torrent'), _entry('n', 'nzb')]),
      );
      expect(r.health, SuggestedRepoHealth.healthy);
      expect(r.requests, hasLength(1));
      expect(r.requests.single.toString(), _url);
    });

    test('nzb-only index is broken (nothing supported)', () async {
      final r = await verdict(jsonEncode([_entry('n', 'nzb')]));
      expect(r.health, SuggestedRepoHealth.broken);
    });

    test('empty index is unknown, not healthy', () async {
      final r = await verdict('[]');
      expect(r.health, SuggestedRepoHealth.unknown);
    });

    test('non-array and http error are broken', () async {
      expect((await verdict('{"x":1}')).health, SuggestedRepoHealth.broken);
      expect(
        (await verdict('nope', status: 404)).health,
        SuggestedRepoHealth.broken,
      );
    });
  });
}
