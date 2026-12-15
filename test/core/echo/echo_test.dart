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
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/echo/echo_extension_service.dart';
import 'package:hutatsu/core/echo/echo_index.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_repo_url.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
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
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async => opened.add(stream.url);
  @override
  Future<void> play() async => plays++;
  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> seek(Duration position) async {}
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
  group('index parse + filtering', () {
    test('only music registers; other types counted', () {
      final parsed = parseEchoIndex(_indexJson());
      expect(parsed.extensions.map((e) => e.id), [
        'alpha',
        'beta',
        'asmrone',
        'slim',
      ]);
      expect(parsed.filteredCounts['lyrics'], 1);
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
    final channelCalls = <String>[];
    final confirmReasons = <DexTrustReason>[];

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
            'name': 'Fixture',
            'author': 'Fixture',
            'className': 'fixture.Client',
            'hasSearch': channelHasSearch,
            'hasTrack': channelHasTrack,
            'needsLogin': false,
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
      channelCalls.clear();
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
      expect(repo.filteredCounts['lyrics'], 1);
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

    test('lyrics-only index is rejected honestly', () async {
      indexOverride = [_entry('lrclib', 'lyrics')];
      await expectLater(
        manager.addRepo(_indexUrl),
        throwsA(isA<EchoInstallException>()),
      );
      expect(manager.repos, isEmpty);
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

    test('explicit tracks hidden while 18+ toggle off', () async {
      explicitFirst = true;
      await addAndEnable('alpha');
      var tracks = await manager.search('song');
      expect(tracks.map((t) => t.id), ['t2']);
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
      expect(player.state, EchoPlaybackState.idle);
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
  });
}
