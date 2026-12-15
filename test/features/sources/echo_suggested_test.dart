// Ronde 59: Echo suggested index + health verdicts. Fixture
// indexes only — nothing real is fetched (fake Dio adapter)
// and no extension APK is ever requested for a suggestion or
// a health check.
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

SuggestedRepo _echoRepo(String url) => SuggestedRepo(
  name: 'Fixture',
  format: SuggestedRepoFormat.echo,
  kind: SuggestedRepoKind.music,
  url: url,
  nsfw: SuggestedRepoNsfw.unverified,
);

const _url =
    'https://raw.githubusercontent.com/fixture/echo-extensions/main/echo_extensions.json';

Map<String, dynamic> _entry(String id, String type) => {
  'id': id,
  'type': type,
  'name': id,
  'updateUrl': 'https://api.github.com/repos/fixture/echo-$id/releases',
};

void main() {
  group('echo suggestion data', () {
    test('one all-in-one index, unverified, music kind', () {
      final repos = suggestedReposFor(SuggestedRepoFormat.echo);
      expect(repos, hasLength(1));
      expect(
        repos.single.url,
        'https://raw.githubusercontent.com/itsmechinmoy/echo-extensions/main/echo_extensions.json',
      );
      expect(repos.single.nsfw, SuggestedRepoNsfw.unverified);
      expect(repos.single.kind, SuggestedRepoKind.music);
    });

    test('added check: spelling variants agree, indexes distinct', () {
      final repo = suggestedReposFor(SuggestedRepoFormat.echo).single;
      expect(
        isSuggestedRepoAdded(repo, [
          'http://RAW.GITHUBUSERCONTENT.COM/ItsMeChinmoy/Echo-Extensions/refs/heads/main/echo_extensions.json?x=1',
        ]),
        isTrue,
      );
      expect(
        isSuggestedRepoAdded(repo, [
          'https://raw.githubusercontent.com/itsmechinmoy/echo-extensions/main/other.json',
        ]),
        isFalse,
      );
    });
  });

  group('echo health verdicts', () {
    Future<({SuggestedRepoHealth health, List<Uri> requests})> verdict(
      String body, {
      int status = 200,
    }) async {
      final adapter = _FakeAdapter(body, status: status);
      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = adapter;
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: FakeClock(DateTime.utc(2026, 12, 15)),
      );
      final health = await checker.check(_echoRepo(_url));
      return (health: health, requests: adapter.requests);
    }

    test('one music entry is healthy; apk never fetched', () async {
      final r = await verdict(
        jsonEncode([_entry('a', 'music'), _entry('l', 'lyrics')]),
      );
      expect(r.health, SuggestedRepoHealth.healthy);
      expect(r.requests, hasLength(1));
      expect(r.requests.single.toString(), _url);
    });

    test('lyrics/tracker-only index is broken', () async {
      final r = await verdict(
        jsonEncode([_entry('l', 'lyrics'), _entry('t', 'tracker')]),
      );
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
