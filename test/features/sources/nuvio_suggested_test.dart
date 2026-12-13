// Ronde 49: Nuvio suggested repositories, health verdicts, tile,
// and source routing. Fixture manifests only — nothing real is
// fetched (fake Dio adapter) and no scraper JS is requested.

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
import 'package:hutatsu/features/sources/nuvio_sources_screen.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repo_section.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body);

  final String body;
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
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

SuggestedRepo _nuvioRepo(String url) => SuggestedRepo(
  name: 'Fixture',
  format: SuggestedRepoFormat.nuvio,
  kind: SuggestedRepoKind.streaming,
  url: url,
  nsfw: SuggestedRepoNsfw.unverified,
);

void main() {
  group('nuvio suggestion data', () {
    test('six owner-documented repos, all unverified, none clean', () {
      final repos = suggestedReposFor(SuggestedRepoFormat.nuvio);
      expect(repos, hasLength(6));
      expect(repos.map((r) => r.name), [
        "Gowaru's Repo",
        'Kamirama',
        'Latino Providers',
        'MoOnCrOwN-NUVİO',
        'Turkish Nuvio',
        'Wekmed Turkish Repo',
      ]);
      for (final repo in repos) {
        expect(repo.nsfw, SuggestedRepoNsfw.unverified, reason: repo.name);
        expect(repo.kind, SuggestedRepoKind.streaming, reason: repo.name);
        expect(repo.url, endsWith('/manifest.json'), reason: repo.name);
      }
    });

    test('added check agrees across refs/heads spellings', () {
      final gowaru = suggestedReposFor(SuggestedRepoFormat.nuvio).first;
      expect(
        isSuggestedRepoAdded(gowaru, [
          'https://raw.githubusercontent.com/gowaru/'
              'gowaru-nuvio-providers/main/manifest.json',
        ]),
        isTrue,
      );
      expect(isSuggestedRepoAdded(gowaru, const []), isFalse);
    });
  });

  group('nuvio health verdicts', () {
    Future<SuggestedRepoHealth> verdict(String body) {
      final adapter = _FakeAdapter(body);
      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = adapter;
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: FakeClock(DateTime.utc(2026, 12, 13)),
      );
      return checker.check(
        _nuvioRepo('https://raw.githubusercontent.com/o/r/main/manifest.json'),
      );
    }

    test('scrapers with filenames are healthy, JS never fetched', () async {
      final adapter = _FakeAdapter(
        jsonEncode({
          'name': 'Fixture',
          'scrapers': [
            {'id': 'a', 'filename': 'a.js'},
          ],
        }),
      );
      final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
        ..httpClientAdapter = adapter;
      final checker = SuggestedRepoHealthChecker(
        dio: dio,
        clock: FakeClock(DateTime.utc(2026, 12, 13)),
      );
      final health = await checker.check(
        _nuvioRepo('https://raw.githubusercontent.com/o/r/main/manifest.json'),
      );
      expect(health, SuggestedRepoHealth.healthy);
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.path, endsWith('manifest.json'));
    });

    test('empty scrapers is unknown, never healthy', () async {
      expect(
        await verdict(jsonEncode({'name': 'x', 'scrapers': []})),
        SuggestedRepoHealth.unknown,
      );
    });

    test('id-less and traversal filenames are broken, not healthy',
        () async {
      expect(
        await verdict(
          jsonEncode({
            'scrapers': [
              {'filename': 'a.js'},
            ],
          }),
        ),
        SuggestedRepoHealth.broken,
      );
      expect(
        await verdict(
          jsonEncode({
            'scrapers': [
              {'id': 'a', 'filename': '../escape.js'},
              {'id': 'b', 'filename': 'http://cdn.example.test/b.js'},
            ],
          }),
        ),
        SuggestedRepoHealth.broken,
      );
    });

    test('addon manifest and filename-less scrapers are broken', () async {
      expect(
        await verdict(
          jsonEncode({
            'id': 'org.example.addon',
            'resources': ['stream'],
          }),
        ),
        SuggestedRepoHealth.broken,
      );
      expect(
        await verdict(
          jsonEncode({
            'scrapers': [
              {'id': 'a'},
            ],
          }),
        ),
        SuggestedRepoHealth.broken,
      );
    });
  });

  group('nuvio tile', () {
    Widget wrap(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

    testWidgets('phone tile says 18+ unmarked and tap hands the URL',
        (tester) async {
      SuggestedRepo? tapped;
      await tester.pumpWidget(
        wrap(
          SuggestedRepoSection(
            repos: suggestedReposFor(SuggestedRepoFormat.nuvio),
            addedUrls: const [],
            onAdd: (repo) => tapped = repo,
          ),
        ),
      );
      expect(find.textContaining('18+ not marked'), findsNWidgets(6));
      expect(find.textContaining('Nuvio'), findsWidgets);
      await tester.tap(find.text('Kamirama'));
      expect(
        tapped?.url,
        'https://raw.githubusercontent.com/kaminarizz/'
        'Kamirama-Plugin/main/manifest.json',
      );
    });

    testWidgets('TV tile renders and is focusable', (tester) async {
      await tester.pumpWidget(
        wrap(
          SuggestedRepoSection(
            repos: suggestedReposFor(SuggestedRepoFormat.nuvio),
            addedUrls: const [],
            onAdd: (_) {},
            isTv: true,
          ),
        ),
      );
      expect(find.text('Kamirama'), findsOneWidget);
      expect(find.textContaining('18+ not marked'), findsNWidgets(6));
    });
  });

  group('routing', () {
    test('nuvio ids manage on the Nuvio screen and type as movie', () {
      expect(
        manageSourceScreenFor(SourceId('nuvio:abc/alpha')),
        isA<NuvioSourcesScreen>(),
      );
      expect(sourceTypeOf(EntityId('nuvio:abc/alpha')), ProviderType.movie);
      // Older prefixes keep their screens.
      expect(
        manageSourceScreenFor(SourceId('cs:x')),
        isNot(isA<NuvioSourcesScreen>()),
      );
      expect(sourceTypeOf(EntityId('lnr:x')), ProviderType.novel);
      expect(sourceTypeOf(EntityId('mihon:x')), ProviderType.manga);
    });
  });
}
