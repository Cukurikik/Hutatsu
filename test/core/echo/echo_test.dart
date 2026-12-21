// Ronde 59: Echo music extensions. Every fixture is invented
// here — no real Echo extension, APK or track is downloaded,
// executed or played. Transport is a fake Dio adapter, the
// native bridge is a fake channel, the APK bytes are a fake
// zip, and the audio backend is a fake.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/dexgate/dex_install.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/echo/echo_extension_service.dart';
import 'package:hutatsu/core/echo/echo_index.dart';
import 'package:hutatsu/core/echo/echo_lyrics.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_repo_url.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _indexUrl =
    'https://raw.githubusercontent.com/Fixture/echo-extensions/main/echo_extensions.json';
const _signer =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

Map<String, dynamic> _entry(
  String id,
  String type, {
  String? name,
  String? subtitle,
  String? updateUrl,
}) => {
  'id': id,
  'type': type,
  'name': name ?? id,
  'subtitle': subtitle ?? 'Fixture $id',
  'iconUrl': 'https://cdn.example.test/$id.png',
  'url': 'https://example.test/$id',
  'updateUrl':
      updateUrl ?? 'https://api.github.com/repos/fixture/echo-$id/releases',
};

List<dynamic> _indexJson() => [
  _entry('alpha', 'music', name: 'Alpha Music'),
  _entry('beta', 'music', name: 'Beta Music'),
  _entry('asmrone', 'music', name: 'ASMR One'),
  _entry('lrclib', 'lyrics'),
  _entry('lastfm', 'tracker'),
  _entry('downloader', 'misc'),
  _entry('torrentio', 'music'),
  _entry('iptv-org', 'music'),
  _entry('echo_combine', 'music'),
  _entry('alpha', 'music', name: 'Alpha Dupe'),
  {'id': 'broken', 'name': 'Broken'},
  'not-a-map',
  // Slim shape: no type/url, offered as music, manifest gates.
  {
    'id': 'slim',
    'name': 'Slim',
    'updateUrl': 'https://api.github.com/repos/fixture/echo-slim/releases',
  },
];

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ({int status, String body}) Function(Uri url) handler;
  final List<Uri> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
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

({int status, String body}) _ok(String body) => (status: 200, body: body);

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  var plays = 0;
  var pauses = 0;
  var stops = 0;
  var seeks = 0;
  var playDelay = Duration.zero;
  var pauseDelay = Duration.zero;
  final Set<String> failOpenUrls = {};
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {
    if (failOpenUrls.contains(stream.url)) {
      throw StateError('open failed');
    }
    opened.add(stream.url);
  }

  @override
  Future<void> play() async {
    if (playDelay > Duration.zero) {
      await Future<void>.delayed(playDelay);
    }
    plays++;
  }

  @override
  Future<void> pause() async {
    if (pauseDelay > Duration.zero) {
      await Future<void>.delayed(pauseDelay);
    }
    pauses++;
  }

  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> seek(Duration position) async => seeks++;
  @override
  Future<void> setRate(double rate) async {}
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

  final List<String> eqChains = [];

  @override
  Future<void> setEqChain(String chain) async => eqChains.add(chain);
  @override
  Future<void> setVolume(double volume) async {}
}

void main() {
  group('index parse + filtering', () {
    test('music and lyrics register; other types counted', () {
      final parsed = parseEchoIndex(_indexJson());
      expect(parsed.extensions.map((e) => e.id), [
        'alpha',
        'beta',
        'asmrone',
        'lrclib',
        'slim',
      ]);
      expect(
        parsed.extensions.firstWhere((e) => e.id == 'lrclib').isLyrics,
        isTrue,
      );
      expect(parsed.filteredCounts['lyrics'], isNull);
      expect(parsed.filteredCounts['tracker'], 1);
      expect(parsed.filteredCounts['misc'], 1);
      expect(parsed.filteredCounts['nonMusic'], 3);
      expect(parsed.filteredCounts['duplicate'], 1);
      expect(parsed.filteredCounts['invalid'], 2);
    });

    test('non-array throws; empty array is empty', () {
      expect(
        () => parseEchoIndex({'id': 'x'}),
        throwsA(isA<EchoFormatException>()),
      );
      expect(parseEchoIndex(const []).extensions, isEmpty);
    });

    test('adult signal flags nsfw; plain music does not', () {
      final parsed = parseEchoIndex(_indexJson());
      expect(
        parsed.extensions.firstWhere((e) => e.id == 'asmrone').isNsfw,
        isTrue,
      );
      expect(
        parsed.extensions.firstWhere((e) => e.id == 'alpha').isNsfw,
        isFalse,
      );
    });

    test('case-variant duplicate and non-music variant are filtered', () {
      final parsed = parseEchoIndex([
        _entry('Alpha', 'music'),
        _entry('alpha', 'music'),
        _entry('torrentio2', 'music'),
        _entry('echo-combine', 'music'),
        _entry('anidb-2', 'music'),
      ]);
      expect(parsed.extensions.map((e) => e.id), ['Alpha']);
      expect(parsed.filteredCounts['duplicate'], 1);
      expect(parsed.filteredCounts['nonMusic'], 3);
    });

    test('bad updateUrl drops one entry; cap counts overflow', () {
      final parsed = parseEchoIndex([
        _entry('alpha', 'music'),
        _entry('http1', 'music', updateUrl: 'http://example.test/x'),
        _entry('lan1', 'music', updateUrl: 'https://127.0.0.1/x'),
      ]);
      expect(parsed.extensions.map((e) => e.id), ['alpha']);
      final many = parseEchoIndex([
        for (var i = 0; i < echoMaxIndexEntries + 5; i++)
          _entry('ext$i', 'music'),
      ]);
      expect(many.extensions, hasLength(echoMaxIndexEntries));
      expect(many.filteredCounts['overflow'], 5);
    });
  });

  group('mode isolation', () {
    test('echo source ids never match a content mode', () {
      for (final mode in ContentMode.values) {
        expect(
          sourceIdMatchesContentMode(
            const SourceId('echo:tag@alpha'),
            mode,
          ),
          isFalse,
          reason: '$mode',
        );
      }
    });
  });

  group('repo url key', () {
    test('spellings key alike; distinct indexes never merge', () {
      const a =
          'https://raw.githubusercontent.com/Fixture/Echo-Extensions/main/echo_extensions.json';
      expect(
        echoRepoUrlKey(a),
        echoRepoUrlKey(
          'http://RAW.GITHUBUSERCONTENT.COM/fixture/echo-extensions/refs/heads/main/echo_extensions.json?x=1#y',
        ),
      );
      expect(
        echoRepoUrlKey(a),
        isNot(
          echoRepoUrlKey(
            'https://raw.githubusercontent.com/fixture/echo-extensions/main/other.json',
          ),
        ),
      );
      expect(echoRepoTag(echoRepoUrlKey(a)), hasLength(16));
    });
  });

  group('track + stream mapping', () {
    test('invalid tracks drop per entry; video dropped; dedupe', () {
      final tracks = mapEchoTracks([
        {
          'id': 't1',
          'title': 'Song One',
          'type': 'Song',
          'artists': ['Artist A'],
          'album': 'Album',
          'durationMs': 123000,
          'coverUrl': 'https://cdn.example.test/c.jpg',
          'isExplicit': true,
          'track': {'id': 't1', 'extras': {}},
        },
        {'id': 't1', 'title': 'Dupe', 'type': 'Song', 'track': {}},
        {'id': 'v1', 'title': 'Video', 'type': 'Video', 'track': {}},
        {'id': 'v2', 'title': 'Video2', 'type': 'HorizontalVideo'},
        {'id': '', 'title': 'No id'},
        {'id': 't2', 'title': 'Song Two', 'type': 'Song', 'track': {}},
      ], extensionKey: 'tag@alpha');
      expect(tracks.map((t) => t.id), ['t1', 't2']);
      expect(tracks.first.artistLine, 'Artist A');
      expect(tracks.first.durationMs, 123000);
      expect(tracks.first.isExplicit, isTrue);
    });

    test('only public-https Progressive/HLS streams survive', () {
      final streams = mapEchoStreams([
        {'url': 'https://cdn.example.test/a.mp3', 'kind': 'Progressive'},
        {'url': 'https://cdn.example.test/b.m3u8', 'kind': 'HLS'},
        {'url': 'http://cdn.example.test/c.mp3', 'kind': 'Progressive'},
        {'url': 'https://127.0.0.1/d.mp3', 'kind': 'Progressive'},
        {'url': 'magnet:?xt=urn:btih:abc', 'kind': 'Progressive'},
        {'url': 'file:///etc/passwd', 'kind': 'Progressive'},
        {'url': 'https://cdn.example.test/e.mpd', 'kind': 'DASH'},
        {'url': 'https://cdn.example.test/f.bin', 'kind': 'Raw'},
        {
          'url': 'https://cdn.example.test/g.mp4',
          'kind': 'Progressive',
          'isVideo': true,
        },
        {'url': 'https://cdn.example.test/a.mp3', 'kind': 'Progressive'},
      ]);
      expect(streams.map((s) => s.url), [
        'https://cdn.example.test/a.mp3',
        'https://cdn.example.test/b.m3u8',
      ]);
      expect(streams.last.isHls, isTrue);
    });

    test('header CRLF and bad names are dropped, good kept', () {
      final streams = mapEchoStreams([
        {
          'url': 'https://cdn.example.test/a.mp3',
          'kind': 'Progressive',
          'headers': {
            'Referer': 'https://example.test/',
            'X-Evil': 'ok\r\nInjected: 1',
            'Bad Name': 'x',
          },
        },
      ]);
      expect(streams.single.headers, {'Referer': 'https://example.test/'});
    });
  });

  group('manager + install gate + playback', () {
    late Directory tempDir;
    late _FakeAdapter adapter;
    late EchoManager manager;
    late _FakeBackend backend;
    late EchoPlayer player;
    var nsfwAllowed = false;
    var indexOverride = _indexJson();
    var apkBytes = <int>[0x50, 0x4b, 0x03, 0x04, 1, 2, 3, 4];
    var releaseDigest = '';
    var channelHasSearch = true;
    var channelHasTrack = true;
    var confirmAnswer = true;
    var explicitFirst = false;
    var resolveDelay = Duration.zero;
    var channelVersionCode = 7;
    var twoStreams = false;
    final channelCalls = <String>[];
    final channelArgs = <Map<String, Object?>>[];
    final published = <EchoPlaybackState>[];
    final confirmReasons = <DexTrustReason>[];

    Future<Object?> fakeChannel(
      String method,
      Map<String, Object?> args,
    ) async {
      channelCalls.add(method);
      channelArgs.add(args);
      switch (method) {
        case 'apkTrustInfo':
          return {
            'packageName': 'fixture.echo',
            'versionCode': channelVersionCode,
            'signers': [_signer],
            'permissions': <String>[],
          };
        case 'install':
          return {
            'version': '1.0.0',
            'name': 'Fixture',
            'author': 'Fixture',
            'className': 'fixture.Client',
            'hasSearch': channelHasSearch,
            'hasTrack': channelHasTrack,
            'needsLogin': false,
            'hasLyrics': true,
          };
        case 'search':
          final key = '${args['artifactKey']}';
          if (key.endsWith('@beta')) throw StateError('boom');
          return [
            {
              'id': 't1',
              'title': 'Song One',
              'type': 'Song',
              'artists': ['Artist A'],
              'durationMs': 1000,
              'isExplicit': explicitFirst,
              'track': {'id': 't1'},
            },
            {
              'id': 't2',
              'title': 'Song Two',
              'type': 'Song',
              'artists': ['Artist B'],
              'durationMs': 1000,
              'track': {'id': 't2'},
            },
          ];
        case 'lyrics':
          return {
            'id': 'l1',
            'title': 'Song One',
            'kind': 'WordByWord',
            'lines': [
              {
                'text': 'hello world',
                'startMs': 0,
                'endMs': 1000,
                'words': [
                  {'text': 'hello', 'startMs': 0, 'endMs': 500},
                  {'text': 'world', 'startMs': 500, 'endMs': 1000},
                ],
              },
              {'text': 'second line', 'startMs': 1000, 'endMs': 2000},
            ],
          };
        case 'resolve':
          if (resolveDelay > Duration.zero) {
            await Future<void>.delayed(resolveDelay);
          }
          final track = args['track'] as Map;
          return [
            {
              'url': 'https://cdn.example.test/${track['id']}.mp3',
              'kind': 'Progressive',
              'headers': <String, String>{},
            },
            if (twoStreams)
              {
                'url': 'https://cdn.example.test/${track['id']}-alt.mp3',
                'kind': 'Progressive',
                'headers': <String, String>{},
              },
          ];
        default:
          return null;
      }
    }

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('echo_test');
      Hive.init(tempDir.path);
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
      nsfwAllowed = false;
      indexOverride = _indexJson();
      apkBytes = [0x50, 0x4b, 0x03, 0x04, 1, 2, 3, 4];
      releaseDigest = '';
      channelHasSearch = true;
      channelHasTrack = true;
      confirmAnswer = true;
      explicitFirst = false;
      resolveDelay = Duration.zero;
      channelVersionCode = 7;
      twoStreams = false;
      channelCalls.clear();
      channelArgs.clear();
      published.clear();
      confirmReasons.clear();
      adapter = _FakeAdapter((url) {
        if (url.toString() == _indexUrl) {
          return _ok(jsonEncode(indexOverride));
        }
        if (url.host == 'api.github.com' &&
            url.path.endsWith('/releases/latest')) {
          return _ok(
            jsonEncode({
              'tag_name': 'v1',
              'assets': [
                {
                  'name': 'fixture.eapk',
                  'browser_download_url':
                      'https://cdn.example.test/fixture.eapk',
                  if (releaseDigest.isNotEmpty) 'digest': releaseDigest,
                },
              ],
            }),
          );
        }
        return (status: 404, body: 'not found');
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final pinBox = await Hive.openBox<dynamic>(
        'echo_test_pins_${DateTime.now().microsecondsSinceEpoch}',
      );
      final service = EchoExtensionService(
        dio: dio,
        apkDirectory: Directory('${tempDir.path}/echo-apks'),
        pinStore: DexTrustPinStore(box: pinBox),
        downloader: (url, savePath) async {
          await File(savePath).writeAsBytes(apkBytes);
        },
        channelOverride: fakeChannel,
      );
      manager = EchoManager(
        dio: dio,
        nsfwAllowed: () => nsfwAllowed,
        identityLoaded: () => true,
        service: service,
        androidSupported: true,
      );
      await manager.init();
      await Hive.box<dynamic>(EchoManager.boxName).clear();
      backend = _FakeBackend();
      player = EchoPlayer(
        manager: manager,
        backend: backend,
        onPublish: (track, state) => published.add(state),
      );
    });

    tearDown(() async {
      player.dispose();
      manager.dispose();
    });

    Future<EchoRepo> addAndEnable(String extId) async {
      final repo = await manager.addRepo(_indexUrl);
      await manager.setExtensionEnabled(
        repo.key,
        extId,
        true,
        confirm: (challenge) async {
          confirmReasons.add(challenge.reason);
          return confirmAnswer;
        },
      );
      return manager.repos.single;
    }

    test('add fetches index only, enables nothing, counts filtered', () async {
      final repo = await manager.addRepo(_indexUrl);
      expect(adapter.requests, hasLength(1));
      expect(repo.extensions.map((e) => e.id), contains('alpha'));
      expect(repo.filteredCounts['lyrics'], isNull);
      expect(manager.activeExtensions, isEmpty);
      expect(channelCalls, isEmpty);
    });

    test('duplicate spellings are one repo, no second fetch', () async {
      await manager.addRepo(_indexUrl);
      await manager.addRepo(
        'http://RAW.GITHUBUSERCONTENT.COM/fixture/echo-extensions/refs/heads/main/echo_extensions.json?x=1',
      );
      expect(manager.repos, hasLength(1));
      expect(adapter.requests, hasLength(1));
    });

    test('lyrics-only index registers lyrics extensions', () async {
      indexOverride = [_entry('lrclib', 'lyrics')];
      final repo = await manager.addRepo(_indexUrl);
      expect(repo.extensions.single.isLyrics, isTrue);
      expect(manager.activeExtensions, isEmpty);
      expect(manager.activeLyricsExtensions, isEmpty);
    });

    test('http add is rejected with zero requests', () async {
      await expectLater(
        manager.addRepo('http://example.test/echo_extensions.json'),
        throwsA(isA<EchoInstallException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('enable installs through TOFU confirm; search + play', () async {
      final repo = await addAndEnable('alpha');
      expect(confirmReasons, [DexTrustReason.firstInstall]);
      expect(repo.isInstalled(repo.extensions.first), isTrue);
      expect(manager.activeExtensions, hasLength(1));
      final tracks = await manager.search('song');
      expect(tracks.map((t) => t.title), ['Song One', 'Song Two']);
      await player.playQueue(tracks, 0);
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.opened, ['https://cdn.example.test/t1.mp3']);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      await player.next();
      expect(player.current?.id, 't2');
      await player.stop();
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
      expect(backend.stops, greaterThan(0));
    });


    test('matching release digest still needs explicit TOFU', () async {
      // Index and asset can be replaced together, so a
      // matching GitHub digest is consistency only and never
      // makes a first install silent.
      releaseDigest = 'sha256:${sha256.convert(apkBytes)}';
      await addAndEnable('alpha');
      expect(confirmReasons, [DexTrustReason.firstInstall]);
    });

    test('declined TOFU installs nothing and stays off', () async {
      confirmAnswer = false;
      final repo = await manager.addRepo(_indexUrl);
      await expectLater(
        manager.setExtensionEnabled(
          repo.key,
          'alpha',
          true,
          confirm: (challenge) async => false,
        ),
        throwsA(anything),
      );
      expect(manager.activeExtensions, isEmpty);
      expect(channelCalls.where((c) => c == 'install'), isEmpty);
    });

    test('digest mismatch hard-rejects before channel install', () async {
      releaseDigest =
          'sha256:0000000000000000000000000000000000000000000000000000000000000000';
      final repo = await manager.addRepo(_indexUrl);
      await expectLater(
        manager.setExtensionEnabled(
          repo.key,
          'alpha',
          true,
          confirm: (challenge) async => true,
        ),
        throwsA(anything),
      );
      expect(channelCalls.where((c) => c == 'install'), isEmpty);
      expect(manager.activeExtensions, isEmpty);
    });

    test('extension without search/track capability is refused', () async {
      channelHasTrack = false;
      final repo = await manager.addRepo(_indexUrl);
      await expectLater(
        manager.setExtensionEnabled(
          repo.key,
          'alpha',
          true,
          confirm: (challenge) async => true,
        ),
        throwsA(anything),
      );
      expect(manager.activeExtensions, isEmpty);
    });

    test('nsfw gate: cannot enable while 18+ toggle off', () async {
      final repo = await manager.addRepo(_indexUrl);
      await expectLater(
        manager.setExtensionEnabled(
          repo.key,
          'asmrone',
          true,
          confirm: (challenge) async => true,
        ),
        throwsA(isA<EchoInstallException>()),
      );
      nsfwAllowed = true;
      await manager.setExtensionEnabled(
        repo.key,
        'asmrone',
        true,
        confirm: (challenge) async => true,
      );
      expect(manager.activeExtensions, hasLength(1));
      nsfwAllowed = false;
      expect(manager.activeExtensions, isEmpty);
    });

    test('search error isolation: beta throws, alpha answers', () async {
      await addAndEnable('alpha');
      final repo = manager.repos.single;
      await manager.setExtensionEnabled(
        repo.key,
        'beta',
        true,
        confirm: (challenge) async => true,
      );
      final tracks = await manager.search('song');
      expect(tracks, hasLength(2));
    });

    test('disable and master-off stop playback', () async {
      final repo = await addAndEnable('alpha');
      final tracks = await manager.search('song');
      await player.playQueue(tracks, 0);
      expect(player.isPlaying, isTrue);
      await manager.setExtensionEnabled(repo.key, 'alpha', false);
      await Future<void>.delayed(Duration.zero);
      expect(player.state, EchoPlaybackState.idle);
      expect(manager.activeExtensions, isEmpty);
      // Stale track can no longer resolve.
      await expectLater(
        manager.resolveStreams(tracks.first),
        throwsA(isA<EchoInstallException>()),
      );
    });

    test('completed advances; end of queue stops honestly', () async {
      await addAndEnable('alpha');
      final tracks = await manager.search('song');
      await player.playQueue(tracks, 0);
      backend.completedCtrl.add(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(player.current?.id, 't2');
      backend.completedCtrl.add(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
    });

    test('backup carries no apk/pin/token; restore needs TOFU', () async {
      await addAndEnable('alpha');
      final entries = manager.backupEntries();
      final encoded = jsonEncode(entries);
      expect(encoded, contains(_indexUrl));
      expect(encoded, isNot(contains('.apk')));
      expect(encoded, isNot(contains(_signer)));
      expect(encoded.toLowerCase(), isNot(contains('token')));
      // Restore into the same manager: repo exists, enable is
      // already installed so no new trust decision is needed.
      final failures = await manager.restoreBackupEntries(entries);
      expect(failures, isEmpty);
    });


    test('master-off and repo removal stop playback', () async {
      final repo = await addAndEnable('alpha');
      final tracks = await manager.search('song');
      await player.playQueue(tracks, 0);
      expect(player.isPlaying, isTrue);
      await manager.setMasterEnabled(false);
      await Future<void>.delayed(Duration.zero);
      expect(player.state, EchoPlaybackState.idle);
      await manager.setMasterEnabled(true);
      await player.playQueue(tracks, 0);
      expect(player.isPlaying, isTrue);
      await manager.removeRepo(repo.key);
      await Future<void>.delayed(Duration.zero);
      expect(player.state, EchoPlaybackState.idle);
      expect(manager.repos, isEmpty);
    });

    test('refresh that drops the playing extension stops it', () async {
      final repo = await addAndEnable('alpha');
      final tracks = await manager.search('song');
      await player.playQueue(tracks, 0);
      expect(player.isPlaying, isTrue);
      indexOverride = [_entry('beta', 'music', name: 'Beta Music')];
      await manager.refreshRepo(repo.key);
      await Future<void>.delayed(Duration.zero);
      expect(player.state, EchoPlaybackState.idle);
      expect(manager.activeExtensions, isEmpty);
    });

    test('explicit tracks shown in search, no age gate', () async {
      explicitFirst = true;
      await addAndEnable('alpha');
      // Toggle off (default): explicit search results show.
      var tracks = await manager.search('song');
      expect(tracks.map((t) => t.id), ['t1', 't2']);
      nsfwAllowed = true;
      tracks = await manager.search('song');
      expect(tracks.map((t) => t.id), ['t1', 't2']);
    });

    test('stop and pause during resolve never start the track', () async {
      await addAndEnable('alpha');
      final tracks = await manager.search('song');
      resolveDelay = const Duration(milliseconds: 120);
      final playing = player.playQueue(tracks, 0);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await player.pause();
      await playing;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      // R76 review LOW: pause during resolve keeps the queue
      // paused instead of discarding it; nothing ever opened.
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current, isNotNull);
      expect(backend.opened, isEmpty);
      expect(backend.plays, 0);
    });

    test('quarantine accept pins and loads; orphan stays quarantined',
        () async {
      final repo = await addAndEnable('alpha');
      final ext = repo.extensions.firstWhere((e) => e.id == 'alpha');
      final entry = DexQuarantineEntry(
        identity: 'echo:${repo.tag}:alpha',
        ecosystem: DexEcosystem.echo,
        displayName: 'alpha',
        filePath: repo.installed['alpha']!['path'] as String,
        reason: DexTrustReason.hashMismatchPin,
        hash: 'f' * 64,
        signers: const [_signer],
        code: 7,
        permissions: const [],
      );
      DexQuarantine.put(entry);
      await manager.acceptQuarantined(entry);
      expect(DexQuarantine.entriesFor(DexEcosystem.echo), isEmpty);
      expect(manager.activeExtensions, hasLength(1));
      expect(ext.id, 'alpha');
      final orphan = DexQuarantineEntry(
        identity: 'echo:0000000000000000:alpha',
        ecosystem: DexEcosystem.echo,
        displayName: 'alpha',
        filePath: entry.filePath,
        reason: DexTrustReason.legacyUnpinned,
        hash: 'e' * 64,
        signers: const [],
        code: 0,
        permissions: const [],
      );
      DexQuarantine.put(orphan);
      await expectLater(
        manager.acceptQuarantined(orphan),
        throwsA(isA<EchoInstallException>()),
      );
      expect(
        DexQuarantine.entriesFor(DexEcosystem.echo),
        hasLength(1),
      );
      DexQuarantine.remove(orphan.identity);
    });

    test('non-Android enable is refused honestly', () async {
      final dio = Dio()..httpClientAdapter = adapter;
      final other = EchoManager(
        dio: dio,
        service: manager.service,
        androidSupported: false,
      );
      addTearDown(other.dispose);
      final repo = await other.addRepo(_indexUrl);
      await expectLater(
        other.setExtensionEnabled(repo.key, 'alpha', true),
        throwsA(isA<EchoInstallException>()),
      );
      expect(other.activeExtensions, isEmpty);
    });

    // ---- R59 review fixes (HIGH/MEDIUM/LOW regression) ----

    test('explicit resolves after 18+ off; queue still gated',
        () async {
      explicitFirst = true;
      nsfwAllowed = true;
      await addAndEnable('alpha');
      final tracks = await manager.search('song');
      expect(tracks.map((t) => t.id), ['t1', 't2']);
      nsfwAllowed = false;
      // Manager surface ungated (isi ulang 19): search
      // above and resolve here pass with the toggle off.
      expect(await manager.resolveStreams(tracks.first), isNotEmpty);
      // Player-queue surface is the next slice: playable
      // check and queue still gate explicit entries.
      // Ungating playable alone left the player stuck
      // resolving (proven), so they move together.
      expect(
        manager.isTrackPlayable(tracks.first, manager.currentProfileId),
        isFalse,
      );
      await player.playQueue(tracks, 0);
      expect(player.isPlaying, isFalse);
      await player.playQueue([tracks[1], tracks[0]], 0);
      expect(player.isPlaying, isTrue);
      await player.next();
      expect(player.isPlaying, isFalse);
      expect(backend.opened, ['https://cdn.example.test/t2.mp3']);
    });

    test('HIGH-1 refresh turning extension adult-flagged stops playback',
        () async {
      final repo = await addAndEnable('alpha');
      final tracks = await manager.search('song');
      await player.playQueue(tracks, 0);
      expect(player.isPlaying, isTrue);
      indexOverride = [
        _entry('alpha', 'music', name: 'Alpha ASMR'),
        _entry('beta', 'music', name: 'Beta Music'),
      ];
      await manager.refreshRepo(repo.key);
      await Future<void>.delayed(Duration.zero);
      expect(manager.activeExtensions, isEmpty);
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
    });

    test('HIGH-2 profile switch stops playback; stale queue cannot '
        'resolve or resume', () async {
      var active = 'default';
      if (!Hive.isBoxOpen(ProfileSources.boxName)) {
        await Hive.openBox<dynamic>(ProfileSources.boxName);
      }
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      final profiles = ProfileSources(activeProfileId: () => active);
      await profiles.setUsesPrimary(const ProfileId('p2'), false);
      final dio = Dio()..httpClientAdapter = adapter;
      final other = EchoManager(
        dio: dio,
        profiles: profiles,
        nsfwAllowed: () => nsfwAllowed,
        identityLoaded: () => true,
        service: manager.service,
        androidSupported: true,
      );
      addTearDown(other.dispose);
      final repo = await other.addRepo(_indexUrl);
      await other.setExtensionEnabled(
        repo.key,
        'alpha',
        true,
        confirm: (challenge) async => true,
      );
      final backend2 = _FakeBackend();
      final player2 = EchoPlayer(manager: other, backend: backend2);
      addTearDown(player2.dispose);
      final tracks = await other.search('song');
      await player2.playQueue(tracks, 0);
      expect(player2.isPlaying, isTrue);
      // Switch to the child profile: music stops, and the
      // queue captured under the old profile cannot resolve
      // or resume under the new one.
      active = 'p2';
      other.handleProfileContextChanged();
      await Future<void>.delayed(Duration.zero);
      expect(player2.state, EchoPlaybackState.idle);
      expect(player2.current, isNull);
      await expectLater(
        other.resolveStreams(tracks.first, profileId: 'default'),
        throwsA(isA<EchoInstallException>()),
      );
      await player2.resume();
      await player2.next();
      expect(player2.state, EchoPlaybackState.idle);
      expect(backend2.opened, hasLength(1));
    });

    test('HIGH-1 turning 18+ off stops explicit playback, plain '
        'playback continues', () async {
      explicitFirst = true;
      nsfwAllowed = true;
      await addAndEnable('alpha');
      final tracks = await manager.search('song');
      await player.playQueue(tracks, 0);
      expect(player.isPlaying, isTrue);
      nsfwAllowed = false;
      manager.handleNsfwGateClosed();
      await Future<void>.delayed(Duration.zero);
      // Explicit playback stops; the queue lands paused on
      // the next visible track with the explicit entry
      // hidden for gate reopen (R76 fix2 MEDIUM-5/LOW).
      // Player-queue slice still pending.
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current!.id, tracks[1].id);
      expect(player.hiddenCount, 1);
      // A plain track from a plain extension is not adult
      // gated: the toggle closing does not stop it.
      await player.playQueue([tracks[1]], 0);
      expect(player.isPlaying, isTrue);
      manager.handleNsfwGateClosed();
      await Future<void>.delayed(Duration.zero);
      expect(player.isPlaying, isTrue);
      // Resume after the gate closed under a paused explicit
      // track stops instead of playing (queue slice).
      nsfwAllowed = true;
      await player.playQueue(tracks, 0);
      await player.pause();
      nsfwAllowed = false;
      await player.resume();
      expect(player.state, EchoPlaybackState.idle);
    });

    test('wiring: profile/toggle listeners and injective prefs name',
        () {
      final injector = File(
        'lib/core/di/injector.dart',
      ).readAsStringSync();
      expect(injector, contains('echoManager.handleProfileContextChanged'));
      expect(injector, contains('echoManager.handleNsfwGateClosed'));
      expect(injector, contains('PlaybackPrefs.nsfwSourcesChanges'));
      final bridge = File(
        'android/app/src/main/kotlin/com/hutatsu/app/echo/EchoBridge.kt',
      ).readAsStringSync();
      expect(bridge, contains('echo_ext2_'));
      expect(bridge, contains('getUrlEncoder'));
      expect(
        bridge,
        isNot(contains('replace(Regex("[^A-Za-z0-9_]"), "_")')),
      );
      expect(bridge, contains('"clearSettings"'));
      final service = File(
        'lib/core/echo/echo_extension_service.dart',
      ).readAsStringSync();
      // accept/uninstall/load serialised with install.
      expect(
        'DexTrustLocks.run'.allMatches(service).length,
        greaterThanOrEqualTo(4),
      );
    });

    test('HIGH-2 claim enable cross-profile needs per-profile TOFU',
        () async {
      await addAndEnable('alpha');
      var active = 'default';
      if (!Hive.isBoxOpen(ProfileSources.boxName)) {
        await Hive.openBox<dynamic>(ProfileSources.boxName);
      }
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      final profiles = ProfileSources(activeProfileId: () => active);
      await profiles.setUsesPrimary(const ProfileId('p2'), false);
      final dio = Dio()..httpClientAdapter = adapter;
      final other = EchoManager(
        dio: dio,
        profiles: profiles,
        nsfwAllowed: () => nsfwAllowed,
        identityLoaded: () => true,
        service: manager.service,
        androidSupported: true,
      );
      addTearDown(other.dispose);
      // Default profile owns the repo; p2 claims it with no fetch.
      final requestsBefore = adapter.requests.length;
      active = 'p2';
      final claimed = await other.addRepo(_indexUrl);
      expect(adapter.requests.length, requestsBefore);
      expect(other.activeExtensions, isEmpty);
      // Installed already, but p2 never consented: declining the
      // per-profile trust dialog keeps it off for p2.
      var asked = 0;
      await expectLater(
        other.setExtensionEnabled(
          claimed.key,
          'alpha',
          true,
          confirm: (challenge) async {
            asked++;
            return false;
          },
        ),
        throwsA(anything),
      );
      expect(asked, 1);
      expect(other.activeExtensions, isEmpty);
      // No confirm callback at all also fails honestly.
      await expectLater(
        other.setExtensionEnabled(claimed.key, 'alpha', true),
        throwsA(anything),
      );
      expect(other.activeExtensions, isEmpty);
      // Explicit consent enables for p2; re-enable after disable
      // does not ask again (consent is recorded per profile).
      await other.setExtensionEnabled(
        claimed.key,
        'alpha',
        true,
        confirm: (challenge) async {
          asked++;
          return true;
        },
      );
      expect(other.activeExtensions, hasLength(1));
      await other.setExtensionEnabled(claimed.key, 'alpha', false);
      await other.setExtensionEnabled(
        claimed.key,
        'alpha',
        true,
        confirm: (challenge) async {
          asked++;
          return false;
        },
      );
      expect(other.activeExtensions, hasLength(1));
      expect(asked, 2);
    });

    test('HIGH-2 forgetProfile strips switches and trust consent',
        () async {
      final repo = await addAndEnable('alpha');
      expect(manager.activeExtensions, hasLength(1));
      await manager.forgetProfile('default');
      expect(manager.activeExtensions, isEmpty);
      expect(
        manager.repos.single.trustedByProfile['default'],
        isNull,
      );
      expect(repo.key, manager.repos.single.key);
      // Re-enable needs consent again (installed, untrusted).
      var asked = 0;
      await expectLater(
        manager.setExtensionEnabled(
          repo.key,
          'alpha',
          true,
          confirm: (challenge) async {
            asked++;
            return false;
          },
        ),
        throwsA(anything),
      );
      expect(asked, 1);
    });

    test('MEDIUM-1 update hash-changed signer-same needs confirmation',
        () async {
      final repo = await addAndEnable('alpha');
      expect(repo.installed['alpha']!['code'], 7);
      // New bytes, higher version, same signer: still explicit.
      apkBytes = [0x50, 0x4b, 0x03, 0x04, 9, 9, 9, 9];
      channelVersionCode = 8;
      var asked = 0;
      await expectLater(
        manager.updateExtension(
          repo.key,
          'alpha',
          confirm: (challenge) async {
            asked++;
            return false;
          },
        ),
        throwsA(anything),
      );
      expect(asked, 1);
      expect(manager.repos.single.installed['alpha']!['code'], 7);
      await manager.updateExtension(
        repo.key,
        'alpha',
        confirm: (challenge) async {
          asked++;
          return true;
        },
      );
      expect(asked, 2);
      expect(manager.repos.single.installed['alpha']!['code'], 8);
      // Unit level: consistency-only hash change never allows
      // silently, even with a matching signer; the same inputs
      // without the flag allow (other ecosystems unchanged).
      final pin = DexTrustPin(
        identity: 'echo:tag:alpha',
        hash: 'a' * 64,
        signers: const [_signer],
        code: 7,
        origin: DexTrustOrigin.tofu,
        pinnedAtMs: 0,
      );
      final consistency = evaluateDexInstall(
        pin: pin,
        hash: 'b' * 64,
        signers: const [_signer],
        code: 8,
        indexHashConsistencyOnly: true,
      );
      expect(consistency.needsConfirm, isTrue);
      final plain = evaluateDexInstall(
        pin: pin,
        hash: 'b' * 64,
        signers: const [_signer],
        code: 8,
      );
      expect(plain.allowed, isTrue);
    });

    test('MEDIUM-1 restore cannot install a changed hash silently',
        () async {
      await addAndEnable('alpha');
      final entries = manager.backupEntries();
      // New bytes, higher version, same signer. The pin from
      // the first install survives, the repo record does not
      // (restore onto a device that kept its pin store):
      // restore has no confirm callback, so the changed hash
      // must fail honestly instead of installing silently.
      apkBytes = [0x50, 0x4b, 0x03, 0x04, 8, 8, 8, 8];
      channelVersionCode = 8;
      await Hive.box<dynamic>(EchoManager.boxName).clear();
      final failures = await manager.restoreBackupEntries(entries);
      expect(failures, isNotEmpty);
      expect(manager.activeExtensions, isEmpty);
      // Explicit enable afterwards asks and installs the update.
      final repo = manager.repos.single;
      var asked = 0;
      await manager.setExtensionEnabled(
        repo.key,
        'alpha',
        true,
        confirm: (challenge) async {
          asked++;
          return true;
        },
      );
      expect(asked, 1);
      expect(manager.repos.single.installed['alpha']!['code'], 8);
    });

    test('LOW-7 fresh restore without TOFU fails honestly', () async {
      await addAndEnable('alpha');
      final entries = manager.backupEntries();
      final dio = Dio()..httpClientAdapter = adapter;
      final freshPinBox = await Hive.openBox<dynamic>(
        'echo_fresh_pins_${DateTime.now().microsecondsSinceEpoch}',
      );
      final freshService = EchoExtensionService(
        dio: dio,
        apkDirectory: Directory('${tempDir.path}/echo-apks-fresh'),
        pinStore: DexTrustPinStore(box: freshPinBox),
        downloader: (url, savePath) async {
          await File(savePath).writeAsBytes(apkBytes);
        },
        channelOverride: (method, args) async => switch (method) {
          'apkTrustInfo' => {
            'packageName': 'fixture.echo',
            'versionCode': 7,
            'signers': [_signer],
            'permissions': <String>[],
          },
          'install' => {
            'version': '1.0.0',
            'name': 'Fixture',
            'author': 'Fixture',
            'className': 'fixture.Client',
            'hasSearch': true,
            'hasTrack': true,
            'needsLogin': false,
          },
          _ => null,
        },
      );
      final fresh = EchoManager(
        dio: dio,
        nsfwAllowed: () => nsfwAllowed,
        identityLoaded: () => true,
        service: freshService,
        androidSupported: true,
      );
      addTearDown(fresh.dispose);
      await fresh.init();
      // Simulate a fresh device: no repo record, no pin.
      await Hive.box<dynamic>(EchoManager.boxName).clear();
      final failures = await fresh.restoreBackupEntries(entries);
      expect(failures, isNotEmpty);
      expect(fresh.activeExtensions, isEmpty);
    });

    test('MEDIUM-2 stop wins resume and pause races; seek idle is inert',
        () async {
      await addAndEnable('alpha');
      final tracks = await manager.search('song');
      await player.playQueue(tracks, 0);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      backend.playDelay = const Duration(milliseconds: 120);
      final resuming = player.resume();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await player.stop();
      await resuming;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
      expect(player.queue, isEmpty);
      // Pause race: stop during a slow pause must not land paused.
      backend.playDelay = Duration.zero;
      await player.playQueue(tracks, 0);
      expect(player.isPlaying, isTrue);
      backend.pauseDelay = const Duration(milliseconds: 120);
      final pausing = player.pause();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await player.stop();
      await pausing;
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
      // Seek while idle never reaches the backend.
      final seeksBefore = backend.seeks;
      await player.seek(const Duration(seconds: 5));
      expect(backend.seeks, seeksBefore);
    });

    test('MEDIUM-3 accept and update honour NSFW/master/Android gates',
        () async {
      final repo = await addAndEnable('alpha');
      DexQuarantineEntry entryFor(String extId) => DexQuarantineEntry(
        identity: 'echo:${repo.tag}:$extId',
        ecosystem: DexEcosystem.echo,
        displayName: extId,
        filePath: repo.installed['alpha']!['path'] as String,
        reason: DexTrustReason.hashMismatchPin,
        hash: 'f' * 64,
        signers: const [_signer],
        code: 7,
        permissions: const [],
      );
      // Adult-flagged extension, toggle off: accept refused,
      // quarantine entry survives.
      final adult = entryFor('asmrone');
      DexQuarantine.put(adult);
      await expectLater(
        manager.acceptQuarantined(adult),
        throwsA(isA<EchoInstallException>()),
      );
      expect(DexQuarantine.entriesFor(DexEcosystem.echo), hasLength(1));
      DexQuarantine.remove(adult.identity);
      // Master off: accept and update both refused.
      await manager.setMasterEnabled(false);
      final plain = entryFor('alpha');
      DexQuarantine.put(plain);
      await expectLater(
        manager.acceptQuarantined(plain),
        throwsA(isA<EchoInstallException>()),
      );
      DexQuarantine.remove(plain.identity);
      await expectLater(
        manager.updateExtension(
          repo.key,
          'alpha',
          confirm: (challenge) async => true,
        ),
        throwsA(isA<EchoInstallException>()),
      );
      await manager.setMasterEnabled(true);
      // Adult-flagged update with toggle off refused.
      await expectLater(
        manager.updateExtension(
          repo.key,
          'asmrone',
          confirm: (challenge) async => true,
        ),
        throwsA(isA<EchoInstallException>()),
      );
      // Non-Android: update and accept refused.
      final dio = Dio()..httpClientAdapter = adapter;
      final other = EchoManager(
        dio: dio,
        service: manager.service,
        androidSupported: false,
      );
      addTearDown(other.dispose);
      await expectLater(
        other.updateExtension(
          repo.key,
          'alpha',
          confirm: (challenge) async => true,
        ),
        throwsA(isA<EchoInstallException>()),
      );
      final plain2 = entryFor('alpha');
      DexQuarantine.put(plain2);
      await expectLater(
        other.acceptQuarantined(plain2),
        throwsA(isA<EchoInstallException>()),
      );
      DexQuarantine.remove(plain2.identity);
    });

    // ---- R59 re-review fix (trust must not leak across a
    // profile switch that lands while update/accept/enable
    // is queued or awaiting its confirm dialog) ----

    // Alpha installed+trusted under 'default'; p2 has claimed
    // the repo but never consented. Returns a profile-aware
    // manager on the same box/service, active = 'default'.
    Future<
      ({
        EchoManager other,
        void Function(String) setActive,
        String key,
      })
    >
    claimedProfileManager() async {
      final repo = await addAndEnable('alpha');
      var active = 'default';
      if (!Hive.isBoxOpen(ProfileSources.boxName)) {
        await Hive.openBox<dynamic>(ProfileSources.boxName);
      }
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      final profiles = ProfileSources(activeProfileId: () => active);
      await profiles.setUsesPrimary(const ProfileId('p2'), false);
      final dio = Dio()..httpClientAdapter = adapter;
      final other = EchoManager(
        dio: dio,
        profiles: profiles,
        nsfwAllowed: () => nsfwAllowed,
        identityLoaded: () => true,
        service: manager.service,
        androidSupported: true,
      );
      addTearDown(other.dispose);
      active = 'p2';
      await other.addRepo(_indexUrl);
      active = 'default';
      expect(
        other.repos.single.trustedByProfile['p2'],
        isNull,
        reason: 'claim alone grants p2 no trust',
      );
      return (
        other: other,
        setActive: (String id) => active = id,
        key: repo.key,
      );
    }

    test('re-review probe: update switching profile inside '
        'confirm grants the new profile no trust and loads '
        'nothing', () async {
      final setup = await claimedProfileManager();
      final other = setup.other;
      apkBytes = [0x50, 0x4b, 0x03, 0x04, 9, 9, 9, 9];
      channelVersionCode = 8;
      final installsBefore =
          channelCalls.where((c) => c == 'install').length;
      await expectLater(
        other.updateExtension(
          setup.key,
          'alpha',
          confirm: (challenge) async {
            // The profile changes while the trust dialog is
            // up; p2 claimed the repo but never consented.
            setup.setActive('p2');
            return true;
          },
        ),
        throwsA(anything),
      );
      final repo = other.allRepos.single;
      expect(repo.trustedByProfile['p2'], isNull);
      expect(repo.trustedByProfile['default'], ['alpha']);
      expect(repo.installed['alpha']!['code'], 7);
      expect(
        channelCalls.where((c) => c == 'install').length,
        installsBefore,
        reason: 'cancelled update must not load code',
      );
      // p2 still needs its own consent to enable.
      var asked = 0;
      await expectLater(
        other.setExtensionEnabled(
          setup.key,
          'alpha',
          true,
          confirm: (challenge) async {
            asked++;
            return false;
          },
        ),
        throwsA(anything),
      );
      expect(asked, 1);
    });

    test('re-review probe: accept queued behind a held update '
        'cancels after profile switch + master-off', () async {
      final setup = await claimedProfileManager();
      final other = setup.other;
      final repo = other.allRepos.single;
      final entry = DexQuarantineEntry(
        identity: 'echo:${repo.tag}:beta',
        ecosystem: DexEcosystem.echo,
        displayName: 'beta',
        filePath: repo.installed['alpha']!['path'] as String,
        reason: DexTrustReason.hashMismatchPin,
        hash: 'f' * 64,
        signers: const [_signer],
        code: 7,
        permissions: const [],
      );
      DexQuarantine.put(entry);
      addTearDown(() => DexQuarantine.remove(entry.identity));
      // Hold the switch queue with an update awaiting confirm.
      apkBytes = [0x50, 0x4b, 0x03, 0x04, 9, 9, 9, 9];
      channelVersionCode = 8;
      final confirmEntered = Completer<void>();
      final releaseConfirm = Completer<bool>();
      final updateFuture = other.updateExtension(
        setup.key,
        'alpha',
        confirm: (challenge) {
          confirmEntered.complete();
          return releaseConfirm.future;
        },
      );
      await confirmEntered.future;
      // Accept passes the door gate under 'default' and queues.
      final acceptFuture = other.acceptQuarantined(entry);
      // Then the profile switches and its master goes off
      // before the queue reaches the accept.
      setup.setActive('p2');
      await other.setMasterEnabled(false);
      final installsBefore =
          channelCalls.where((c) => c == 'install').length;
      releaseConfirm.complete(false);
      await expectLater(updateFuture, throwsA(anything));
      await expectLater(
        acceptFuture,
        throwsA(isA<EchoInstallException>()),
      );
      final after = other.allRepos.single;
      expect(after.trustedByProfile['p2'], isNull);
      expect(after.installed.containsKey('beta'), isFalse);
      expect(
        DexQuarantine.entriesFor(DexEcosystem.echo),
        hasLength(1),
        reason: 'cancelled accept leaves the entry quarantined',
      );
      expect(
        channelCalls.where((c) => c == 'install').length,
        installsBefore,
        reason: 'cancelled accept must not load code',
      );
    });

    test('re-review class: enable queued behind a held update '
        'cancels after profile switch', () async {
      final setup = await claimedProfileManager();
      final other = setup.other;
      apkBytes = [0x50, 0x4b, 0x03, 0x04, 9, 9, 9, 9];
      channelVersionCode = 8;
      final confirmEntered = Completer<void>();
      final releaseConfirm = Completer<bool>();
      final updateFuture = other.updateExtension(
        setup.key,
        'alpha',
        confirm: (challenge) {
          confirmEntered.complete();
          return releaseConfirm.future;
        },
      );
      await confirmEntered.future;
      var enableAsked = 0;
      final enableFuture = other.setExtensionEnabled(
        setup.key,
        'beta',
        true,
        confirm: (challenge) async {
          enableAsked++;
          return true;
        },
      );
      setup.setActive('p2');
      await other.setMasterEnabled(false);
      final installsBefore =
          channelCalls.where((c) => c == 'install').length;
      releaseConfirm.complete(false);
      await expectLater(updateFuture, throwsA(anything));
      await expectLater(
        enableFuture,
        throwsA(isA<EchoInstallException>()),
      );
      final after = other.allRepos.single;
      expect(enableAsked, 0);
      expect(after.installed.containsKey('beta'), isFalse);
      expect(after.trustedByProfile['p2'], isNull);
      expect(
        after.enabledByProfile['default']?['beta'],
        isNot(isTrue),
      );
      expect(
        channelCalls.where((c) => c == 'install').length,
        installsBefore,
        reason: 'cancelled enable must not load code',
      );
    });

    test('re-review class: master-off inside update confirm '
        'cancels before load', () async {
      final repo = await addAndEnable('alpha');
      apkBytes = [0x50, 0x4b, 0x03, 0x04, 9, 9, 9, 9];
      channelVersionCode = 8;
      final installsBefore =
          channelCalls.where((c) => c == 'install').length;
      await expectLater(
        manager.updateExtension(
          repo.key,
          'alpha',
          confirm: (challenge) async {
            await manager.setMasterEnabled(false);
            return true;
          },
        ),
        throwsA(anything),
      );
      expect(manager.repos.single.installed['alpha']!['code'], 7);
      expect(
        channelCalls.where((c) => c == 'install').length,
        installsBefore,
        reason: 'gate closed at confirm must not load code',
      );
    });

    test('MEDIUM-4 rollback keeps settings; uninstall clears them',
        () async {
      final repo = await addAndEnable('alpha');
      channelCalls.clear();
      channelArgs.clear();
      // Failed update (capability lost): rollback unregister
      // must not clear per-extension settings.
      apkBytes = [0x50, 0x4b, 0x03, 0x04, 7, 7, 7, 7];
      channelVersionCode = 8;
      channelHasTrack = false;
      await expectLater(
        manager.updateExtension(
          repo.key,
          'alpha',
          confirm: (challenge) async => true,
        ),
        throwsA(anything),
      );
      final rollbacks = [
        for (var i = 0; i < channelCalls.length; i++)
          if (channelCalls[i] == 'unregister') channelArgs[i],
      ];
      expect(rollbacks, isNotEmpty);
      expect(
        rollbacks.every((a) => a['clearSettings'] == false),
        isTrue,
        reason: 'rollback unregister must keep settings: $rollbacks',
      );
      expect(manager.repos.single.installed['alpha']!['code'], 7);
      // Real uninstall (repo removal) clears settings.
      channelHasTrack = true;
      channelCalls.clear();
      channelArgs.clear();
      await manager.removeRepo(repo.key);
      final uninstalls = [
        for (var i = 0; i < channelCalls.length; i++)
          if (channelCalls[i] == 'unregister') channelArgs[i],
      ];
      expect(uninstalls, isNotEmpty);
      expect(
        uninstalls.every((a) => a['clearSettings'] == true),
        isTrue,
        reason: 'uninstall must clear settings: $uninstalls',
      );
    });

    test('LOW-3 stream fallback: second stream plays when first fails',
        () async {
      twoStreams = true;
      await addAndEnable('alpha');
      final tracks = await manager.search('song');
      backend.failOpenUrls.add('https://cdn.example.test/t1.mp3');
      await player.playQueue(tracks, 0);
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.opened, ['https://cdn.example.test/t1-alt.mp3']);
    });


    test('R77 lyrics: explicit fetches, no age gate', () async {
      await addAndEnable('alpha');
      final repo = manager.repos.single;
      await manager.setExtensionEnabled(
        repo.key,
        'lrclib',
        true,
        confirm: (challenge) async => true,
      );
      expect(manager.activeLyricsExtensions, hasLength(1));
      expect(manager.activeExtensions, hasLength(1));
      final tracks = await manager.search('song');
      final lyrics = await manager.lyricsFor(tracks.first);
      expect(lyrics!.kind, EchoLyricsKind.wordByWord);
      expect(lyrics.activeWordIndex(0, 600), 1);
      final explicit = EchoTrack(
        extensionKey: tracks.first.extensionKey,
        id: 'x',
        title: 'X',
        trackJson: const {'id': 'x'},
        isExplicit: true,
      );
      // Toggle off (default): explicit lyrics still fetch.
      final explicitLyrics = await manager.lyricsFor(explicit);
      expect(explicitLyrics, isNotNull);
      expect(explicitLyrics!.kind, EchoLyricsKind.wordByWord);
    });

    test('LOW-4 download redirect to private host is refused per hop',
        () async {
      final requests = <Uri>[];
      final dio = Dio()
        ..httpClientAdapter = _RedirectAdapter(requests);
      final save = '${tempDir.path}/redirect.part';
      await expectLater(
        downloadDexFileCapped(
          dio,
          'https://cdn.example.test/fixture.eapk',
          save,
        ),
        throwsA(anything),
      );
      expect(requests, hasLength(1));
      expect(File(save).existsSync(), isFalse);
      // A public https redirect still downloads.
      final okDio = Dio()
        ..httpClientAdapter = _RedirectAdapter(requests, public: true);
      await downloadDexFileCapped(
        okDio,
        'https://cdn.example.test/fixture.eapk',
        save,
      );
      expect(await File(save).readAsBytes(), [1, 2, 3]);
    });
  });

  group('lyrics mapping + gate (ronde 77)', () {
    test('timed lines sort, invalid drop, active index follows', () {
      final lyrics = mapEchoLyrics({
        'id': 'l',
        'title': 'T',
        'kind': 'Timed',
        'lines': [
          {'text': 'b', 'startMs': 1000, 'endMs': 2000},
          {'text': 'bad', 'startMs': 500, 'endMs': 100},
          {'text': 'a', 'startMs': 0, 'endMs': 1000},
          {'text': '', 'startMs': 2000, 'endMs': 3000},
        ],
      })!;
      expect(lyrics.lines.map((l) => l.text), ['a', 'b']);
      expect(lyrics.activeLineIndex(0), 0);
      expect(lyrics.activeLineIndex(1500), 1);
      expect(mapEchoLyrics({'kind': 'Simple', 'text': '  '}), isNull);
      expect(
        mapEchoLyrics({'kind': 'Simple', 'text': 'plain'})!.text,
        'plain',
      );
    });

    test('Kids/incognito gate blocks lyrics entirely (fix M1)', () async {
      final manager = EchoManager(
        dio: Dio(),
        lyricsBlocked: () => true,
        androidSupported: true,
      );
      const track = EchoTrack(
        extensionKey: 'repo@music',
        id: 't1',
        title: 'Song',
        trackJson: {},
      );
      expect(await manager.lyricsFor(track), isNull);
    });
  });
}

class _RedirectAdapter implements HttpClientAdapter {
  _RedirectAdapter(this.requests, {this.public = false});
  final List<Uri> requests;
  final bool public;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    if (options.uri.host == 'cdn.example.test') {
      return ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': [
            public
                ? 'https://files.example.test/fixture.eapk'
                : 'https://127.0.0.1/fixture.eapk',
          ],
        },
      );
    }
    return ResponseBody(
      Stream.value(Uint8List.fromList([1, 2, 3])),
      200,
    );
  }

  @override
  void close({bool force = false}) {}

}
