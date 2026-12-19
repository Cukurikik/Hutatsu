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
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/sources/echo_catalog_screen.dart';
import 'package:hutatsu/features/sources/echo_mini_bar.dart';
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
  final List<double> rates = [];
  var stops = 0;
  var stopDelay = Duration.zero;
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
  Future<void> stop() async {
    if (stopDelay > Duration.zero) {
      await Future<void>.delayed(stopDelay);
    }
    stops++;
  }
  @override
  Future<void> seek(Duration position) async => seeks++;
  @override
  Future<void> setRate(double rate) async => rates.add(rate);
  @override
  Future<void> setEqChain(String chain) async {}
  @override
  Future<void> setVolume(double volume) async {}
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

    test('dedupe across shelves; seen only after valid', () {
      final shelves = mapEchoCatalogShelves(
        [
          {
            'id': 'a',
            'title': 'A',
            'entities': [
              _entity('album', 'dup', explicit: false),
              // Invalid first copy must not block the valid
              // duplicate on the next shelf.
              _entity(
                'album',
                'retry',
                explicit: false,
                payload: {'id': 'other'},
              ),
            ],
          },
          {
            'id': 'b',
            'title': 'B',
            'entities': [
              _entity('album', 'dup', explicit: false),
              _entity('album', 'retry', explicit: false),
            ],
          },
        ],
        extensionKey: 'tag@alpha',
        gate: (nsfwAllowed: false, isKids: false),
      );
      expect(
        [for (final sh in shelves) ...sh.entities.map((e) => e.id)],
        ['dup', 'retry'],
      );
      // Same rule for tracks: invalid first, valid second.
      final tracks = mapEchoTracks(
        [
          {
            'id': 't1',
            'title': 'Bad',
            'isExplicit': false,
            'track': {'id': 'other'},
          },
          _trackMap('t1'),
        ],
        extensionKey: 'tag@alpha',
      );
      expect(tracks.map((t) => t.id), ['t1']);
    });

    test('adult signal on entity/track gated like explicit', () {
      List<String> ids(EchoCatalogGate gate) => [
        for (final shelf in mapEchoCatalogShelves(
          [
            {
              'id': 's',
              'title': 'New',
              'entities': [
                _entity(
                  'album',
                  'a1',
                  explicit: false,
                  title: 'Adult ASMR Collection',
                ),
                _entity('album', 'a2', explicit: false, title: 'Clean'),
                {
                  ..._entity('track', 't1', explicit: false),
                  'title': 'Hentai Nights',
                },
              ],
            },
          ],
          extensionKey: 'tag@alpha',
          gate: gate,
        ))
          for (final e in shelf.entities) e.id,
      ];
      expect(ids((nsfwAllowed: false, isKids: false)), ['a2']);
      expect(ids((nsfwAllowed: true, isKids: false)), [
        'a1',
        'a2',
        't1',
      ]);
      // Detail tracks with an adult signal drop while shut.
      final requested = EchoCatalogEntity(
        extensionKey: 'tag@alpha',
        kind: EchoCatalogKind.album,
        id: 'alb',
        title: 'Album',
        explicitState: EchoExplicitState.clean,
        payload: const {'id': 'alb', 'isExplicit': false},
      );
      final detail = mapEchoCatalogDetail(
        {
          'entity': _entity('album', 'alb', explicit: false),
          'tracks': [
            {..._trackMap('x1'), 'title': 'Erotic ASMR'},
            _trackMap('x2'),
          ],
          'shelves': const [],
        },
        requested: requested,
        gate: (nsfwAllowed: false, isKids: false),
      );
      expect(detail!.tracks.map((t) => t.id), ['x2']);
    });

    test('adult album/seed propagates; seed album signal; dedupe', () {
      EchoCatalogEntity album(String title) => EchoCatalogEntity(
        extensionKey: 'tag@alpha',
        kind: EchoCatalogKind.album,
        id: 'alb',
        title: title,
        explicitState: EchoExplicitState.clean,
        payload: const {'id': 'alb', 'isExplicit': false},
      );
      Map<String, dynamic> detailRaw() => {
        'entity': _entity('album', 'alb', explicit: false),
        'tracks': [_trackMap('d1')],
        'shelves': [
          {
            'id': 'more',
            'title': 'More',
            'entities': [
              _entity('album', 'alb', explicit: false),
              _entity('track', 'd1', explicit: false),
              _entity('album', 'other', explicit: false),
            ],
          },
        ],
      };
      // Adult-signalled album: refused whole while shut even
      // though the refreshed header looks clean; tracks
      // inherit explicit while open.
      expect(
        mapEchoCatalogDetail(
          detailRaw(),
          requested: album('Adult ASMR Collection'),
          gate: (nsfwAllowed: false, isKids: false),
        ),
        isNull,
      );
      final open = mapEchoCatalogDetail(
        detailRaw(),
        requested: album('Adult ASMR Collection'),
        gate: (nsfwAllowed: true, isKids: false),
      );
      expect(open!.tracks.every((t) => t.isExplicit), isTrue);
      // Detail shelves dedupe against header + tracks.
      final clean = mapEchoCatalogDetail(
        detailRaw(),
        requested: album('Clean'),
        gate: (nsfwAllowed: false, isKids: false),
      );
      expect(
        clean!.shelves.single.entities.map((e) => e.id),
        ['other'],
      );
      // Radio seed from an adult-signalled album: the seed
      // itself is gated, and its radio inherits explicit.
      final seed = echoTrackSeedEntity(
        const EchoTrack(
          extensionKey: 'tag@alpha',
          id: 't9',
          title: 'Clean Song',
          album: 'Hentai Nights',
          trackJson: {'id': 't9', 'isExplicit': false},
        ),
      )!;
      expect(seed.hasAdultSignal, isTrue);
      expect(
        seed.allowedUnder((nsfwAllowed: false, isKids: false)),
        isFalse,
      );
      Map<String, dynamic> radioRaw() => {
        'entity': _entity('radio', 'radio-1'),
        'tracks': [_trackMap('r1')],
        'shelves': const [],
      };
      expect(
        mapEchoCatalogDetail(
          radioRaw(),
          requested: seed,
          gate: (nsfwAllowed: false, isKids: false),
          radioSeed: true,
        ),
        isNull,
      );
      final radio = mapEchoCatalogDetail(
        radioRaw(),
        requested: seed,
        gate: (nsfwAllowed: true, isKids: false),
        radioSeed: true,
      );
      expect(radio!.tracks.every((t) => t.isExplicit), isTrue);
    });

    test('context opensTo: opening same profile only', () {
      EchoContextSnapshot snap({
        String viewer = 'owner:p1',
        String profile = 'p1',
        bool identity = true,
        bool kids = false,
        bool guest = false,
        bool incognito = false,
        bool nsfw = false,
      }) => EchoContextSnapshot(
        viewerIdentity: viewer,
        sourceProfileId: profile,
        identityLoaded: identity,
        isKids: kids,
        isGuest: guest,
        incognito: incognito,
        nsfwAllowed: nsfw,
      );
      // Opening legs, same profile.
      expect(snap(nsfw: false).opensTo(snap(nsfw: true)), isTrue);
      expect(snap(guest: true).opensTo(snap()), isTrue);
      expect(snap(identity: false).opensTo(snap()), isTrue);
      expect(
        snap(identity: false).opensTo(snap(kids: true)),
        isTrue,
      );
      expect(snap(kids: true).opensTo(snap()), isTrue);
      // Closing / lateral / other profile: never opening.
      expect(snap(nsfw: true).opensTo(snap()), isFalse);
      expect(snap().opensTo(snap(guest: true)), isFalse);
      expect(snap().opensTo(snap(incognito: true)), isFalse);
      expect(
        snap(incognito: true).opensTo(snap()),
        isFalse,
      );
      expect(
        snap(nsfw: false).opensTo(
          snap(profile: 'p2', nsfw: true),
        ),
        isFalse,
      );
      expect(snap().opensTo(snap(profile: 'p2')), isFalse);
      expect(snap().opensTo(snap()), isFalse);
      // Mixed open + close is not opening.
      expect(
        snap(guest: true, nsfw: true).opensTo(snap()),
        isFalse,
      );
      // Alias identity: same effective bucket (`default`)
      // but a different actual viewer is a profile/account
      // switch — never same, never opening, even when the
      // flags move in the opening direction (Kids ->
      // adult, guest -> signed in, 18+ gate opens).
      final primary = snap(viewer: 'acct-a:default', profile: 'default');
      final usesPrimary = snap(viewer: 'acct-a:p2', profile: 'default');
      expect(primary.sameAs(usesPrimary), isFalse);
      expect(usesPrimary.sameAs(primary), isFalse);
      expect(
        snap(
          viewer: 'acct-a:kids',
          profile: 'default',
          kids: true,
        ).opensTo(snap(viewer: 'acct-a:default', profile: 'default', nsfw: true)),
        isFalse,
      );
      expect(
        snap(
          viewer: 'local:__device_guest__',
          profile: 'default',
          guest: true,
        ).opensTo(primary),
        isFalse,
      );
      expect(
        primary.sameAs(snap(viewer: 'acct-b:default', profile: 'default')),
        isFalse,
      );
      expect(
        snap(viewer: 'acct-b:default', profile: 'default', nsfw: false)
            .opensTo(snap(viewer: 'acct-a:default', profile: 'default', nsfw: true)),
        isFalse,
      );
      // Same viewer, bucket flip (uses-primary toggled):
      // clears, never opening.
      expect(
        usesPrimary.opensTo(
          snap(viewer: 'acct-a:p2', profile: 'p2', nsfw: true),
        ),
        isFalse,
      );
    });

    test('payload invalid fails whole; depth checked pre-encode', () {
      Map<String, dynamic>? bind(Object? raw) =>
          bindEchoPayload(raw, id: 'x', explicit: false);
      expect(bind({'id': 'x', 'ok': [1, 'a', null]}), isNotNull);
      // Nested invalid nodes are not nulled into validity.
      expect(bind({'id': 'x', 'bad': {1: 'non-string key'}}), isNull);
      expect(bind({'id': 'x', 'bad': double.nan}), isNull);
      expect(bind({'id': 'x', 'bad': Object()}), isNull);
      // Over-depth nesting fails (and cannot overflow encode).
      Object deep = 'leaf';
      for (var i = 0; i < 40; i++) {
        deep = [deep];
      }
      expect(bind({'id': 'x', 'deep': deep}), isNull);
      // Cyclic payload fails instead of looping in encode.
      final cyclic = <String, dynamic>{'id': 'x'};
      cyclic['self'] = cyclic;
      expect(bind(cyclic), isNull);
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
    var searchDelay = Duration.zero;
    var mutateRecordOnInstall = false;
    var mutateVersionOnInstall = false;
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
          if (mutateRecordOnInstall || mutateVersionOnInstall) {
            // Simulate a concurrent record update landing
            // while the extension loads.
            final box = Hive.box<dynamic>(EchoManager.boxName);
            for (final k in box.keys) {
              final raw = box.get(k);
              if (raw is Map && raw['installed'] is Map) {
                final map = Map<String, dynamic>.from(raw);
                final installed = Map<String, dynamic>.from(
                  map['installed'] as Map,
                );
                final record = Map<String, dynamic>.from(
                  installed['alpha'] as Map,
                );
                if (mutateVersionOnInstall) {
                  record['version'] = 'concurrent-version';
                } else {
                  record['author'] = 'concurrent';
                }
                installed['alpha'] = record;
                map['installed'] = installed;
                await box.put(k, map);
              }
            }
          }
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
          if (searchDelay > Duration.zero) {
            await Future<void>.delayed(searchDelay);
          }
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
      searchDelay = Duration.zero;
      mutateRecordOnInstall = false;
      mutateVersionOnInstall = false;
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

    test(
        'alias identity production: usesPrimary/guest/kids/account '
        'switch clears, never same or opening', () async {
      if (!Hive.isBoxOpen(ProfileSources.boxName)) {
        await Hive.openBox<dynamic>(ProfileSources.boxName);
      }
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      var active = 'default';
      var owner = 'acct-a';
      var dataId = 'default';
      // Real ProfileSources: p2/kids use the primary list by
      // default, guest reads the primary bucket — all alias
      // onto effective `default`.
      final profiles = ProfileSources(activeProfileId: () => active);
      nsfwToggle = true;
      final alias = EchoManager(
        dio: Dio(),
        profiles: profiles,
        viewerIdentity: () => '$owner:$dataId',
        nsfwAllowed: () => nsfwToggle,
        identityLoaded: () => identityLoaded,
        isKids: () => isKids,
        isGuest: () => isGuest,
        incognito: () => incognito,
        service: manager.service,
        androidSupported: true,
      );
      addTearDown(alias.dispose);

      final primary = alias.captureContext();
      expect(primary.sourceProfileId, 'default');
      expect(primary.viewerIdentity, 'acct-a:default');

      // uses-primary adult: same bucket, different viewer.
      active = 'p2';
      dataId = 'p2';
      final usesPrimary = alias.captureContext();
      expect(usesPrimary.sourceProfileId, 'default');
      expect(primary.sameAs(usesPrimary), isFalse);
      expect(usesPrimary.opensTo(primary), isFalse);
      expect(alias.contextStillValid(primary), isFalse);

      // Kids uses-primary -> adult primary: flags open, the
      // viewer changed, so no auto-reload.
      active = 'kids';
      dataId = 'kids';
      isKids = true;
      final kids = alias.captureContext();
      expect(kids.sourceProfileId, 'default');
      active = 'default';
      dataId = 'default';
      isKids = false;
      final adult = alias.captureContext();
      expect(kids.sameAs(adult), isFalse);
      expect(kids.opensTo(adult), isFalse);

      // Guest bucket -> signed-in default.
      active = '$kGuestProfileId';
      owner = 'local';
      dataId = '$kGuestProfileId';
      isGuest = true;
      final guest = alias.captureContext();
      expect(guest.sourceProfileId, 'default');
      active = 'default';
      owner = 'acct-a';
      dataId = 'default';
      isGuest = false;
      final signedIn = alias.captureContext();
      expect(guest.sameAs(signedIn), isFalse);
      expect(guest.opensTo(signedIn), isFalse);

      // Account A default -> account B default.
      owner = 'acct-b';
      final otherAccount = alias.captureContext();
      expect(otherAccount.sourceProfileId, 'default');
      expect(signedIn.sameAs(otherAccount), isFalse);
      expect(signedIn.opensTo(otherAccount), isFalse);
      expect(alias.contextStillValid(signedIn), isFalse);

      // Control: same viewer, 18+ gate opening still opens.
      nsfwToggle = false;
      final shut = alias.captureContext();
      nsfwToggle = true;
      final open = alias.captureContext();
      expect(shut.opensTo(open), isTrue);
      expect(open.sameAs(alias.captureContext()), isTrue);
    });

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

    test('search context flip + newer search discard stale', () async {
      await addEnableKey();
      searchDelay = const Duration(milliseconds: 60);
      final pending = manager.search('x');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      incognito = true;
      expect(await pending, isEmpty);
      incognito = false;
      // Overlapping searches: the older is superseded.
      final first = manager.search('x');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      searchDelay = Duration.zero;
      final second = manager.search('x');
      expect(await second, hasLength(1));
      expect(await first, isEmpty);
    });

    test('unknown-explicit fails closed pre-identity', () async {
      final key = await addEnableKey();
      searchExplicitUnknown = true;
      identityLoaded = false;
      expect(await manager.search('x'), isEmpty);
      final track = EchoTrack(
        extensionKey: key,
        id: 's1',
        title: 'Song',
        explicitUnknown: true,
        trackJson: const {'id': 's1'},
      );
      expect(
        manager.isTrackPlayable(track, manager.currentProfileId),
        isFalse,
      );
      await expectLater(
        manager.resolveStreams(track),
        throwsA(isA<EchoInstallException>()),
      );
      identityLoaded = true;
      expect(await manager.search('x'), hasLength(1));
    });

    test('capability merge preserves concurrent record fields',
        () async {
      final key = await addEnableKey();
      // Strip a capability as a pre-recording record would
      // look, then load through a fresh manager (the first
      // manager already holds the artifact loaded).
      final box = Hive.box<dynamic>(EchoManager.boxName);
      final repoKey = manager.repos.single.key;
      final map = Map<String, dynamic>.from(box.get(repoKey) as Map);
      final installed = Map<String, dynamic>.from(
        map['installed'] as Map,
      );
      final record = Map<String, dynamic>.from(
        installed['alpha'] as Map,
      );
      record.remove('hasHomeFeed');
      installed['alpha'] = record;
      map['installed'] = installed;
      await box.put(repoKey, map);
      mutateRecordOnInstall = true;
      final fresh = EchoManager(
        dio: Dio(),
        nsfwAllowed: () => nsfwToggle,
        identityLoaded: () => identityLoaded,
        isKids: () => isKids,
        isGuest: () => isGuest,
        incognito: () => incognito,
        service: manager.service,
        androidSupported: true,
      );
      addTearDown(fresh.dispose);
      await fresh.homeFeed(key);
      final after = fresh.repos.single.installed['alpha']!;
      expect(after['hasHomeFeed'], isTrue);
      expect(after['author'], 'concurrent');
    });

    test('playQueue claims synchronously; stop during claim wins',
        () async {
      final key = await addEnableKey();
      EchoTrack track(String id) => EchoTrack(
        extensionKey: key,
        id: id,
        title: 'Song $id',
        trackJson: {'id': id, 'isExplicit': false},
      );
      final otherBackend = _FakeBackend()
        ..stopDelay = const Duration(milliseconds: 80);
      final other = EchoPlayer(manager: manager, backend: otherBackend);
      addTearDown(other.dispose);
      await other.playQueue([track('a')], 0);
      expect(other.isPlaying, isTrue);
      // Claim is synchronous: current/active flip before the
      // previous player's stop completes.
      final pending = player.playQueue([track('b')], 0);
      expect(player.current?.id, 'b');
      expect(EchoPlayer.activeInstance, same(player));
      await player.stop();
      await pending;
      expect(player.current, isNull);
      expect(backend.opened, isEmpty);
    });

    testWidgets(
        'detail title hidden when cleared; reloads when gate opens',
        (t) async {
      final key = await t.runAsync(addEnableKey);
      nsfwToggle = true;
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoPlayer>(player);
      addTearDown(() async => sl.reset());
      final entity = EchoCatalogEntity(
        extensionKey: key!,
        kind: EchoCatalogKind.album,
        id: 'secret-album',
        title: 'Secret Album',
        explicitState: EchoExplicitState.explicit,
        payload: const {'id': 'secret-album', 'isExplicit': true},
      );
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: EchoCatalogDetailScreen(entity: entity),
        ),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      expect(find.text('secret-album'), findsWidgets);
      // Gate closes: state clears and the title goes with it.
      nsfwToggle = false;
      manager.handleGateContextChanged();
      await t.pump();
      expect(find.text('secret-album'), findsNothing);
      expect(find.text('Secret Album'), findsNothing);
      // Gate reopens: the cleared detail reloads itself.
      nsfwToggle = true;
      manager.handleGateContextChanged();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      expect(find.text('secret-album'), findsWidgets);
    });

    testWidgets('TV mini-bar slider cannot take D-pad focus', (t) async {
      final key = await t.runAsync(addEnableKey);
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoPlayer>(player);
      addTearDown(() async => sl.reset());
      final track = EchoTrack(
        extensionKey: key!,
        id: 's1',
        title: 'Song',
        trackJson: const {'id': 's1', 'isExplicit': false},
      );
      await t.runAsync(() => player.playQueue([track], 0));
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 30));
      await t.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(bottomNavigationBar: EchoMiniBar()),
        ),
      );
      await t.pump();
      expect(find.byType(Slider), findsOneWidget);
      final focus = t.widget<Focus>(
        find.ancestor(
          of: find.byType(Slider),
          matching: find.byType(Focus),
        ).first,
      );
      expect(focus.canRequestFocus, isFalse);
      expect(focus.skipTraversal, isTrue);
    });

    testWidgets(
        'mini-bar drag dies on unmount: no seek, no stale repaint',
        (t) async {
      final key = await t.runAsync(addEnableKey);
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoPlayer>(player);
      addTearDown(() async => sl.reset());
      final track = EchoTrack(
        extensionKey: key!,
        id: 's1',
        title: 'Song',
        trackJson: const {'id': 's1', 'isExplicit': false},
      );
      await t.runAsync(() => player.playQueue([track], 0));
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 30));
      await t.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(bottomNavigationBar: EchoMiniBar()),
        ),
      );
      await t.pump();
      expect(t.widget<Slider>(find.byType(Slider)).value, 30000);
      // Start scrubbing, then stop mid-drag: the bar (and
      // its slider) unmounts under the gesture.
      final gesture = await t.startGesture(
        t.getCenter(find.byType(Slider)),
      );
      await gesture.moveBy(const Offset(80, 0));
      await t.pump();
      expect(
        t.widget<Slider>(find.byType(Slider)).value,
        greaterThan(30000),
      );
      await t.runAsync(() => player.stop());
      await t.pump();
      expect(find.byType(Slider), findsNothing);
      await gesture.up();
      await t.pump();
      expect(t.takeException(), isNull);
      expect(backend.seeks, 0);
      // Same track again: position paints, not the stale
      // drag value from before the unmount.
      await t.runAsync(() => player.playQueue([track], 0));
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 30));
      await t.pump();
      expect(t.widget<Slider>(find.byType(Slider)).value, 30000);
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
      // Context reopening reloads the cleared catalog.
      isGuest = false;
      manager.handleGateContextChanged();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      expect(find.text('New'), findsOneWidget);
    });

    test('capability of old version never overlays new record',
        () async {
      final key = await addEnableKey();
      final box = Hive.box<dynamic>(EchoManager.boxName);
      final repoKey = manager.repos.single.key;
      final map = Map<String, dynamic>.from(box.get(repoKey) as Map);
      final installed = Map<String, dynamic>.from(
        map['installed'] as Map,
      );
      final record = Map<String, dynamic>.from(
        installed['alpha'] as Map,
      );
      record.remove('hasHomeFeed');
      installed['alpha'] = record;
      map['installed'] = installed;
      await box.put(repoKey, map);
      // A concurrent update replaces the record's version
      // while the old version loads: its capabilities must
      // not land on the new version's record.
      mutateVersionOnInstall = true;
      final fresh = EchoManager(
        dio: Dio(),
        nsfwAllowed: () => nsfwToggle,
        identityLoaded: () => identityLoaded,
        isKids: () => isKids,
        isGuest: () => isGuest,
        incognito: () => incognito,
        service: manager.service,
        androidSupported: true,
      );
      addTearDown(fresh.dispose);
      await fresh.homeFeed(key);
      final after = fresh.repos.single.installed['alpha']!;
      expect(after['version'], 'concurrent-version');
      expect(after['hasHomeFeed'], isNull);
      // The loaded mark is version-bound: the next use
      // loads the NEW version and learns its capabilities
      // instead of the old version's mark covering it
      // forever (hasHomeFeed would stay unknown and the
      // native registry would keep the old code).
      mutateVersionOnInstall = false;
      final installsBefore =
          channelCalls.where((c) => c == 'install').length;
      await fresh.homeFeed(key);
      expect(
        channelCalls.where((c) => c == 'install').length,
        installsBefore + 1,
      );
      final relearned = fresh.repos.single.installed['alpha']!;
      expect(relearned['version'], 'concurrent-version');
      expect(relearned['hasHomeFeed'], isTrue);
    });

    test('gated track never publishes to notification', () async {
      final key = await addEnableKey();
      final published = <String?>[];
      final watchedBackend = _FakeBackend();
      final watched = EchoPlayer(
        manager: manager,
        backend: watchedBackend,
        onPublish: (track, _) => published.add(track?.id),
      );
      addTearDown(watched.dispose);
      EchoTrack track(String id, {bool explicit = false}) =>
          EchoTrack(
            extensionKey: key,
            id: id,
            title: 'Song $id',
            isExplicit: explicit,
            fromCatalog: true,
            trackJson: {'id': id, 'isExplicit': explicit},
          );
      // Explicit while the gate is shut: error with no track
      // ever published, nothing opened.
      await watched.playQueue([track('exp', explicit: true)], 0);
      expect(published.whereType<String>(), isEmpty);
      expect(watched.state, EchoPlaybackState.error);
      expect(watched.current, isNull);
      expect(watchedBackend.opened, isEmpty);
      // Next into a gated track after the gate closes: the
      // gated title is never published either.
      nsfwToggle = true;
      await watched.playQueue(
        [track('clean'), track('exp', explicit: true)],
        0,
      );
      expect(watched.isPlaying, isTrue);
      published.clear();
      nsfwToggle = false;
      await watched.next();
      expect(published.whereType<String>(), isEmpty);
      expect(watched.current, isNull);
    });

    testWidgets(
        'playEchoTracks snapshot: flip during TTS yield aborts',
        (t) async {
      final key = await t.runAsync(addEnableKey);
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoPlayer>(player);
      addTearDown(() async => sl.reset());
      final track = EchoTrack(
        extensionKey: key!,
        id: 'clean-track',
        title: 'Clean',
        fromCatalog: true,
        trackJson: const {'id': 'clean-track', 'isExplicit': false},
      );
      late BuildContext ctx;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      // Context flips while TTS yields: queue captured under
      // the old context must not start under the new one.
      await t.runAsync(
        () => playEchoTracks(
          ctx,
          [track],
          0,
          ttsYield: () async => isGuest = true,
        ),
      );
      expect(player.current, isNull);
      expect(backend.opened, isEmpty);
      isGuest = false;
      await t.runAsync(
        () => playEchoTracks(
          ctx,
          [track],
          0,
          ttsYield: () async {},
        ),
      );
      expect(player.current?.id, 'clean-track');
    });

    testWidgets('incognito flip clears catalog, never reloads',
        (t) async {
      final key = await t.runAsync(addEnableKey);
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoPlayer>(player);
      addTearDown(() async => sl.reset());
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates:
              AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: EchoCatalogScreen(
            extensionKey: key!,
            extensionName: 'Alpha',
          ),
        ),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      expect(find.text('New'), findsOneWidget);
      final loads =
          channelCalls.where((c) => c == 'homeFeed').length;
      // Incognito is not an opening transition: clear and
      // stay cleared, no extension code runs again.
      incognito = true;
      IncognitoMode.notifier.value = true;
      await t.pump();
      expect(find.text('New'), findsNothing);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      expect(find.text('New'), findsNothing);
      expect(
        channelCalls.where((c) => c == 'homeFeed').length,
        loads,
      );
      incognito = false;
      IncognitoMode.notifier.value = false;
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      expect(
        channelCalls.where((c) => c == 'homeFeed').length,
        loads,
      );
    });

    testWidgets('TV detail terminal state autofocuses Back',
        (t) async {
      final key = await t.runAsync(addEnableKey);
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoPlayer>(player);
      addTearDown(() async => sl.reset());
      // Explicit detail while the gate is shut: load fails,
      // no content target exists, Back must take focus.
      final entity = EchoCatalogEntity(
        extensionKey: key!,
        kind: EchoCatalogKind.album,
        id: 'secret-album',
        title: 'Secret Album',
        explicitState: EchoExplicitState.explicit,
        payload: const {'id': 'secret-album', 'isExplicit': true},
      );
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates:
              AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: EchoCatalogDetailScreen(entity: entity),
        ),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
      expect(find.text('Secret Album'), findsNothing);
      expect(FocusManager.instance.primaryFocus, isNotNull);
      expect(
        FocusManager.instance.primaryFocus!.context?.widget,
        isA<Focus>(),
      );
    });

    test(
        'player bound to viewer, not alias bucket: switch '
        'window resume/next/resolve refused', () async {
      final key = await addEnableKey();
      if (!Hive.isBoxOpen(ProfileSources.boxName)) {
        await Hive.openBox<dynamic>(ProfileSources.boxName);
      }
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      var active = 'p2';
      var dataId = 'p2';
      // p2 uses the primary list: bucket aliases onto
      // `default`, the viewer does not.
      final profiles = ProfileSources(activeProfileId: () => active);
      final alias = EchoManager(
        dio: Dio(),
        profiles: profiles,
        viewerIdentity: () => 'acct-a:$dataId',
        nsfwAllowed: () => nsfwToggle,
        identityLoaded: () => identityLoaded,
        isKids: () => isKids,
        isGuest: () => isGuest,
        incognito: () => incognito,
        service: manager.service,
        androidSupported: true,
      );
      addTearDown(alias.dispose);
      final aliasBackend = _FakeBackend();
      final aliasPlayer = EchoPlayer(
        manager: alias,
        backend: aliasBackend,
      );
      addTearDown(aliasPlayer.dispose);
      EchoTrack track(String id) => EchoTrack(
        extensionKey: key,
        id: id,
        title: 'Song $id',
        trackJson: {'id': id, 'isExplicit': false},
      );
      expect(alias.currentProfileId, 'default');
      expect(alias.currentViewerIdentity, 'acct-a:p2');
      await aliasPlayer.playQueue([track('a'), track('b')], 0);
      expect(aliasPlayer.isPlaying, isTrue);
      await aliasPlayer.pause();
      expect(aliasPlayer.state, EchoPlaybackState.paused);

      // Switch window: the active viewer already flipped to
      // the primary profile, the context bump (and its stop
      // listener) has not landed yet. Bucket is still
      // `default` on both sides.
      active = 'default';
      dataId = 'default';
      expect(alias.currentProfileId, 'default');
      expect(
        alias.isTrackPlayable(
          track('a'),
          'default',
          viewerIdentity: 'acct-a:p2',
        ),
        isFalse,
      );
      await expectLater(
        alias.resolveStreams(
          track('a'),
          profileId: 'default',
          viewerIdentity: 'acct-a:p2',
        ),
        throwsA(isA<EchoInstallException>()),
      );
      await aliasPlayer.resume();
      expect(aliasPlayer.current, isNull);
      expect(aliasPlayer.state, EchoPlaybackState.idle);
      expect(aliasBackend.opened, hasLength(1));

      // Seek in the same window is refused the same way.
      active = 'p2';
      dataId = 'p2';
      await aliasPlayer.playQueue([track('a')], 0);
      await aliasPlayer.pause();
      active = 'default';
      dataId = 'default';
      await aliasPlayer.seek(const Duration(seconds: 30));
      expect(aliasBackend.seeks, 0);
      expect(aliasPlayer.current, isNull);
      expect(aliasPlayer.state, EchoPlaybackState.idle);
    });

    testWidgets('mini-bar drag does not leak onto next track',
        (t) async {
      final key = await t.runAsync(addEnableKey);
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoPlayer>(player);
      addTearDown(() async => sl.reset());
      EchoTrack track(String id) => EchoTrack(
        extensionKey: key!,
        id: id,
        title: 'Song $id',
        fromCatalog: true,
        trackJson: {'id': id, 'isExplicit': false},
      );
      await t.runAsync(() => player.playQueue([track('a')], 0));
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 30));
      await t.pumpWidget(
        const MaterialApp(
          localizationsDelegates:
              AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(bottomNavigationBar: EchoMiniBar()),
        ),
      );
      await t.pump();
      expect(find.byType(Slider), findsOneWidget);
      // Start scrubbing far right, hold the drag, then the
      // track changes to a much shorter one mid-drag.
      final gesture = await t.startGesture(
        t.getCenter(find.byType(Slider)),
      );
      await gesture.moveBy(const Offset(240, 0));
      await t.pump();
      await t.runAsync(() => player.playQueue([track('b')], 0));
      backend.durationCtrl.add(const Duration(seconds: 10));
      backend.positionCtrl.add(Duration.zero);
      await t.pump();
      final slider = t.widget<Slider>(find.byType(Slider));
      expect(slider.value, lessThanOrEqualTo(slider.max));
      // The finger keeps moving AFTER the track change: the
      // rebuilt slider must not rebind the same gesture onto
      // the new track (R78 review LOW) — no scrub paint, and
      // release must not seek it.
      await gesture.moveBy(const Offset(-120, 0));
      await t.pump();
      expect(t.widget<Slider>(find.byType(Slider)).value, 0);
      await gesture.up();
      await t.pump();
      // The stale drag never seeks the new track.
      expect(backend.seeks, 0);
      // A genuinely new drag on the new track still seeks:
      // the dead-drag tombstone clears on release/start.
      final gesture2 = await t.startGesture(
        t.getCenter(find.byType(Slider)),
      );
      await gesture2.moveBy(const Offset(60, 0));
      await t.pump();
      await gesture2.up();
      await t.pump();
      expect(backend.seeks, 1);
    });
  });
}
