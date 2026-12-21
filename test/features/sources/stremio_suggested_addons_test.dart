import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/stremio/stremio_addon_url.dart';
import 'package:hutatsu/core/stremio/stremio_manager.dart';
import 'package:hutatsu/core/tv/tv_list_focusable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/stremio_sources_screen.dart';
import 'package:hutatsu/features/sources/suggested_repo_section.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';
import 'package:hutatsu_source_bridge/stremio.dart';

// Ronde 47: curated Stremio addon suggestions. Manifest-verified only
// (13 Dec 2026); a suggestion is never active by default, opening the
// screen fetches/installs nothing, and a tap runs the exact manual
// install path. No NSFW toggle covers Stremio, so adult /
// configurationRequired addons are absent and filtered, and every
// entry is NSFW-unverified. The Added tile compares public urlDigests
// only — the installed URL (possibly carrying a debrid key) stays in
// secure storage and never reaches the UI.
class _FakeSecrets implements StremioSecretStore {
  final Map<String, String> values = {};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _Server {
  int manifests = 0;
  int status = 200;

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path.endsWith('/manifest.json')) {
      manifests++;
      return http.Response(
        jsonEncode({
          'id': 'org.test.addon',
          'version': '1.0.0',
          'name': 'Test Addon',
          'resources': ['catalog', 'meta', 'stream', 'subtitles'],
          'types': ['movie', 'series'],
          'idPrefixes': ['tt'],
          'catalogs': <Object>[],
        }),
        status,
        headers: {'content-type': 'application/json'},
      );
    }
    return http.Response('{}', 404);
  }
}

StremioInstallation _installation({
  required String name,
  required String urlDigest,
}) {
  return StremioInstallation(
    id: EntityId('stremio_fake_$name'),
    name: name,
    version: '1.0.0',
    manifestId: ManifestId('org.test.addon'),
    types: const ['movie'],
    idPrefixes: const ['tt'],
    resources: const [StremioResourceDescriptor(name: 'stream')],
    catalogs: const [],
    enabled: true,
    revision: 0,
    createdAt: 1,
    urlDigest: urlDigest,
  );
}

String _digestOf(String url) =>
    stremioAddonUrlDigest(normalizeStremioAddonUrl(url, allowHttp: true));

/// Recording manager double for the screen tests: install is the only
/// way anything could be fetched, so [installCalls] staying empty
/// proves opening the screen is inert.
class _FakeManager extends StremioManager {
  _FakeManager()
    : super(
        client: StremioClient(
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        ),
        secrets: _FakeSecrets(),
        allowHttp: true,
      );

  final List<StremioInstallation> items = [];
  final List<String> installCalls = [];
  Completer<void>? gate;
  var failuresLeft = 0;

  @override
  List<StremioInstallation> get installations =>
      List<StremioInstallation>.unmodifiable(items);

  @override
  Future<StremioInstallation> install(WebUrl rawUrl) async {
    installCalls.add(rawUrl);
    if (gate != null) await gate!.future;
    if (failuresLeft > 0) {
      failuresLeft--;
      throw const StremioInstallException(StremioInstallErrorKind.requestFailed);
    }
    final item = _installation(
      name: rawUrl.contains('pencarimovie') ? 'PencariMovie' : 'Test Addon',
      urlDigest: _digestOf(rawUrl),
    );
    items.add(item);
    notifyListeners();
    return item;
  }
}

void main() {
  final stremio = suggestedReposFor(SuggestedRepoFormat.stremio);
  SuggestedRepo byName(String name) =>
      stremio.firstWhere((r) => r.name == name);

  group('curated data', () {
    test('exactly 8 addons, Indonesia first, functions locked', () {
      expect(stremio, hasLength(8));
      expect(
        stremio.map((r) => (r.name, r.manifestId, r.stremioFunction)).toList(),
        [
          (
            'PencariMovie',
            'org.pencarimovie.addon.server',
            SuggestedStremioFunction.stream,
          ),
          (
            'Muvibox',
            'net.muvibox.freemium',
            SuggestedStremioFunction.stream,
          ),
          (
            'OpenSubtitles v3',
            'org.stremio.opensubtitlesv3',
            SuggestedStremioFunction.subtitles,
          ),
          (
            'The Movie Database Addon',
            'tmdb-addon',
            SuggestedStremioFunction.meta,
          ),
          (
            'Anime Kitsu',
            'community.anime.kitsu',
            SuggestedStremioFunction.catalog,
          ),
          (
            'Archive.org',
            'org.archive.clean',
            SuggestedStremioFunction.stream,
          ),
          (
            'Streaming Catalogs',
            'pw.ers.netflix-catalog',
            SuggestedStremioFunction.catalog,
          ),
          (
            'NoTorrent',
            'com.notorrent.addon',
            SuggestedStremioFunction.stream,
          ),
        ],
      );
      int count(SuggestedStremioFunction f) =>
          stremio.where((r) => r.stremioFunction == f).length;
      expect(count(SuggestedStremioFunction.stream), 4);
      expect(count(SuggestedStremioFunction.catalog), 2);
      expect(count(SuggestedStremioFunction.subtitles), 1);
      expect(count(SuggestedStremioFunction.meta), 1);
    });

    test('manifest hints locked exactly as declared, never adult or '
        'configuration-required', () {
      // (configurable, configurationRequired, p2p, adult, freemium);
      // null = the manifest did not declare the hint, which must
      // never be read or badged as false.
      expect(
        stremio
            .map(
              (r) => (
                r.name,
                r.configurable,
                r.configurationRequired,
                r.p2p,
                r.adult,
                r.freemium,
              ),
            )
            .toList(),
        [
          ('PencariMovie', true, false, false, false, false),
          ('Muvibox', null, null, null, null, true),
          ('OpenSubtitles v3', null, null, null, null, false),
          ('The Movie Database Addon', true, false, null, null, false),
          ('Anime Kitsu', null, null, null, null, false),
          ('Archive.org', null, null, null, null, false),
          ('Streaming Catalogs', true, null, null, null, false),
          ('NoTorrent', null, null, null, null, false),
        ],
      );
      for (final repo in stremio) {
        expect(repo.adult, isNot(true), reason: repo.name);
        expect(repo.configurationRequired, isNot(true), reason: repo.name);
        // No NSFW toggle covers Stremio: never clean, never mixed.
        expect(repo.nsfw, SuggestedRepoNsfw.unverified, reason: repo.name);
        expect(repo.kind, SuggestedRepoKind.streaming, reason: repo.name);
        expect(repo.group, isNull, reason: repo.name);
      }
    });

    test('unique by key, manifest id and name; other formats carry no '
        'Stremio fields', () {
      final keys = [
        for (final r in stremio) suggestedRepoUrlKey(r.format, r.url),
      ];
      expect(keys.toSet(), hasLength(8));
      expect(stremio.map((r) => r.manifestId).toSet(), hasLength(8));
      expect(stremio.map((r) => r.name).toSet(), hasLength(8));
      for (final repo in kSuggestedRepos) {
        if (repo.format == SuggestedRepoFormat.stremio) continue;
        expect(repo.manifestId, isNull, reason: repo.name);
        expect(repo.stremioFunction, isNull, reason: repo.name);
        expect(repo.configurable, isNull, reason: repo.name);
        expect(repo.configurationRequired, isNull, reason: repo.name);
        expect(repo.p2p, isNull, reason: repo.name);
        expect(repo.adult, isNull, reason: repo.name);
        expect(repo.freemium, isFalse, reason: repo.name);
      }
    });

    test('forbidden addons are absent', () {
      final joined = stremio
          .map((r) => '${r.name} ${r.url} ${r.manifestId}')
          .join('\n')
          .toLowerCase();
      for (final forbidden in [
        // Cinemeta already ships built-in; suggesting it would always
        // read Added or resurrect a deliberate removal.
        'cinemeta',
        // Answered 502 at verification.
        'muvindo',
        'streamio-srt',
        // Declared configurationRequired at verification.
        'dubbindo',
        'opensubtitlesv3-pro',
        'tmdb-discover',
        'letterboxd',
        'subdl',
        'wyzie',
        'subsource',
        'mdblist',
        'nopremium',
        'streaming-catalog-plus',
        'scplus',
        // Empty default catalogue / region-only / untested type /
        // non-standard type / seasonal / niche.
        'aiocatalogs',
        'french-stream',
        'plutotv',
        'pluto-tv',
        'marvel',
        'holiday',
        '40thproject',
        // Torrent/debrid aggregators and adult, left without fetch.
        'torrentio',
        'comet',
        'mediafusion',
        'aiostreams',
        'asa.00696900',
        'userid',
      ]) {
        expect(joined, isNot(contains(forbidden)), reason: forbidden);
      }
    });

    test('suggestedReposFor filters adult and configuration-required '
        'Stremio entries out', () {
      SuggestedRepo entry(
        String name, {
        bool? adult,
        bool? configurationRequired,
      }) => SuggestedRepo(
        name: name,
        format: SuggestedRepoFormat.stremio,
        kind: SuggestedRepoKind.streaming,
        url: 'https://$name.example/manifest.json',
        nsfw: SuggestedRepoNsfw.unverified,
        manifestId: 'org.$name',
        stremioFunction: SuggestedStremioFunction.stream,
        adult: adult,
        configurationRequired: configurationRequired,
      );
      final filtered = suggestedReposFor(
        SuggestedRepoFormat.stremio,
        repos: [
          entry('kept'),
          entry('adultone', adult: true),
          entry('needconfig', configurationRequired: true),
          entry('declaredclean', adult: false, configurationRequired: false),
        ],
      );
      expect(filtered.map((r) => r.name), ['kept', 'declaredclean']);
    });
  });

  group('url equivalence', () {
    Set<String> digests(String url) => stremioAddonUrlDigests(
      normalizeStremioAddonUrl(url, allowHttp: true),
    );
    String key(String url) =>
        suggestedRepoUrlKey(SuggestedRepoFormat.stremio, url);

    test('scheme and spelling variants are the same addon', () {
      const base = 'https://addon.example/config/manifest.json';
      for (final variant in [
        'https://addon.example/config/manifest.json',
        'https://addon.example/config',
        'https://addon.example/config/',
        'https://addon.example//config//manifest.json',
        'http://addon.example/config/manifest.json',
        'http://addon.example/config',
        'stremio://addon.example/config/manifest.json',
        'https://addon.example/config/manifest.json#section',
        'HTTPS://ADDON.EXAMPLE/config/manifest.json',
        'https://addon.example:443/config/manifest.json',
        'http://addon.example:80/config/manifest.json',
        '  https://addon.example/config/manifest.json  ',
      ]) {
        expect(key(variant), key(base), reason: variant);
        expect(
          digests(variant).intersection(digests(base)),
          isNotEmpty,
          reason: variant,
        );
      }
    });

    test('different host, configuration, query or port is a different '
        'addon', () {
      const base = 'https://addon.example/config/manifest.json';
      for (final other in [
        'https://www.addon.example/config/manifest.json',
        'https://mirror.example/config/manifest.json',
        'https://addon.example/other-config/manifest.json',
        'https://addon.example/Config/manifest.json',
        'https://addon.example/config/manifest.json?token=secret',
        'https://addon.example:8443/config/manifest.json',
        'https://addon.example/manifest.json',
      ]) {
        expect(key(other), isNot(key(base)), reason: other);
        expect(
          digests(other).intersection(digests(base)),
          isEmpty,
          reason: other,
        );
      }
    });

    test('normalisation rejects non-http(s) and hostless URLs, digest '
        'formula is frozen', () {
      expect(
        () => normalizeStremioAddonUrl(
          'ftp://addon.example/manifest.json',
          allowHttp: true,
        ),
        throwsA(isA<StremioInstallException>()),
      );
      expect(
        () => normalizeStremioAddonUrl(
          'http://addon.example/manifest.json',
          allowHttp: false,
        ),
        throwsA(isA<StremioInstallException>()),
      );
      expect(
        () => normalizeStremioAddonUrl('not a url', allowHttp: true),
        throwsA(isA<StremioInstallException>()),
      );
      // Stored installations and backup payloads validate against
      // this exact formula; it must not drift.
      final base = normalizeStremioAddonUrl(
        'https://addon.example/config/manifest.json',
        allowHttp: true,
      );
      expect(base.toString(), 'https://addon.example/config');
      expect(
        stremioAddonUrlDigest(base),
        sha256.convert('https://addon.example/config'.codeUnits).toString(),
      );
    });
  });

  group('manager add path', () {
    late Directory tempDir;
    late _FakeSecrets secrets;
    var active = kDefaultProfileId;
    late ProfileSources owners;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('stremio_suggested_');
      Hive.init(tempDir.path);
      await Hive.openBox<dynamic>(ProfileSources.boxName);
      active = kDefaultProfileId;
      owners = ProfileSources(activeProfileId: () => active);
      secrets = _FakeSecrets();
    });

    tearDown(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    StremioManager makeManager(_Server server, {bool profiles = false}) =>
        StremioManager(
          client: StremioClient(
            httpClient: MockClient(server.handle),
            allowHttp: true,
          ),
          secrets: secrets,
          profiles: profiles ? owners : null,
          allowHttp: true,
        );

    test('installing a suggestion then any scheme variant is rejected '
        'without a second fetch', () async {
      final server = _Server();
      final manager = makeManager(server);
      final repo = byName('PencariMovie');
      await manager.install(WebUrl(repo.url));
      expect(server.manifests, 1);
      for (final variant in [
        repo.url.replaceFirst('https://', 'http://'),
        repo.url.replaceFirst('https://', 'stremio://'),
        repo.url.replaceFirst('/manifest.json', '/'),
      ]) {
        await expectLater(
          manager.install(WebUrl(variant)),
          throwsA(isA<StremioInstallException>()),
          reason: variant,
        );
      }
      expect(server.manifests, 1);
      expect(manager.installations, hasLength(1));
    });

    test('an http-first install blocks the https suggestion', () async {
      final server = _Server();
      final manager = makeManager(server);
      final repo = byName('Muvibox');
      await manager.install(
        WebUrl(repo.url.replaceFirst('https://', 'http://')),
      );
      await expectLater(
        manager.install(WebUrl(repo.url)),
        throwsA(isA<StremioInstallException>()),
      );
      expect(server.manifests, 1);
      expect(manager.installations, hasLength(1));
    });

    test('another profile\'s http variant is claimed by the https '
        'suggestion without fetch or duplicate', () async {
      final server = _Server();
      final manager = makeManager(server, profiles: true);
      final repo = byName('OpenSubtitles v3');
      final first = await manager.install(
        WebUrl(repo.url.replaceFirst('https://', 'http://')),
      );
      await owners.setUsesPrimary(ProfileId('p2'), false);
      active = ProfileId('p2');
      expect(manager.installations, isEmpty);
      final claimed = await manager.install(WebUrl(repo.url));
      expect(claimed.id, first.id);
      expect(server.manifests, 1, reason: 'claim must not fetch');
      expect(manager.installations, hasLength(1));
      // The stored http spelling is kept, not rewritten to https.
      expect(
        (await manager.baseUri(claimed.id)).toString(),
        startsWith('http://'),
      );
    });

    test('a locked profile cannot install a suggestion, zero fetch',
        () async {
      final server = _Server();
      final manager = makeManager(server, profiles: true);
      active = ProfileId('p3'); // uses the primary list: locked
      await expectLater(
        manager.install(WebUrl(byName('Anime Kitsu').url)),
        throwsA(isA<SourcesLockedException>()),
      );
      expect(server.manifests, 0);
      expect(manager.installations, isEmpty);
    });

    test('configure cannot take another addon\'s scheme variant',
        () async {
      final server = _Server();
      final manager = makeManager(server);
      final repo = byName('Archive.org');
      await manager.install(WebUrl(repo.url));
      final other = await manager.install(
        WebUrl('https://other.example/manifest.json'),
      );
      expect(server.manifests, 2);
      await expectLater(
        manager.configure(
          other.id,
          WebUrl(repo.url.replaceFirst('https://', 'http://')),
        ),
        throwsA(isA<StremioInstallException>()),
      );
      expect(server.manifests, 2, reason: 'refused before fetch');
      expect(
        (await manager.baseUri(other.id)).toString(),
        'https://other.example',
      );
      expect(manager.installations, hasLength(2));
    });

    test('two configurations sharing a manifest id stay independent',
        () async {
      final server = _Server();
      final manager = makeManager(server);
      await manager.install(WebUrl('https://a.example/one/manifest.json'));
      await manager.install(WebUrl('https://a.example/two/manifest.json'));
      await manager.install(WebUrl('https://b.example/one/manifest.json'));
      expect(manager.installations, hasLength(3));
      expect(server.manifests, 3);
    });
  });

  group('screen widget (phone)', () {
    late _FakeManager manager;

    setUp(() {
      manager = _FakeManager();
      sl.registerSingleton<StremioManager>(manager);
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => Directory.systemTemp.path,
          );
    });

    tearDown(() async {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      await sl.reset();
    });

    Future<void> pumpPhone(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: StremioSourcesScreen()));
      await tester.pump();
    }

    Finder tile(String name) => find.descendant(
      of: find.byType(SuggestedRepoSection),
      matching: find.text(name),
    );

    testWidgets('opening the screen fetches and installs nothing; '
        'suggestions sit below the manual field', (tester) async {
      await pumpPhone(tester);
      expect(manager.installCalls, isEmpty);
      expect(manager.installations, isEmpty);
      expect(find.text('SUGGESTED ADDONS'), findsOneWidget);
      for (final repo in stremio) {
        expect(tile(repo.name), findsOneWidget, reason: repo.name);
      }
      // Manual paste is not buried under tiles.
      final headerY = tester.getTopLeft(find.text('SUGGESTED ADDONS')).dy;
      expect(tester.getTopLeft(find.byType(TextField)).dy, lessThan(headerY));
      expect(
        tester.getTopLeft(find.text('Install Addon')).dy,
        lessThan(headerY),
      );
      // Honest badges only: configurable x3, freemium x1, no 18+/p2p.
      expect(find.text('Configurable'), findsNWidgets(3));
      expect(find.text('Freemium'), findsOneWidget);
      expect(find.text('Contains 18+'), findsNothing);
      expect(find.text('P2P'), findsNothing);
      expect(find.text('Stremio · Streams'), findsNWidgets(4));
      expect(find.text('Stremio · Catalogues'), findsNWidgets(2));
      expect(find.text('Stremio · Subtitles'), findsOneWidget);
      expect(find.text('Stremio · Metadata'), findsOneWidget);
      expect(find.textContaining('IP address'), findsOneWidget);
      expect(find.text('Added'), findsNothing);
    });

    testWidgets('tap installs exactly once via the manual path, tile '
        'flips to Added, manual text survives', (tester) async {
      await pumpPhone(tester);
      await tester.enterText(find.byType(TextField), 'https://typed.example');
      await tester.pump();
      await tester.ensureVisible(tile('PencariMovie'));
      await tester.pumpAndSettle();
      await tester.tap(tile('PencariMovie'));
      await tester.pumpAndSettle();
      expect(manager.installCalls, [byName('PencariMovie').url]);
      expect(find.text('Addon installed'), findsOneWidget);
      expect(find.text('Added'), findsOneWidget);
      // The typed manual URL was not cleared or replaced by the tap.
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'https://typed.example');
      await tester.tap(tile('PencariMovie'));
      await tester.pumpAndSettle();
      expect(manager.installCalls, hasLength(1), reason: 'Added is inert');
    });

    testWidgets('preinstalled http variant marks the tile Added and '
        'inert', (tester) async {
      final repo = byName('Muvibox');
      manager.items.add(
        _installation(
          name: 'Muvibox',
          urlDigest: _digestOf(repo.url.replaceFirst('https://', 'http://')),
        ),
      );
      await pumpPhone(tester);
      expect(find.text('Added'), findsOneWidget);
      await tester.ensureVisible(tile('Muvibox'));
      await tester.pumpAndSettle();
      await tester.tap(tile('Muvibox'));
      await tester.pumpAndSettle();
      expect(manager.installCalls, isEmpty);
    });

    testWidgets('a failed install shows the manual error, tile stays '
        'Add and retries', (tester) async {
      manager.failuresLeft = 1;
      await pumpPhone(tester);
      await tester.ensureVisible(tile('NoTorrent'));
      await tester.pumpAndSettle();
      await tester.tap(tile('NoTorrent'));
      await tester.pumpAndSettle();
      expect(find.text('Addon request failed'), findsOneWidget);
      expect(manager.installations, isEmpty);
      expect(find.text('Added'), findsNothing);
      await tester.tap(tile('NoTorrent'));
      await tester.pumpAndSettle();
      expect(manager.installCalls, hasLength(2));
      expect(find.text('Added'), findsOneWidget);
    });

    testWidgets('tiles are disabled while an install is busy',
        (tester) async {
      manager.gate = Completer<void>();
      await pumpPhone(tester);
      await tester.ensureVisible(tile('PencariMovie'));
      await tester.pumpAndSettle();
      await tester.tap(tile('PencariMovie'));
      await tester.pump();
      await tester.tap(tile('Muvibox'));
      await tester.pump();
      expect(manager.installCalls, hasLength(1));
      manager.gate!.complete();
      await tester.pumpAndSettle();
      expect(manager.installCalls, [byName('PencariMovie').url]);
      expect(find.text('Added'), findsOneWidget);
    });
  });

  group('screen widget (TV)', () {
    late _FakeManager manager;

    setUp(() {
      manager = _FakeManager();
      sl.registerSingleton<StremioManager>(manager);
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => Directory.systemTemp.path,
          );
    });

    tearDown(() async {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      await sl.reset();
    });

    Future<void> pumpTv(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: StremioSourcesScreen()));
      await tester.pumpAndSettle();
    }

    Finder tile(String name) => find.descendant(
      of: find.byType(SuggestedRepoSection),
      matching: find.text(name),
    );

    testWidgets('Added tile is not a D-pad focus stop', (tester) async {
      final repo = byName('Archive.org');
      manager.items.add(
        _installation(name: 'Archive.org', urlDigest: _digestOf(repo.url)),
      );
      await pumpTv(tester);
      expect(manager.installCalls, isEmpty);
      expect(find.text('Added'), findsOneWidget);
      // 8 suggestions, one Added: 7 focusable tile rows plus the
      // ronde-48 availability check button.
      expect(find.byType(TvListFocusable), findsNWidgets(8));
    });

    testWidgets('Select on a tile installs its exact URL once',
        (tester) async {
      await pumpTv(tester);
      final target = tile('OpenSubtitles v3');
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final focusable = find.ancestor(
        of: target,
        matching: find.byType(TvListFocusable),
      );
      final focus = tester.widget<Focus>(
        find.descendant(of: focusable, matching: find.byType(Focus)).first,
      );
      final node = Focus.of(tester.element(find.byWidget(focus.child).first));
      node.requestFocus();
      await tester.pumpAndSettle();
      expect(node.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(manager.installCalls, [byName('OpenSubtitles v3').url]);
      expect(find.text('Added'), findsOneWidget);
    });
  });

  group('sweep and guards', () {
    test('new ARB keys exist in all 12 languages, none untranslated', () {
      const keys = [
        'suggestedAddons',
        'suggestedStremioFunctionCatalog',
        'suggestedStremioFunctionStream',
        'suggestedStremioFunctionSubtitles',
        'suggestedStremioFunctionMeta',
        'suggestedStremioConfigurable',
        'suggestedStremioFreemium',
        'suggestedStremioPrivacyNote',
      ];
      for (final lang in [
        'ar', 'de', 'en', 'es', 'fr', 'id',
        'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
      ]) {
        final text = File('lib/l10n/app_$lang.arb').readAsStringSync();
        for (final key in keys) {
          expect(text, contains('"$key"'), reason: '$lang/$key');
        }
      }
      final untranslated = File(
        'lib/l10n/untranslated.txt',
      ).readAsStringSync();
      for (final key in keys) {
        expect(untranslated, isNot(contains(key)), reason: key);
      }
    });

    test('no observability or forbidden addon hosts in the touched '
        'lib files', () {
      for (final path in [
        'lib/core/stremio/stremio_addon_url.dart',
        'lib/core/stremio/stremio_manager.dart',
        'lib/core/stremio/stremio_configuration.dart',
        'lib/features/sources/suggested_repos.dart',
        'lib/features/sources/suggested_repo_section.dart',
        'lib/features/sources/stremio_sources_screen.dart',
      ]) {
        final text = File(path).readAsStringSync();
        for (final forbidden in [
          'ErrorReporting',
          'CrashReports',
          'debugPrint',
          'breadcrumb',
          'torrentio',
          'muvindo',
          'dubbindo',
        ]) {
          expect(
            text.toLowerCase(),
            isNot(contains(forbidden.toLowerCase())),
            reason: '$path: $forbidden',
          );
        }
      }
    });
  });
}
