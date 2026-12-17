// Ronde 78: Echo catalog + Radio (pilihan 18). Fixtures are
// invented here — no real extension, APK or track is
// downloaded, executed or played. Transport is a fake Dio
// adapter, the native bridge is a fake channel, the audio
// backend is a fake.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/echo_catalog.dart';
import 'package:hutatsu/core/echo/echo_extension_service.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/sources/echo_catalog_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

const _indexUrl =
    'https://raw.githubusercontent.com/Fixture/echo-extensions/main/echo_extensions.json';
const _signer =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

Map<String, dynamic> _entity(
  String kind,
  String id, {
  bool? explicit,
  String? title,
  Map<String, dynamic>? payload,
}) => {
  'kind': kind,
  'id': id,
  'title': title ?? id,
  'artists': ['Artist A'],
  'isExplicit': explicit,
  'isRadioSupported': kind != 'radio',
  'payload': payload ?? {'id': id, 'isExplicit': ?explicit},
};

Map<String, dynamic> _trackMap(
  String id, {
  bool? explicit = false,
}) => {
  'id': id,
  'title': 'Song $id',
  'type': 'Song',
  'artists': ['Artist A'],
  'durationMs': 1000,
  'isExplicit': ?explicit,
  'track': {'id': id, 'isExplicit': ?explicit},
};

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ({int status, String body}) Function(Uri url) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final r = handler(options.uri);
    return ResponseBody.fromString(
      r.body,
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  var seeks = 0;
  var stops = 0;
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async => opened.add(stream.url);
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> seek(Duration position) async => seeks++;
  @override
  Stream<bool> get completed => completedCtrl.stream;
  @override
  Stream<Duration> get position => positionCtrl.stream;
  @override
  Stream<Duration> get duration => durationCtrl.stream;
  @override
  Future<void> dispose() async {
    await completedCtrl.close();
    await positionCtrl.close();
    await durationCtrl.close();
  }
}

void main() {
  group('catalog mapper', () {
    test('caps 20/50/200, dedupe, payload bind + 64KB cap', () {
      final shelves = mapEchoCatalogShelves(
        [
          for (var s = 0; s < 25; s++)
            {
              'id': 's$s',
              'title': 'Shelf $s',
              'entities': [
                for (var i = 0; i < 60; i++)
                  _entity('album', 'a$s-$i', explicit: false),
              ],
            },
        ],
        extensionKey: 'tag@alpha',
        gate: (nsfwAllowed: false, isKids: false),
      );
      final total = shelves.fold<int>(0, (n, s) => n + s.entities.length);
      expect(total, echoMaxCatalogEntities);
      expect(shelves.length, lessThanOrEqualTo(echoMaxCatalogShelves));
      expect(
        shelves.every((s) => s.entities.length <= echoMaxCatalogPerShelf),
        isTrue,
      );

      final one = mapEchoCatalogShelves(
        [
          {
            'id': 's',
            'title': 'Shelf',
            'entities': [
              _entity('album', 'keep', explicit: false),
              _entity('album', 'keep', explicit: false),
              // Payload bound to another id: dropped, not repaired.
              _entity(
                'album',
                'mismatch',
                explicit: false,
                payload: {'id': 'other'},
              ),
              // Explicit payload under a clean label: dropped.
              _entity(
                'album',
                'sneaky',
                explicit: false,
                payload: {'id': 'sneaky', 'isExplicit': true},
              ),
              // Oversized opaque payload: dropped.
              _entity(
                'album',
                'huge',
                explicit: false,
                payload: {'id': 'huge', 'blob': 'x' * (70 * 1024)},
              ),
            ],
          },
        ],
        extensionKey: 'tag@alpha',
        gate: (nsfwAllowed: false, isKids: false),
      );
      expect(one.single.entities.map((e) => e.id), ['keep']);
    });

    test('explicit/unknown/adult-genre filtering per gate', () {
      List<Object?> fixture() => [
        {
          'id': 'adult',
          'title': 'Adult ASMR',
          'entities': [_entity('album', 'genre-clean', explicit: false)],
        },
        {
          'id': 'new',
          'title': 'New',
          'entities': [
            _entity('album', 'clean-album', explicit: false),
            _entity('album', 'explicit-album', explicit: true),
            _entity('artist', 'some-artist'),
            _entity('playlist', 'some-playlist'),
            _entity('radio', 'some-radio'),
            _entity('track', 'clean-track', explicit: false),
          ],
        },
      ];
      List<String> ids(EchoCatalogGate gate) => [
        for (final shelf in mapEchoCatalogShelves(
          fixture(),
          extensionKey: 'tag@alpha',
          gate: gate,
        ))
          for (final e in shelf.entities) e.id,
      ];
      // Adult-off: explicit + adult genre shelf gone, unknown kept.
      expect(ids((nsfwAllowed: false, isKids: false)), [
        'clean-album',
        'some-artist',
        'some-playlist',
        'some-radio',
        'clean-track',
      ]);
      // Kids: unknown kinds fail closed too.
      expect(ids((nsfwAllowed: false, isKids: true)), [
        'clean-album',
        'clean-track',
      ]);
      // Gate open: everything survives.
      expect(ids((nsfwAllowed: true, isKids: false)), hasLength(7));
    });

    test('detail tracks cap 200 + explicit propagation', () {
      final requested = EchoCatalogEntity(
        extensionKey: 'tag@alpha',
        kind: EchoCatalogKind.album,
        id: 'alb',
        title: 'Album',
        explicitState: EchoExplicitState.explicit,
        payload: const {'id': 'alb', 'isExplicit': true},
      );
      final detail = mapEchoCatalogDetail(
        {
          'entity': _entity('album', 'alb', explicit: true),
          'tracks': [
            for (var i = 0; i < 250; i++) _trackMap('t$i'),
            _trackMap('t0'),
          ],
          'shelves': const [],
        },
        requested: requested,
        gate: (nsfwAllowed: true, isKids: false),
      );
      expect(detail, isNotNull);
      expect(detail!.tracks, hasLength(echoMaxCatalogTracks));
      // Clean-labelled tracks under an explicit album are explicit.
      expect(detail.tracks.every((t) => t.isExplicit), isTrue);
      expect(detail.tracks.every((t) => t.fromCatalog), isTrue);
    });
  });

  group('manager catalog + radio + gates', () {
    late Directory tempDir;
    late EchoManager manager;
    late _FakeBackend backend;
    late EchoPlayer player;
    var nsfwToggle = false;
    var identityLoaded = true;
    var isKids = false;
    var isGuest = false;
    var incognito = false;
    var hasHomeFeed = true;
    var hasRadio = true;
    var homeFeedDelay = Duration.zero;
    var resolveDelay = Duration.zero;
    var liveStream = false;
    var searchExplicitUnknown = false;
    final channelCalls = <String>[];

    Future<Object?> fakeChannel(
      String method,
      Map<String, Object?> args,
    ) async {
      channelCalls.add(method);
      switch (method) {
        case 'apkTrustInfo':
          return {
            'packageName': 'fixture.echo',
            'versionCode': 7,
            'signers': [_signer],
            'permissions': <String>[],
          };
        case 'install':
          return {
            'version': '1.0.0',
            'name': 'Alpha',
            'author': 'Fixture',
            'className': 'fixture.Client',
            'hasSearch': true,
            'hasTrack': true,
            'hasHomeFeed': hasHomeFeed,
            'hasRadio': hasRadio,
            'hasAlbum': true,
            'hasArtist': true,
            'hasPlaylist': true,
            'needsLogin': false,
          };
        case 'search':
          return [
            _trackMap('s1', explicit: searchExplicitUnknown ? null : false),
          ];
        case 'homeFeed':
          if (homeFeedDelay > Duration.zero) {
            await Future<void>.delayed(homeFeedDelay);
          }
          if (!hasHomeFeed) return {'supported': false};
          return {
            'supported': true,
            'shelves': [
              {
                'id': 'new',
                'title': 'New',
                'entities': [
                  _entity('album', 'clean-album', explicit: false),
                  _entity('artist', 'some-artist'),
                  _entity('track', 'clean-track', explicit: false),
                ],
              },
            ],
          };
        case 'catalogDetail':
          final kind = args['kind'];
          final id = args['entityId'];
          return {
            'supported': true,
            'entity': _entity(
              '$kind',
              '$id',
              explicit: kind == 'album' ? args['isExplicit'] == true : null,
            ),
            'tracks': [_trackMap('d1'), _trackMap('d2', explicit: true)],
            'shelves': const [],
          };
        case 'radio':
          return {
            'supported': true,
            'entity': _entity('radio', 'radio-1'),
            'tracks': [_trackMap('r1'), _trackMap('r2', explicit: true)],
            'shelves': const [],
          };
        case 'resolve':
          if (resolveDelay > Duration.zero) {
            await Future<void>.delayed(resolveDelay);
          }
          final track = args['track'] as Map;
          return [
            {
              'url': 'https://cdn.example.test/${track['id']}.mp3',
              'kind': liveStream ? 'HLS' : 'Progressive',
              'headers': <String, String>{},
              'isLive': liveStream,
            },
          ];
        default:
          return null;
      }
    }

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('echo_catalog_test');
      Hive.init(tempDir.path);
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
      nsfwToggle = false;
      identityLoaded = true;
      isKids = false;
      isGuest = false;
      incognito = false;
      hasHomeFeed = true;
      hasRadio = true;
      homeFeedDelay = Duration.zero;
      resolveDelay = Duration.zero;
      liveStream = false;
      searchExplicitUnknown = false;
      channelCalls.clear();
      final adapter = _FakeAdapter((url) {
        if (url.toString() == _indexUrl) {
          return (
            status: 200,
            body: jsonEncode([
              {
                'id': 'alpha',
                'type': 'music',
                'name': 'Alpha Music',
                'updateUrl':
                    'https://api.github.com/repos/fixture/echo-alpha/releases',
              },
            ]),
          );
        }
        if (url.host == 'api.github.com') {
          return (
            status: 200,
            body: jsonEncode({
              'tag_name': 'v1',
              'assets': [
                {
                  'name': 'fixture.eapk',
                  'browser_download_url':
                      'https://cdn.example.test/fixture.eapk',
                },
              ],
            }),
          );
        }
        return (status: 404, body: 'not found');
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final pinBox = await Hive.openBox<dynamic>(
        'echo_catalog_pins_${DateTime.now().microsecondsSinceEpoch}',
      );
      final service = EchoExtensionService(
        dio: dio,
        apkDirectory: Directory('${tempDir.path}/echo-apks'),
        pinStore: DexTrustPinStore(box: pinBox),
        downloader: (url, savePath) async {
          await File(savePath).writeAsBytes([0x50, 0x4b, 3, 4]);
        },
        channelOverride: fakeChannel,
      );
      manager = EchoManager(
        dio: dio,
        nsfwAllowed: () => nsfwToggle,
        identityLoaded: () => identityLoaded,
        isKids: () => isKids,
        isGuest: () => isGuest,
        incognito: () => incognito,
        service: service,
        androidSupported: true,
      );
      await manager.init();
      await Hive.box<dynamic>(EchoManager.boxName).clear();
      backend = _FakeBackend();
      player = EchoPlayer(manager: manager, backend: backend);
    });

    tearDown(() async {
      player.dispose();
      manager.dispose();
      IncognitoMode.notifier.value = false;
    });

    Future<String> addEnableKey() async {
      final repo = await manager.addRepo(_indexUrl);
      await manager.setExtensionEnabled(
        repo.key,
        'alpha',
        true,
        confirm: (_) async => true,
      );
      return manager.repos.single.artifactKey(
        manager.repos.single.extensions.single,
      );
    }

    test('combined gate: toggle alone never opens adult', () async {
      nsfwToggle = true;
      expect(manager.nsfwAllowed, isTrue);
      isKids = true;
      expect(manager.nsfwAllowed, isFalse);
      isKids = false;
      identityLoaded = false;
      expect(manager.nsfwAllowed, isFalse);
    });

    test('home feed only on tap; capability recorded', () async {
      final key = await addEnableKey();
      expect(channelCalls.where((c) => c == 'homeFeed'), isEmpty);
      expect(manager.catalogExtensions, hasLength(1));
      final feed = await manager.homeFeed(key);
      expect(feed!.shelves.single.entities.map((e) => e.id), [
        'clean-album',
        'some-artist',
        'clean-track',
      ]);
      expect(channelCalls.where((c) => c == 'homeFeed'), hasLength(1));
    });

    test('unsupported home feed is honest null, not listed', () async {
      hasHomeFeed = false;
      final key = await addEnableKey();
      expect(manager.catalogExtensions, isEmpty);
      expect(await manager.homeFeed(key), isNull);
    });

    test('guest and unloaded identity fail closed, no code runs', () async {
      final key = await addEnableKey();
      channelCalls.clear();
      isGuest = true;
      expect(manager.catalogAvailable, isFalse);
      expect(manager.catalogExtensions, isEmpty);
      await expectLater(
        manager.homeFeed(key),
        throwsA(isA<EchoInstallException>()),
      );
      isGuest = false;
      identityLoaded = false;
      await expectLater(
        manager.homeFeed(key),
        throwsA(isA<EchoInstallException>()),
      );
      expect(channelCalls, isEmpty);
    });

    test('kids: unknown detail/radio refused before extension runs',
        () async {
      final key = await addEnableKey();
      isKids = true;
      final feed = await manager.homeFeed(key);
      expect(feed!.shelves.single.entities.map((e) => e.id), [
        'clean-album',
        'clean-track',
      ]);
      channelCalls.clear();
      final artist = EchoCatalogEntity(
        extensionKey: key,
        kind: EchoCatalogKind.artist,
        id: 'some-artist',
        title: 'Artist',
        explicitState: EchoExplicitState.unknown,
        payload: const {'id': 'some-artist'},
      );
      await expectLater(
        manager.catalogDetail(artist),
        throwsA(isA<EchoInstallException>()),
      );
      final seed = echoTrackSeedEntity(
        EchoTrack(
          extensionKey: key,
          id: 'clean-track',
          title: 'Clean',
          trackJson: const {'id': 'clean-track', 'isExplicit': false},
        ),
      )!;
      await expectLater(
        manager.radio(seed),
        throwsA(isA<EchoInstallException>()),
      );
      expect(channelCalls, isEmpty);
    });

    test('detail filters explicit tracks while gate shut', () async {
      final key = await addEnableKey();
      final album = EchoCatalogEntity(
        extensionKey: key,
        kind: EchoCatalogKind.album,
        id: 'clean-album',
        title: 'Album',
        explicitState: EchoExplicitState.clean,
        payload: const {'id': 'clean-album', 'isExplicit': false},
      );
      final detail = await manager.catalogDetail(album);
      expect(detail.tracks.map((t) => t.id), ['d1']);
      nsfwToggle = true;
      final open = await manager.catalogDetail(album);
      expect(open.tracks.map((t) => t.id), ['d1', 'd2']);
    });

    test('radio seed explicit propagates; clean seed filters', () async {
      final key = await addEnableKey();
      EchoCatalogEntity seed(bool explicit) => EchoCatalogEntity(
        extensionKey: key,
        kind: EchoCatalogKind.track,
        id: 'seed',
        title: 'Seed',
        explicitState: explicit
            ? EchoExplicitState.explicit
            : EchoExplicitState.clean,
        payload: {'id': 'seed', 'isExplicit': explicit},
      );
      final clean = await manager.radio(seed(false));
      expect(clean.entity.explicitState, EchoExplicitState.unknown);
      expect(clean.tracks.map((t) => t.id), ['r1']);
      nsfwToggle = true;
      final explicit = await manager.radio(seed(true));
      expect(explicit.entity.isExplicit, isTrue);
      expect(explicit.tracks.every((t) => t.isExplicit), isTrue);
    });

    test('context flip mid-flight discards catalog result', () async {
      final key = await addEnableKey();
      homeFeedDelay = const Duration(milliseconds: 60);
      final pending = manager.homeFeed(key);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      incognito = true;
      await expectLater(pending, throwsA(isA<EchoInstallException>()));
      incognito = false;
      final pending2 = manager.homeFeed(key);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      isGuest = true;
      await expectLater(pending2, throwsA(isA<EchoInstallException>()));
    });

    test('payloads never persist in the manager box', () async {
      final key = await addEnableKey();
      await manager.homeFeed(key);
      final box = Hive.box<dynamic>(EchoManager.boxName);
      final stored = jsonEncode({
        for (final k in box.keys) '$k': box.get(k),
      });
      expect(stored.contains('clean-album'), isFalse);
      expect(stored.contains('some-artist'), isFalse);
    });

    test('catalog track resolve re-checks guest; search track does not',
        () async {
      final key = await addEnableKey();
      final catalogTrack = EchoTrack(
        extensionKey: key,
        id: 'clean-track',
        title: 'Clean',
        fromCatalog: true,
        trackJson: const {'id': 'clean-track', 'isExplicit': false},
      );
      final searchTrack = EchoTrack(
        extensionKey: key,
        id: 's1',
        title: 'Song',
        trackJson: const {'id': 's1', 'isExplicit': false},
      );
      isGuest = true;
      await expectLater(
        manager.resolveStreams(catalogTrack),
        throwsA(isA<EchoInstallException>()),
      );
      expect(await manager.resolveStreams(searchTrack), hasLength(1));
    });

    test('search unknown-explicit dropped for kids only', () async {
      await addEnableKey();
      searchExplicitUnknown = true;
      expect(await manager.search('x'), hasLength(1));
      isKids = true;
      expect(await manager.search('x'), isEmpty);
    });

    test('live seek is inert', () async {
      final key = await addEnableKey();
      liveStream = true;
      final track = EchoTrack(
        extensionKey: key,
        id: 'live1',
        title: 'Live',
        fromCatalog: true,
        trackJson: const {'id': 'live1', 'isExplicit': false},
      );
      await player.playQueue([track], 0);
      expect(player.isLive, isTrue);
      await player.seek(const Duration(seconds: 30));
      await player.previous();
      expect(backend.seeks, 0);
    });

    test('gate closing during resolve never opens the track', () async {
      final key = await addEnableKey();
      nsfwToggle = true;
      resolveDelay = const Duration(milliseconds: 60);
      final track = EchoTrack(
        extensionKey: key,
        id: 'exp1',
        title: 'Explicit',
        isExplicit: true,
        trackJson: const {'id': 'exp1', 'isExplicit': true},
      );
      final pending = player.playQueue([track], 0);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      nsfwToggle = false;
      manager.handleNsfwGateClosed();
      await pending;
      expect(backend.opened, isEmpty);
    });

    test('second player never unwires the first stop path', () async {
      final key = await addEnableKey();
      final track = EchoTrack(
        extensionKey: key,
        id: 's1',
        title: 'Song',
        trackJson: const {'id': 's1', 'isExplicit': false},
      );
      final otherBackend = _FakeBackend();
      final other = EchoPlayer(manager: manager, backend: otherBackend);
      await player.playQueue([track], 0);
      expect(player.isPlaying, isTrue);
      other.dispose();
      manager.handleProfileContextChanged();
      await Future<void>.delayed(Duration.zero);
      expect(player.current, isNull);
      expect(player.state, EchoPlaybackState.idle);
    });

    test('incognito flip re-publishes for generic notification', () async {
      final key = await addEnableKey();
      var publishes = 0;
      final watched = EchoPlayer(
        manager: manager,
        backend: _FakeBackend(),
        onPublish: (_, _) => publishes++,
      );
      final track = EchoTrack(
        extensionKey: key,
        id: 's1',
        title: 'Song',
        trackJson: const {'id': 's1', 'isExplicit': false},
      );
      await watched.playQueue([track], 0);
      final before = publishes;
      IncognitoMode.notifier.value = true;
      expect(publishes, greaterThan(before));
      watched.dispose();
    });

    testWidgets('TV catalog: tiles are D-pad focusable, first autofocused',
        (t) async {
      final key = await t.runAsync(addEnableKey);
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoPlayer>(player);
      addTearDown(() async => sl.reset());
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: EchoCatalogScreen(extensionKey: key!, extensionName: 'Alpha'),
        ),
      );
      await t.pump();
      // The catalog load is real async (fake channel + Hive):
      // let it land outside the fake-async zone, then paint.
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      expect(find.text('New'), findsOneWidget);
      expect(find.byType(TvFocusable), findsWidgets);
      final focus = FocusManager.instance.primaryFocus;
      expect(focus, isNotNull);
      // D-pad right moves focus to the next tile.
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      expect(FocusManager.instance.primaryFocus, isNot(focus));
      // Context flip clears the catalog state.
      isGuest = true;
      manager.handleGateContextChanged();
      await t.pump();
      expect(find.text('New'), findsNothing);
    });
  });
}
