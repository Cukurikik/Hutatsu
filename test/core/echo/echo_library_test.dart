// Ronde 76: Echo queue completion + local library
// (favorites/playlists/history/persisted queue). All tracks
// are invented fixtures; the manager and audio backend are
// fakes, no extension code runs and nothing is downloaded.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

EchoTrack track(
  String id, {
  bool explicit = false,
  Map<String, dynamic>? trackJson,
  String extensionKey = 'repo@alpha',
}) => EchoTrack(
  extensionKey: extensionKey,
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  album: 'Fixture Album',
  durationMs: 180000,
  coverUrl: 'https://cdn.example.test/$id.png',
  isExplicit: explicit,
  trackJson: trackJson ?? {'id': id, 'extras': {'seed': id}},
);

class _FakeManager extends EchoManager {
  _FakeManager() : super(dio: Dio(), androidSupported: false);

  final Map<String, int> resolves = {};
  bool playable = true;
  bool nsfw = true;
  String profile = 'default';

  @override
  bool get nsfwAllowed => nsfw;

  @override
  String get currentProfileId => profile;

  @override
  bool isTrackPlayable(EchoTrack track, String? profileId) =>
      playable && (!track.isExplicit || nsfw);

  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
  }) async {
    resolves[track.id] = (resolves[track.id] ?? 0) + 1;
    return [EchoStream(url: 'https://example.test/${track.id}.mp3')];
  }
}

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  Completer<void>? openGate;
  var plays = 0;
  var stops = 0;
  var seeks = 0;
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {
    opened.add(stream.url);
    await openGate?.future;
  }
  @override
  Future<void> play() async => plays++;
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

Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late Directory dir;
  var profile = 'default';
  var nsfw = true;
  var kids = false;
  var incognito = false;
  var now = 1000;
  late EchoLibraryStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('echo_library');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    profile = 'default';
    nsfw = true;
    kids = false;
    incognito = false;
    now = 1000;
    store = EchoLibraryStore(
      currentProfileId: () => ProfileId(profile),
      nsfwAllowed: () => nsfw,
      isKids: () => kids,
      incognito: () => incognito,
      nowMs: () => now,
    );
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('favorites', () {
    test('toggle persists trackJson opaquely, no stream stored', () async {
      expect(await store.toggleFavorite(track('a')), isTrue);
      expect(store.favorites.map((t) => t.id), ['a']);
      expect(store.favorites.single.trackJson, {
        'id': 'a',
        'extras': {'seed': 'a'},
      });
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('.mp3')));
      expect(raw, isNot(contains('stream')));
      expect(await store.toggleFavorite(track('a')), isFalse);
      expect(store.favorites, isEmpty);
    });

    test('profile isolation is in the Hive keys', () async {
      await store.toggleFavorite(track('a'));
      profile = 'kid-1';
      expect(store.favorites, isEmpty);
      await store.toggleFavorite(track('b'));
      expect(store.favorites.map((t) => t.id), ['b']);
      profile = 'default';
      expect(store.favorites.map((t) => t.id), ['a']);
    });

    test('explicit hidden under 18+-off and Kids, never deleted', () async {
      await store.toggleFavorite(track('x', explicit: true));
      await store.toggleFavorite(track('y'));
      nsfw = false;
      expect(store.favorites.map((t) => t.id), ['y']);
      nsfw = true;
      kids = true;
      expect(store.favorites.map((t) => t.id), ['y']);
      kids = false;
      expect(store.favorites.map((t) => t.id), contains('x'));
    });

    test('explicit cannot be newly saved while gated', () async {
      nsfw = false;
      expect(await store.toggleFavorite(track('x', explicit: true)), isNull);
      kids = true;
      nsfw = true;
      expect(await store.toggleFavorite(track('x', explicit: true)), isNull);
      expect(store.favorites, isEmpty);
    });

    test('incognito refuses every library write', () async {
      incognito = true;
      expect(await store.toggleFavorite(track('a')), isNull);
      expect(await store.createPlaylist('Mix'), isNull);
      expect(await store.recordHistory(track('a')), isFalse);
      expect(
        await store.saveQueue(
          [track('a')],
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
        isFalse,
      );
      expect(store.favorites, isEmpty);
      expect(store.playlists, isEmpty);
      expect(store.history, isEmpty);
      expect(store.savedQueue, isNull);
    });

    test('unpersistable trackJson is refused, not truncated', () async {
      final deep = <String, dynamic>{'leaf': 1};
      var cursor = deep;
      for (var i = 0; i < 12; i++) {
        final next = <String, dynamic>{};
        cursor['child'] = next;
        cursor = next;
      }
      expect(await store.toggleFavorite(track('a', trackJson: deep)), isNull);
      expect(
        await store.toggleFavorite(
          track('b', trackJson: {'big': 'x' * 9000}),
        ),
        isNull,
      );
      expect(
        await store.toggleFavorite(
          track('c', trackJson: {'bad': double.nan}),
        ),
        isNull,
      );
      expect(store.favorites, isEmpty);
    });
  });

  group('playlists', () {
    test('create/add/remove/rename/delete with duplicate guards', () async {
      final playlist = await store.createPlaylist('Gym', tracks: [track('a')]);
      expect(playlist, isNotNull);
      expect(await store.createPlaylist('gym'), isNull);
      expect(await store.createPlaylist('  '), isNull);
      expect(await store.addToPlaylist(playlist!.id, track('b')), isTrue);
      // Duplicate add is a no-op success.
      expect(await store.addToPlaylist(playlist.id, track('b')), isTrue);
      expect(store.playlists.single.tracks.map((t) => t.id), ['a', 'b']);
      expect(
        await store.removeFromPlaylist(playlist.id, track('a')),
        isTrue,
      );
      expect(store.playlists.single.tracks.map((t) => t.id), ['b']);
      expect(await store.renamePlaylist(playlist.id, 'Run'), isTrue);
      expect(store.playlists.single.name, 'Run');
      expect(await store.deletePlaylist(playlist.id), isTrue);
      expect(store.playlists, isEmpty);
    });

    test('rename preserves gated explicit tracks it cannot see', () async {
      final playlist = await store.createPlaylist(
        'Mix',
        tracks: [track('x', explicit: true), track('y')],
      );
      nsfw = false;
      expect(store.playlists.single.tracks.map((t) => t.id), ['y']);
      expect(await store.renamePlaylist(playlist!.id, 'Mix 2'), isTrue);
      nsfw = true;
      expect(store.playlists.single.tracks.map((t) => t.id), ['x', 'y']);
    });
  });

  group('history', () {
    test('dedupes with play count, newest first, clearable', () async {
      now = 1000;
      await store.recordHistory(track('a'));
      now = 2000;
      await store.recordHistory(track('b'));
      now = 3000;
      await store.recordHistory(track('a'));
      expect(store.history.map((e) => e.track.id), ['a', 'b']);
      expect(store.history.first.playCount, 2);
      expect(store.history.first.playedAtMs, 3000);
      expect(await store.clearHistory(), isTrue);
      expect(store.history, isEmpty);
    });

    test('history is capped and gated explicit rows are preserved', () async {
      await store.recordHistory(track('x', explicit: true));
      nsfw = false;
      now = 2000;
      await store.recordHistory(track('y'));
      expect(store.history.map((e) => e.track.id), ['y']);
      nsfw = true;
      expect(store.history.map((e) => e.track.id), ['y', 'x']);
      for (var i = 0; i < echoMaxHistory + 5; i++) {
        now = 3000 + i;
        await store.recordHistory(track('t$i'));
      }
      expect(store.history, hasLength(echoMaxHistory));
    });
  });

  group('persisted queue + corrupt payloads', () {
    test('queue snapshot round-trips and empty clears it', () async {
      await store.saveQueue(
        [track('a'), track('b')],
        1,
        shuffle: true,
        repeat: EchoRepeatMode.all,
      );
      final saved = store.savedQueue!;
      expect(saved.tracks.map((t) => t.id), ['a', 'b']);
      expect(saved.index, 1);
      expect(saved.shuffle, isTrue);
      expect(saved.repeat, EchoRepeatMode.all);
      await store.saveQueue(
        const [],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      );
      expect(store.savedQueue, isNull);
    });

    test('corrupt entries skipped; missing explicit flag fails closed',
        () async {
      final box = Hive.box<dynamic>(EchoLibraryStore.boxName);
      await box.put(EchoLibraryStore.payloadKey, {
        'v': 1,
        'favorites': [
          'junk',
          {'extensionKey': 'repo@alpha', 'id': 'bad'},
          {
            'extensionKey': 'repo@alpha',
            'id': 'mystery',
            'title': 'Mystery',
            'trackJson': {'id': 'mystery'},
            // no isExplicit: must read as explicit (fail closed)
          },
          echoTrackToStored(track('ok')),
        ],
      });
      expect(store.favorites.map((t) => t.id), ['mystery', 'ok']);
      nsfw = false;
      expect(store.favorites.map((t) => t.id), ['ok']);
    });

    test('forgetProfile purges only that profile', () async {
      await store.toggleFavorite(track('a'));
      profile = 'gone-1';
      await store.toggleFavorite(track('b'));
      await store.forgetProfile(const ProfileId('gone-1'));
      expect(store.favorites, isEmpty);
      profile = 'default';
      expect(store.favorites.map((t) => t.id), ['a']);
      await store.forgetProfile(const ProfileId('default'));
      expect(store.favorites.map((t) => t.id), ['a']);
    });
  });

  group('localization + wiring gates', () {
    test('new keys exist in all 12 locales, none untranslated', () {
      const keys = [
        'echoLibrary',
        'echoFavorites',
        'echoPlaylists',
        'echoHistory',
        'echoNoFavorites',
        'echoNoPlaylists',
        'echoNoHistory',
        'echoCreatePlaylist',
        'echoPlaylistName',
        'echoAddToPlaylist',
        'echoPlayNext',
        'echoAddToQueue',
        'echoQueue',
        'echoShuffle',
        'echoRepeatOff',
        'echoRepeatAll',
        'echoRepeatOne',
        'echoClearHistory',
        'echoClearUpcoming',
        'echoRemoveFromQueue',
        'echoDeletePlaylist',
        'echoRenamePlaylist',
        'echoPlayAll',
        'echoAddFavorite',
        'echoRemoveFavorite',
        'echoLibraryIncognito',
        'echoLibrarySaveFailed',
        'echoRemoveFromPlaylist',
      ];
      expect(keys, hasLength(28));
      const locales = [
        'en', 'id', 'ar', 'de', 'es', 'fr',
        'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
      ];
      for (final locale in locales) {
        final arb = jsonDecode(
          File('lib/l10n/app_$locale.arb').readAsStringSync(),
        ) as Map<String, dynamic>;
        for (final key in keys) {
          expect(arb[key], isA<String>(), reason: '$locale $key');
          expect((arb[key] as String).isNotEmpty, isTrue);
        }
      }
      final untranslated = File(
        'lib/l10n/untranslated.txt',
      ).readAsStringSync();
      for (final key in keys) {
        expect(untranslated, isNot(contains(key)), reason: key);
      }
    });

    test('injector closes the Echo adult gate for Kids profiles', () {
      final injector = File(
        'lib/core/di/injector.dart',
      ).readAsStringSync();
      expect(
        injector,
        contains(
          'sl<PlaybackPrefs>().nsfwSources &&\n'
          '        !sl<ViewerProfileStore>().activeProfile.isKids',
        ),
      );
      expect(injector, contains('EchoLibraryStore'));
      expect(injector, contains('forgetProfile(id)'));
    });
  });

  group('R76 review regressions (library)', () {
    test('HIGH-1: context captured at enqueue, profile switch refuses',
        () async {
      final pending = store.toggleFavorite(track('a'));
      profile = 'kid-1';
      expect(await pending, isNull);
      expect(store.favorites, isEmpty);
      profile = 'default';
      expect(store.favorites, isEmpty);
      // Queue/history saves for a stale profile refuse at enqueue.
      expect(
        await store.saveQueue(
          [track('a')],
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
          expectedProfileId: const ProfileId('kid-1'),
        ),
        isFalse,
      );
      expect(
        await store.recordHistory(
          track('a'),
          expectedProfileId: const ProfileId('kid-1'),
        ),
        isFalse,
      );
      expect(store.savedQueue, isNull);
      expect(store.history, isEmpty);
    });

    test('HIGH-1: incognito/gate flips after enqueue refuse both ways',
        () async {
      incognito = true;
      final incognitoPending = store.toggleFavorite(track('a'));
      incognito = false;
      expect(await incognitoPending, isNull);
      expect(store.favorites, isEmpty);

      final gatePending = store.toggleFavorite(track('x', explicit: true));
      nsfw = false;
      expect(await gatePending, isNull);
      final gatedPending = store.toggleFavorite(track('x', explicit: true));
      nsfw = true;
      expect(await gatedPending, isNull);
      expect(store.favorites, isEmpty);
    });

    test('MEDIUM-1: duplicate queue entries and index survive restore',
        () async {
      await store.saveQueue(
        [track('a'), track('b'), track('a')],
        2,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      );
      final saved = store.savedQueue!;
      expect(saved.tracks.map((t) => t.id), ['a', 'b', 'a']);
      expect(saved.index, 2);
      expect(saved.tracks[saved.index].id, 'a');
    });

    test('MEDIUM-1: hidden saved track lands on first visible after it',
        () async {
      await store.saveQueue(
        [track('a'), track('x', explicit: true), track('b')],
        1,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      );
      nsfw = false;
      final saved = store.savedQueue!;
      expect(saved.tracks.map((t) => t.id), ['a', 'b']);
      expect(saved.index, 1);
      expect(saved.tracks[saved.index].id, 'b');
    });

    test('MEDIUM-5: saveQueue refuses explicit while gate closed', () async {
      nsfw = false;
      expect(
        await store.saveQueue(
          [track('a'), track('x', explicit: true)],
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
        isFalse,
      );
      expect(store.savedQueue, isNull);
      nsfw = true;
      expect(
        await store.saveQueue(
          [track('x', explicit: true)],
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
        isTrue,
      );
      expect(store.savedQueue!.tracks.single.id, 'x');
    });

    test('MEDIUM-6: sensitive trackJson keys/values never reach disk',
        () async {
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'url': 'https://example.test/watch/a',
          'streamUrl': 'https://cdn.example.test/a.mp3?token=sekret1',
          'headers': {'Authorization': 'Bearer sekret2'},
          'access_token': 'sekret3',
          'extras': {
            'cookie': 'sekret4',
            'preview': 'https://cdn.example.test/p.mp3',
            'seed': 'keep-me',
          },
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      final stored = store.favorites.single.trackJson;
      expect(stored['id'], 'a');
      expect(stored['url'], 'https://example.test/watch/a');
      expect((stored['extras'] as Map)['seed'], 'keep-me');
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      for (final secret in ['sekret1', 'sekret2', 'sekret3', 'sekret4']) {
        expect(raw, isNot(contains(secret)), reason: secret);
      }
      expect(raw, isNot(contains('streamUrl')));
      expect(raw, isNot(contains('Authorization')));
      expect(raw, isNot(contains('.mp3')));
    });

    test('LOW: hidden playlist track removable, cap counts hidden', () async {
      final playlist = await store.createPlaylist(
        'Mix',
        tracks: [track('x', explicit: true), track('y')],
      );
      nsfw = false;
      expect(
        await store.removeFromPlaylist(playlist!.id, track('x', explicit: true)),
        isTrue,
      );
      nsfw = true;
      expect(store.playlists.single.tracks.map((t) => t.id), ['y']);

      final full = await store.createPlaylist(
        'Full',
        tracks: [for (var i = 0; i < echoMaxPlaylistTracks; i++) track('t$i')],
      );
      expect(full, isNotNull);
      expect(await store.addToPlaylist(full!.id, track('overflow')), isFalse);
      expect(
        store.playlists
            .firstWhere((p) => p.id == full.id)
            .tracks,
        hasLength(echoMaxPlaylistTracks),
      );
    });

    test('LOW: deletion-only actions work under incognito', () async {
      await store.toggleFavorite(track('a'));
      final playlist = await store.createPlaylist('Mix', tracks: [track('b')]);
      await store.recordHistory(track('c'));
      await store.saveQueue(
        [track('a')],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      );
      incognito = true;
      expect(await store.clearHistory(), isTrue);
      expect(
        await store.removeFromPlaylist(playlist!.id, track('b')),
        isTrue,
      );
      expect(await store.toggleFavorite(track('a')), isFalse);
      expect(
        await store.saveQueue(
          const [],
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
        isTrue,
      );
      expect(await store.deletePlaylist(playlist.id), isTrue);
      expect(store.history, isEmpty);
      expect(store.favorites, isEmpty);
      expect(store.playlists, isEmpty);
      expect(store.savedQueue, isNull);
    });

    test('LOW: aggregate payload cap refuses growth past the bound', () async {
      Map<String, dynamic> bigJson(int seed) => {
        'a': 'x' * 8000,
        'b': 'y' * 8000,
        'c': 'z' * 8000,
        'seed': seed,
      };
      final many = [
        for (var i = 0; i < 400; i++) track('t$i', trackJson: bigJson(i)),
      ];
      expect(
        await store.saveQueue(
          many,
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
        isFalse,
      );
      expect(store.savedQueue, isNull);
    });

    test('MEDIUM-7: favoriteIdentities computed as one set', () async {
      await store.toggleFavorite(track('a'));
      await store.toggleFavorite(track('b'));
      expect(store.favoriteIdentities, {
        echoTrackIdentity(track('a')),
        echoTrackIdentity(track('b')),
      });
      expect(store.isFavorite(track('a')), isTrue);
      expect(store.isFavorite(track('c')), isFalse);
    });
  });

  group('player queue', () {
    late _FakeManager manager;
    late _FakeBackend backend;
    late EchoPlayer player;
    final started = <String>[];
    final queueEvents = <int>[];

    setUp(() {
      manager = _FakeManager();
      backend = _FakeBackend();
      started.clear();
      queueEvents.clear();
      player = EchoPlayer(
        manager: manager,
        backend: backend,
        random: Random(7),
        onTrackStarted: (t, profileId) => started.add(t.id),
        onQueueChanged: (queue, index, shuffle, repeat, profileId) =>
            queueEvents.add(queue.length),
      );
    });

    tearDown(() => player.dispose());

    List<EchoTrack> tracks(List<String> ids) => [for (final id in ids) track(id)];

    test('play-next/add/remove/move/clear-upcoming/jump', () async {
      await player.playQueue(tracks(['a', 'b', 'c']), 0);
      await player.playNext(track('x'));
      await player.addToQueue(track('z'));
      expect(player.queue.map((t) => t.id), ['a', 'x', 'b', 'c', 'z']);
      player.moveInQueue(4, 1);
      expect(player.queue.map((t) => t.id), ['a', 'z', 'x', 'b', 'c']);
      expect(player.current!.id, 'a');
      await player.removeFromQueue(2);
      expect(player.queue.map((t) => t.id), ['a', 'z', 'b', 'c']);
      await player.jumpTo(2);
      expect(player.current!.id, 'b');
      player.clearUpcoming();
      expect(player.queue.map((t) => t.id), ['a', 'z', 'b']);
      expect(started, ['a', 'b']);
    });

    test('removing current advances; removing last stops', () async {
      await player.playQueue(tracks(['a', 'b']), 0);
      await player.removeFromQueue(0);
      expect(player.current!.id, 'b');
      await player.removeFromQueue(0);
      expect(player.current, isNull);
      expect(player.state, EchoPlaybackState.idle);
      expect(queueEvents.last, 0);
    });

    test('shuffle keeps chosen first; unshuffle restores upcoming order',
        () async {
      player.setShuffle(true);
      await player.playQueue(tracks(['a', 'b', 'c', 'd', 'e']), 2);
      expect(player.current!.id, 'c');
      expect(player.queue.map((t) => t.id).toSet(), {'a', 'b', 'c', 'd', 'e'});
      player.setShuffle(false);
      expect(player.queue.map((t) => t.id), ['c', 'a', 'b', 'd', 'e']);
    });

    test('repeat-one re-resolves on completion; manual next still moves',
        () async {
      await player.playQueue(tracks(['a', 'b']), 0);
      player.setRepeat(EchoRepeatMode.one);
      backend.completedCtrl.add(true);
      await settle();
      expect(player.current!.id, 'a');
      expect(manager.resolves['a'], 2);
      await player.next();
      expect(player.current!.id, 'b');
    });

    test('repeat-all wraps; repeat-off stops at the end', () async {
      await player.playQueue(tracks(['a', 'b']), 1);
      player.setRepeat(EchoRepeatMode.all);
      await player.next();
      expect(player.current!.id, 'a');
      player.setRepeat(EchoRepeatMode.off);
      await player.next();
      expect(player.current!.id, 'b');
      backend.completedCtrl.add(true);
      await settle();
      expect(player.current, isNull);
      expect(player.state, EchoPlaybackState.idle);
    });

    test('previous restarts after 3s, else goes back', () async {
      await player.playQueue(tracks(['a', 'b']), 1);
      backend.positionCtrl.add(const Duration(seconds: 10));
      await settle();
      await player.previous();
      expect(player.current!.id, 'b');
      expect(backend.seeks, 1);
      backend.positionCtrl.add(Duration.zero);
      await settle();
      await player.previous();
      expect(player.current!.id, 'a');
    });

    test('restored queue is paused, resolves only on resume', () async {
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: tracks(['a', 'b']),
          index: 1,
          shuffle: false,
          repeat: EchoRepeatMode.all,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current!.id, 'b');
      expect(manager.resolves, isEmpty);
      expect(backend.opened, isEmpty);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(manager.resolves['b'], 1);
      expect(started, ['b']);
    });

    test('profile stop keeps persisted queue; user stop clears it', () async {
      await player.playQueue(tracks(['a']), 0);
      queueEvents.clear();
      manager.handleProfileContextChanged();
      await settle();
      expect(player.current, isNull);
      expect(queueEvents, isEmpty);
      await player.playQueue(tracks(['a']), 0);
      await player.stop();
      expect(queueEvents.last, 0);
    });
    test('MEDIUM-2: removing current while paused never autoplays', () async {
      await player.playQueue(tracks(['a', 'b', 'c']), 0);
      await player.pause();
      final playsBefore = backend.plays;
      await player.removeFromQueue(0);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.paused);
      expect(backend.plays, playsBefore);
      expect(manager.resolves['b'], isNull);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(manager.resolves['b'], 1);
      // Paused at the last entry: lands on the new last, paused.
      await player.jumpTo(1);
      await player.pause();
      await player.removeFromQueue(1);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.paused);
    });

    test('MEDIUM-2: removing current of a restored queue stays paused',
        () async {
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: tracks(['a', 'b']),
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      await player.removeFromQueue(0);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.paused);
      expect(manager.resolves, isEmpty);
      expect(backend.plays, 0);
    });

    test('MEDIUM-3: play-next survives unshuffle after current', () async {
      player.setShuffle(true);
      await player.playQueue(tracks(['a', 'b', 'c', 'd', 'e']), 0);
      await player.playNext(track('x'));
      player.setShuffle(false);
      expect(player.queue.map((t) => t.id), ['a', 'x', 'b', 'c', 'd', 'e']);
    });

    test('MEDIUM-3: reorder and clear-upcoming sync the source order',
        () async {
      await player.playQueue(tracks(['a', 'b', 'c', 'd']), 0);
      player.moveInQueue(3, 1);
      expect(player.queue.map((t) => t.id), ['a', 'd', 'b', 'c']);
      player.setShuffle(true);
      player.setShuffle(false);
      expect(player.queue.map((t) => t.id), ['a', 'd', 'b', 'c']);
      player.setShuffle(true);
      player.clearUpcoming();
      await player.addToQueue(track('z'));
      player.setShuffle(false);
      expect(player.queue.map((t) => t.id), ['a', 'z']);
    });

    test('MEDIUM-3: removing one identical occurrence keeps its twin',
        () async {
      final a = track('a');
      player.setShuffle(true);
      await player.playQueue([a, a, track('b'), track('c')], 0);
      final twinAt = player.queue.lastIndexWhere((t) => identical(t, a));
      expect(twinAt, greaterThan(0));
      await player.removeFromQueue(twinAt);
      expect(player.queue, hasLength(3));
      player.setShuffle(false);
      expect(player.queue.map((t) => t.id), ['a', 'b', 'c']);
      // Duplicates also restore intact.
      await player.stop();
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [a, track('b'), a],
          index: 2,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.queue.map((t) => t.id), ['a', 'b', 'a']);
      expect(player.index, 2);
    });

    test('MEDIUM-4: playQueue past the cap windows, never RangeErrors',
        () async {
      final many = [for (var i = 0; i < 600; i++) track('t$i')];
      player.setShuffle(true);
      await player.playQueue(many, 550);
      expect(player.current!.id, 't550');
      expect(player.queue, hasLength(echoMaxQueueTracks));
      await player.playQueue(many, 599);
      expect(player.current!.id, 't599');
      player.setShuffle(false);
      await player.playQueue(many, 550);
      expect(player.current!.id, 't550');
      expect(player.queue, hasLength(echoMaxQueueTracks));
    });

    test('MEDIUM-5: explicit gated at play/play-next/add/upcoming', () async {
      manager.nsfw = false;
      await player.playQueue([track('a'), track('x', explicit: true), track('b')], 0);
      expect(player.queue.map((t) => t.id), ['a', 'b']);
      await player.playNext(track('x', explicit: true));
      await player.addToQueue(track('x', explicit: true));
      expect(player.queue.map((t) => t.id), ['a', 'b']);
      // A gated chosen track refuses without disturbing playback.
      await player.playQueue([track('x', explicit: true)], 0);
      expect(player.current!.id, 'a');
      expect(player.state, EchoPlaybackState.playing);
    });

    test('MEDIUM-5: gate closing purges upcoming explicit, keeps saved',
        () async {
      await player.playQueue(
        [track('a'), track('x', explicit: true), track('b')],
        0,
      );
      final eventsBefore = queueEvents.length;
      manager.nsfw = false;
      manager.handleNsfwGateClosed();
      await settle();
      expect(player.queue.map((t) => t.id), ['a', 'b']);
      expect(player.current!.id, 'a');
      expect(player.state, EchoPlaybackState.playing);
      // No queue-changed save: the persisted queue keeps the
      // explicit track for when the gate reopens.
      expect(queueEvents, hasLength(eventsBefore));
    });

    test('LOW: pause while resolving keeps the queue paused', () async {
      backend.openGate = Completer<void>();
      final playing = player.playQueue(tracks(['a', 'b']), 0);
      await settle();
      expect(player.state, EchoPlaybackState.resolving);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.queue.map((t) => t.id), ['a', 'b']);
      backend.openGate!.complete();
      backend.openGate = null;
      await playing;
      await settle();
      expect(player.state, EchoPlaybackState.paused);
      expect(backend.plays, 0);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'a');
    });

    test('LOW: stopForExtension purges its upcoming entries', () async {
      await player.playQueue([
        track('a'),
        track('b', extensionKey: 'repo@beta'),
        track('c'),
      ], 0);
      player.stopForExtension('repo@beta');
      expect(player.queue.map((t) => t.id), ['a', 'c']);
      expect(player.state, EchoPlaybackState.playing);
      player.stopForExtension('repo@alpha');
      await settle();
      expect(player.current, isNull);
      expect(player.state, EchoPlaybackState.idle);
    });

    test('LOW: restore replaces a queue left by another profile', () async {
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: tracks(['a']),
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.current!.id, 'a');
      manager.profile = 'other-1';
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: tracks(['b']),
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.paused);
    });

  });
}
