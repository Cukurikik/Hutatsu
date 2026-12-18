// Ronde 56: Shosetsu suggested repositories, health verdicts,
// tile, and source routing. Fixture indexes only — nothing
// real is fetched (fake Dio adapter) and no extension or
// library Lua is ever requested for a suggestion or a health
// check.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/source_switcher.dart';
import 'package:hutatsu/features/sources/manage_source_route.dart';
import 'package:hutatsu/features/sources/shosetsu_sources_screen.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repo_section.dart';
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

SuggestedRepo _shosetsuRepo(String url) => SuggestedRepo(
  name: 'Fixture',
  format: SuggestedRepoFormat.shosetsu,
  kind: SuggestedRepoKind.novel,
  url: url,
  nsfw: SuggestedRepoNsfw.unverified,
);

const _url = 'https://repo.example.test/universe/';

String _index(List<dynamic> scripts) => jsonEncode({
  'libraries': [
    {'name': 'ThemeLib', 'ver': '1.0.0'},
  ],
  'scripts': scripts,
});

Map<String, dynamic> _script(int id) => {
  'name': 'Fixture $id',
  'fileName': 'Fixture$id',
  'id': id,
  'lang': 'en',
  'ver': '1.0.0',
  'libVer': '1.0.0',
  'md5': '',
};

void main() {
  group('shosetsu suggestion data', () {
    test('three verified repos, unverified, never clean, novel kind', () {
      final repos = suggestedReposFor(SuggestedRepoFormat.shosetsu);
      expect(repos, hasLength(3));
      expect(repos.map((r) => r.url), [
        'https://repo.shosetsu.app/universe/',
        'https://jobobby04.github.io/ShosetsuExtensions/master/',
        'https://raw.githubusercontent.com/capthehacker99/ShosetLazyExtensions/master/',
      ]);
      for (final repo in repos) {
        expect(repo.nsfw, SuggestedRepoNsfw.unverified, reason: repo.name);
        expect(repo.kind, SuggestedRepoKind.novel, reason: repo.name);
        final uri = Uri.parse(repo.url);
        expect(uri.scheme, 'https', reason: repo.name);
        expect(uri.hasQuery, isFalse, reason: repo.name);
        expect(uri.userInfo, isEmpty, reason: repo.name);
      }
      // The empty-md5 repo and the unproven GitLab mirror claim
      // are deliberately absent.
      expect(
        repos.any((r) => r.url.contains('suhan-paradkar')),
        isFalse,
      );
      expect(repos.any((r) => r.url.contains('gitlab.com')), isFalse);
    });

    test('added check agrees across base/index.json spellings', () {
      final universe = suggestedReposFor(SuggestedRepoFormat.shosetsu).first;
      expect(
        isSuggestedRepoAdded(universe, [
          'https://repo.shosetsu.app/universe',
        ]),
        isTrue,
      );
      expect(
        isSuggestedRepoAdded(universe, [
          'https://repo.shosetsu.app/universe/index.json',
        ]),
        isTrue,
      );
      expect(isSuggestedRepoAdded(universe, const []), isFalse);
      final cap = suggestedReposFor(SuggestedRepoFormat.shosetsu).last;
      expect(
        isSuggestedRepoAdded(cap, [
          'https://raw.githubusercontent.com/CapTheHacker99/'
              'ShosetLazyExtensions/refs/heads/master/',
        ]),
        isTrue,
      );
    });
  });

  group('shosetsu health verdicts', () {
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
      final health = await checker.check(_shosetsuRepo(_url));
      return (health: health, requests: adapter.requests);
    }

    test('usable script is healthy; only index.json fetched', () async {
      final result = await verdict(_index([_script(1)]));
      expect(result.health, SuggestedRepoHealth.healthy);
      expect(result.requests, hasLength(1));
      expect(result.requests.single.path, endsWith('/index.json'));
      expect(
        result.requests.any((u) => u.path.endsWith('.lua')),
        isFalse,
      );
    });

    test('empty scripts is unknown, never healthy', () async {
      final result = await verdict(_index([]));
      expect(result.health, SuggestedRepoHealth.unknown);
    });

    test('wrong shape and no usable script are broken', () async {
      expect(
        (await verdict(jsonEncode({'scripts': 'nope'}))).health,
        SuggestedRepoHealth.broken,
      );
      expect(
        (await verdict(jsonEncode([_script(1)]))).health,
        SuggestedRepoHealth.broken,
      );
      expect(
        (await verdict(
          _index([
            {'name': 'Bad', 'fileName': '../evil', 'id': 1, 'lang': 'en'},
          ]),
        )).health,
        SuggestedRepoHealth.broken,
      );
    });

    test('rate limit is unknown, not broken', () async {
      final result = await verdict(_index([_script(1)]), status: 429);
      expect(result.health, SuggestedRepoHealth.rateLimited);
    });
  });

  group('shosetsu tile', () {
    Widget wrap(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

    testWidgets('phone tile says 18+ unmarked and tap hands the URL',
        (tester) async {
      SuggestedRepo? tapped;
      await tester.pumpWidget(
        wrap(
          SuggestedRepoSection(
            repos: suggestedReposFor(SuggestedRepoFormat.shosetsu),
            addedUrls: const [],
            onAdd: (repo) => tapped = repo,
          ),
        ),
      );
      expect(find.textContaining('18+ not marked'), findsNWidgets(3));
      expect(find.textContaining('Shosetsu'), findsWidgets);
      await tester.tap(find.text('Shosetsu Universe'));
      expect(tapped?.url, 'https://repo.shosetsu.app/universe/');
    });

    testWidgets('TV tile renders', (tester) async {
      await tester.pumpWidget(
        wrap(
          SuggestedRepoSection(
            repos: suggestedReposFor(SuggestedRepoFormat.shosetsu),
            addedUrls: const [],
            onAdd: (_) {},
            isTv: true,
          ),
        ),
      );
      expect(find.text('Shosetsu Universe'), findsOneWidget);
      expect(find.textContaining('18+ not marked'), findsNWidgets(3));
    });
  });

  group('routing', () {
    test('shos ids manage on the Shosetsu screen and type as novel', () {
      expect(
        manageSourceScreenFor(SourceId('shos:abc/1')),
        isA<ShosetsuSourcesScreen>(),
      );
      expect(
        sourceTypeOf(EntityId('shos:abc/1')),
        ProviderType.novel,
      );
      expect(
        manageSourceScreenFor(SourceId('seanime:abc/alpha')),
        isNot(isA<ShosetsuSourcesScreen>()),
      );
    });
  });
}
