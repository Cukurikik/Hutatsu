// Ronde 51: Seanime suggested marketplaces, health verdicts,
// tile, and source routing. Fixture indexes only — nothing real
// is fetched (fake Dio adapter) and no manifest or extension
// code is ever requested for a suggestion or a health check.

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
import 'package:hutatsu/features/sources/seanime_sources_screen.dart';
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

SuggestedRepo _seanimeRepo(String url) => SuggestedRepo(
  name: 'Fixture',
  format: SuggestedRepoFormat.seanime,
  kind: SuggestedRepoKind.animeManga,
  url: url,
  nsfw: SuggestedRepoNsfw.unverified,
);

const _url =
    'https://raw.githubusercontent.com/Owner/Repo/main/marketplace.json';

void main() {
  group('seanime suggestion data', () {
    test('four verified marketplaces, mixed/unverified, never clean', () {
      final repos = suggestedReposFor(SuggestedRepoFormat.seanime);
      expect(repos, hasLength(4));
      expect(repos.map((r) => r.name), [
        'Bas1874 Seanime Marketplace',
        'Seanime Providers (community)',
        'ASleepyDrink Seanime Stuff',
        'Jhoorodre Seanime Providers',
      ]);
      expect(repos.map((r) => r.nsfw), [
        SuggestedRepoNsfw.mixed,
        SuggestedRepoNsfw.mixed,
        SuggestedRepoNsfw.mixed,
        SuggestedRepoNsfw.unverified,
      ]);
      for (final repo in repos) {
        expect(repo.kind, SuggestedRepoKind.animeManga, reason: repo.name);
        expect(repo.url, startsWith('https://'), reason: repo.name);
      }
    });

    test('added check agrees across refs/heads spellings', () {
      final bas = suggestedReposFor(SuggestedRepoFormat.seanime).first;
      expect(
        isSuggestedRepoAdded(bas, [
          'https://raw.githubusercontent.com/bas1874/'
              'seanime-marketplace/main/Marketplace/Main.json',
        ]),
        isTrue,
      );
      expect(isSuggestedRepoAdded(bas, const []), isFalse);
    });
  });

  group('seanime health verdicts', () {
    Future<SuggestedRepoHealth> verdict(String body, {int status = 200}) {
      final adapter = _FakeAdapter(body, status: status);
      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = adapter;
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: FakeClock(DateTime.utc(2026, 12, 13)),
      );
      return checker.check(_seanimeRepo(_url));
    }

    test('one valid subset entry is healthy; manifest never fetched',
        () async {
      final adapter = _FakeAdapter(
        jsonEncode([
          {
            'id': 'a',
            'type': 'onlinestream-provider',
            'manifestURI':
                'https://raw.githubusercontent.com/o/r/main/a.json',
          },
          {'id': 't', 'type': 'anime-torrent-provider', 'manifestURI': 'x'},
        ]),
      );
      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = adapter;
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: FakeClock(DateTime.utc(2026, 12, 13)),
      );
      expect(
        await checker.check(_seanimeRepo(_url)),
        SuggestedRepoHealth.healthy,
      );
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.path, endsWith('marketplace.json'));
    });

    test('empty array is unknown, never healthy', () async {
      expect(await verdict('[]'), SuggestedRepoHealth.unknown);
    });

    test('only filtered types is broken', () async {
      expect(
        await verdict(
          jsonEncode([
            {'id': 't', 'type': 'anime-torrent-provider', 'manifestURI': 'x'},
            {'id': 'p', 'type': 'plugin', 'manifestURI': 'x'},
            {'id': 'c', 'type': 'custom-source', 'manifestURI': 'x'},
          ]),
        ),
        SuggestedRepoHealth.broken,
      );
    });

    test('non-array and http manifest entries are broken', () async {
      expect(
        await verdict(jsonEncode({'id': 'x'})),
        SuggestedRepoHealth.broken,
      );
      expect(
        await verdict(
          jsonEncode([
            {
              'id': 'a',
              'type': 'manga-provider',
              'manifestURI': 'http://example.test/a.json',
            },
          ]),
        ),
        SuggestedRepoHealth.broken,
      );
    });

    test('rate limit is unknown, not broken', () async {
      expect(
        await verdict(
          jsonEncode([
            {
              'id': 'a',
              'type': 'manga-provider',
              'manifestURI': 'https://example.test/a.json',
            },
          ]),
          status: 429,
        ),
        SuggestedRepoHealth.rateLimited,
      );
    });
  });

  group('seanime tile', () {
    Widget wrap(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

    testWidgets('phone tile says 18+ unmarked and tap hands the URL',
        (tester) async {
      SuggestedRepo? tapped;
      await tester.pumpWidget(
        wrap(
          SuggestedRepoSection(
            repos: suggestedReposFor(SuggestedRepoFormat.seanime),
            addedUrls: const [],
            onAdd: (repo) => tapped = repo,
          ),
        ),
      );
      expect(find.textContaining('18+ not marked'), findsNWidgets(4));
      expect(find.textContaining('Seanime'), findsWidgets);
      await tester.tap(find.text('Jhoorodre Seanime Providers'));
      expect(
        tapped?.url,
        'https://raw.githubusercontent.com/Jhoorodre/'
        'seanime-provider/master/marketplace.json',
      );
    });

    testWidgets('TV tile renders', (tester) async {
      await tester.pumpWidget(
        wrap(
          SuggestedRepoSection(
            repos: suggestedReposFor(SuggestedRepoFormat.seanime),
            addedUrls: const [],
            onAdd: (_) {},
            isTv: true,
          ),
        ),
      );
      expect(find.text('Bas1874 Seanime Marketplace'), findsOneWidget);
      expect(find.textContaining('18+ not marked'), findsNWidgets(4));
    });
  });

  group('routing', () {
    test('seanime ids manage on the Seanime screen', () {
      expect(
        manageSourceScreenFor(SourceId('seanime:abc/alpha')),
        isA<SeanimeSourcesScreen>(),
      );
      // An unknown seanime id never resolves to a video type
      // claim the manager cannot back.
      expect(
        sourceTypeOf(EntityId('seanime:abc/alpha')),
        isNot(ProviderType.novel),
      );
      expect(
        manageSourceScreenFor(SourceId('nuvio:abc/alpha')),
        isNot(isA<SeanimeSourcesScreen>()),
      );
    });
  });
}
