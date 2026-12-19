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
  bool isTrackPlayable(EchoTrack track, String? profileId,
      {String? viewerIdentity}) =>
      playable && (!track.isExplicit || nsfw);

  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
    String? viewerIdentity,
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

Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  // Real time too: queue persistence lands through Hive file IO
  // (unawaited saveQueue in the wiring), and zero-delay turns do
  // not wait for IO under parallel suite load — the purge write
  // had not landed when the saved queue was read (merge
  // gelombang5 suite, deterministic at concurrency=2).
  await Future<void>.delayed(const Duration(milliseconds: 30));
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
      // fix2 MEDIUM-6: every URL goes, even a watch-page URL
      // under an innocent key.
      expect(stored.containsKey('url'), isFalse);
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
        onQueueChanged: (queue, index, shuffle, repeat, sourceOrder, profileId) =>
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
      // The merged queue is published with the hidden
      // explicit track included, so the persisted queue
      // keeps it for when the gate reopens (fix2 MEDIUM-5).
      expect(queueEvents.length, greaterThan(eventsBefore));
      expect(queueEvents.last, 3);
      expect(player.hiddenCount, 1);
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
  group('R76 fix2 regressions', () {
    test('MEDIUM-6: every URL/key variant is stripped, safe data kept',
        () async {
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'title': 'Song A',
          'durationMs': 180000,
          'extras': {
            'seed': 'keep-me',
            'list': ['keep-too', 'https://cdn.example.test/x', 7],
          },
          // Sensitive keys in every spelling.
          'jwt': 'v1',
          'manifestUrl': 'v2',
          'src': 'v3',
          'sourceUrl': 'v4',
          'downloadUrl': 'v5',
          'playUrl': 'v6',
          'playback': 'v7',
          'tokenValue': 'v8',
          'authHeader': 'v9',
          'x-auth-token': 'v10',
          'bearer': 'v11',
          'sessionId': 'v12',
          'api_key': 'v13',
          'client_secret': 'v14',
          'private_key': 'v15',
          'cookieHeader': 'v16',
          'stream_link': 'v17',
          'hlsUrl': 'v18',
          'dashManifest': 'v19',
          'm3u8': 'v20',
          'endpoint': 'v21',
          'cdnUrl': 'v22',
          'href': 'v23',
          'link': 'v24',
          'uri': 'v25',
          'url': 'v26',
          'media': 'v27',
          'audio': 'v28',
          'file': 'v29',
          'signedUrl': 'v30',
          'refreshTokenValue': 'v31',
          'userId': 'v32',
          'host': 'v33',
          'referer': 'v34',
          'userAgent': 'v35',
          'headersList': 'v36',
          'playlistId': 'v37',
          'nested': {'deep': {'play_url': 'v38', 'seed': 'deep-keep'}},
          // Innocent keys, credential/URL values in every form.
          'a1': 'https://cdn.example.test/stream',
          'a2': '//cdn.example.test/stream',
          'a3': 'magnet:?xt=urn:btih:abc',
          'a4': 'data:audio/mp3;base64,AAAA',
          'a5': 'blob:https://example.test/123',
          'a6': 'www.example.test/watch',
          'a7': 'cdn.example.test/stream',
          'a8': 'https%3A%2F%2Fcdn.example.test%2Fx',
          'a9': 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.signaturepart',
          'a10': 'Bearer abcdefghijklmnopqrstuvwxyz',
          'a11': 'Ab3dEf6hIjKlMnOpQrStUvWxYz0123456789abcdEFGH',
          'a12': 'Authorization: Bearer abc',
          'a13': '?token=abc123',
          'a14': 'track.mp3',
          'a15': 'ftp://example.test/x',
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      expect(store.favorites.single.trackJson, {
        'id': 'a',
        'title': 'Song A',
        'durationMs': 180000,
        'extras': {
          'seed': 'keep-me',
          'list': ['keep-too', 7],
        },
        'nested': {
          'deep': {'seed': 'deep-keep'},
        },
      });
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      for (var i = 1; i <= 38; i++) {
        expect(raw, isNot(contains('v$i')), reason: 'v$i');
      }
      expect(raw, isNot(contains('example.test/stream')));
      expect(raw, isNot(contains('Bearer')));
      expect(raw, isNot(contains('eyJ')));
    });

    test('MEDIUM-5: saveQueue merge allows only pre-saved explicit',
        () async {
      await store.saveQueue(
        [track('x', explicit: true)],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      );
      nsfw = false;
      // Hidden snapshot merging back: allowed.
      expect(
        await store.saveQueue(
          [track('a'), track('x', explicit: true)],
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
        isTrue,
      );
      // A second occurrence was never saved: refused.
      expect(
        await store.saveQueue(
          [track('x', explicit: true), track('x', explicit: true)],
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
        isFalse,
      );
      // A brand-new explicit track while gated: refused.
      expect(
        await store.saveQueue(
          [track('a'), track('z', explicit: true)],
          0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
        isFalse,
      );
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
    });

    test('MEDIUM-7: playlists/history/favorites memoised per payload',
        () async {
      await store.toggleFavorite(track('a'));
      await store.createPlaylist('Mix', tracks: [track('b')]);
      await store.recordHistory(track('c'));
      expect(identical(store.favorites, store.favorites), isTrue);
      expect(identical(store.playlists, store.playlists), isTrue);
      expect(identical(store.history, store.history), isTrue);
      expect(
        identical(store.favoriteIdentities, store.favoriteIdentities),
        isTrue,
      );
      final before = store.playlists;
      nsfw = false;
      expect(identical(before, store.playlists), isFalse);
      expect(identical(store.playlists, store.playlists), isTrue);
      nsfw = true;
      await store.toggleFavorite(track('d'));
      expect(store.favorites.map((t) => t.id), ['d', 'a']);
    });

    test('LOW: savedQueue corrupt entries keep index/source mapping',
        () async {
      final box = Hive.box<dynamic>(EchoLibraryStore.boxName);
      await box.put(EchoLibraryStore.payloadKey, {
        'v': 1,
        'queue': {
          'tracks': [
            echoTrackToStored(track('a')),
            'junk',
            echoTrackToStored(track('b')),
            echoTrackToStored(track('c')),
          ],
          'index': 2,
          'shuffle': true,
          'repeat': 'off',
          'sourceOrder': [3, 2, 0, 1],
        },
      });
      final saved = store.savedQueue!;
      expect(saved.tracks.map((t) => t.id), ['a', 'b', 'c']);
      expect(saved.index, 1);
      expect(saved.tracks[saved.index].id, 'b');
      expect(saved.sourceOrder, [2, 1, 0]);
    });

    EchoPlayer wiredPlayer(_FakeManager manager, _FakeBackend backend) {
      return EchoPlayer(
        manager: manager,
        backend: backend,
        random: Random(7),
        onQueueChanged:
            (queue, index, shuffle, repeat, sourceOrder, profileId) {
              store.saveQueue(
                queue,
                index,
                shuffle: shuffle,
                repeat: repeat,
                sourceOrder: sourceOrder,
                expectedProfileId: profileId == null
                    ? null
                    : ProfileId(profileId),
              );
            },
      );
    }

    test('MEDIUM-5: purge then mutations preserve hidden snapshot',
        () async {
      final manager = _FakeManager();
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      await player.playQueue(
        [track('a'), track('x', explicit: true), track('b')],
        0,
      );
      await settle();
      expect(store.savedQueue!.tracks.map((t) => t.id), ['a', 'x', 'b']);
      nsfw = false;
      manager.nsfw = false;
      manager.handleNsfwGateClosed();
      await settle();
      expect(player.queue.map((t) => t.id), ['a', 'b']);
      expect(player.hiddenCount, 1);
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      // Mutations while gated must not overwrite the hidden x.
      player.moveInQueue(1, 0);
      await settle();
      expect(player.queue.map((t) => t.id), ['b', 'a']);
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      await player.playNext(track('y'));
      await settle();
      expect(player.queue.map((t) => t.id), ['b', 'a', 'y']);
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      player.setRepeat(EchoRepeatMode.all);
      await settle();
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      // Gate reopen restores x at its anchor (after a).
      nsfw = true;
      manager.nsfw = true;
      manager.handleNsfwGateReopened();
      await settle();
      expect(player.queue.map((t) => t.id), ['b', 'a', 'x', 'y']);
      expect(player.current!.id, 'a');
      expect(player.hiddenCount, 0);
    });

    test('MEDIUM-5: filtered restore then mutation preserves hidden',
        () async {
      await store.saveQueue(
        [track('a'), track('x', explicit: true), track('b')],
        0,
        shuffle: true,
        repeat: EchoRepeatMode.off,
        sourceOrder: [2, 0, 1],
      );
      nsfw = false;
      final saved = store.savedQueue!;
      expect(saved.tracks.map((t) => t.id), ['a', 'b']);
      expect(saved.hiddenTracks.single.track.id, 'x');
      expect(saved.sourceOrder, [1, 0]);
      final manager = _FakeManager()..nsfw = false;
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      player.restoreQueue(saved);
      expect(player.queue.map((t) => t.id), ['a', 'b']);
      expect(player.hiddenCount, 1);
      await player.addToQueue(track('y'));
      await settle();
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      nsfw = true;
      manager.nsfw = true;
      manager.handleNsfwGateReopened();
      await settle();
      expect(player.queue.map((t) => t.id), ['a', 'x', 'b', 'y']);
      expect(player.state, EchoPlaybackState.paused);
    });

    test('MEDIUM-3: reorder while shuffled survives unshuffle, all seeds',
        () async {
      for (var seed = 0; seed < 30; seed++) {
        final manager = _FakeManager();
        final backend = _FakeBackend();
        final player = EchoPlayer(
          manager: manager,
          backend: backend,
          random: Random(seed),
        );
        player.setShuffle(true);
        await player.playQueue(
          [for (var i = 0; i < 8; i++) track('t$i')],
          seed % 8,
        );
        final from = (seed * 3 + 1) % 8;
        var to = (seed * 5 + 2) % 8;
        if (to == from) to = (to + 1) % 8;
        player.moveInQueue(from, to);
        final arranged = player.queue.map((t) => t.id).toList();
        final currentId = player.current!.id;
        player.setShuffle(false);
        expect(
          player.queue.map((t) => t.id),
          arranged,
          reason: 'seed $seed move $from->$to',
        );
        expect(player.current!.id, currentId, reason: 'seed $seed');
        player.dispose();
      }
    });

    test('MEDIUM-3: snapshot sourceOrder restores unshuffle order',
        () async {
      final manager = _FakeManager();
      final backend = _FakeBackend();
      List<EchoTrack>? eventQueue;
      List<int>? eventSource;
      var eventIndex = -1;
      final player = EchoPlayer(
        manager: manager,
        backend: backend,
        random: Random(7),
        onQueueChanged:
            (queue, index, shuffle, repeat, sourceOrder, profileId) {
              eventQueue = queue;
              eventIndex = index;
              eventSource = sourceOrder;
            },
      );
      addTearDown(player.dispose);
      player.setShuffle(true);
      await player.playQueue(
        [track('a'), track('b'), track('c'), track('d'), track('e')],
        2,
      );
      final sourceIds = [for (final i in eventSource!) eventQueue![i].id];
      expect(sourceIds, ['a', 'b', 'c', 'd', 'e']);
      await store.saveQueue(
        eventQueue!,
        eventIndex,
        shuffle: true,
        repeat: EchoRepeatMode.off,
        sourceOrder: eventSource!,
      );
      final saved = store.savedQueue!;
      expect(saved.sourceOrder, eventSource);
      final restored = EchoPlayer(
        manager: _FakeManager(),
        backend: _FakeBackend(),
        random: Random(1),
      );
      addTearDown(restored.dispose);
      restored.restoreQueue(saved);
      expect(restored.current!.id, 'c');
      restored.setShuffle(false);
      expect(restored.queue.map((t) => t.id), ['c', 'a', 'b', 'd', 'e']);
    });

    test('LOW: all-gated restore clears old queue; reopen restores',
        () async {
      final manager = _FakeManager();
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      await player.playQueue([track('a')], 0);
      await settle();
      manager.profile = 'other-1';
      manager.nsfw = false;
      nsfw = false;
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [track('x', explicit: true)],
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.current, isNull);
      expect(player.queue, isEmpty);
      expect(player.hiddenCount, 1);
      expect(player.state, EchoPlaybackState.idle);
      manager.nsfw = true;
      nsfw = true;
      manager.handleNsfwGateReopened();
      await settle();
      expect(player.queue.map((t) => t.id), ['x']);
      expect(player.current!.id, 'x');
      expect(player.state, EchoPlaybackState.paused);
    });

    test('LOW: stopForExtension keeps other persisted tracks', () async {
      final manager = _FakeManager();
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      await player.playQueue([
        track('a'),
        track('b', extensionKey: 'repo@beta'),
        track('c'),
      ], 0);
      await settle();
      player.stopForExtension('repo@beta');
      await settle();
      expect(player.queue.map((t) => t.id), ['a', 'c']);
      expect(store.savedQueue!.tracks.map((t) => t.id), ['a', 'c']);
      // Current track's extension stops: others survive,
      // paused, in live queue and persisted snapshot.
      player.stopForExtension('repo@alpha');
      await settle();
      expect(player.queue, isEmpty);
      expect(player.current, isNull);
      expect(store.savedQueue, isNull);

      await player.playQueue([
        track('a'),
        track('b', extensionKey: 'repo@beta'),
        track('c'),
      ], 0);
      await settle();
      player.stopForExtension('repo@alpha');
      await settle();
      expect(player.queue.map((t) => t.id), ['b']);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.paused);
      expect(store.savedQueue!.tracks.map((t) => t.id), ['b']);
    });
    test('MEDIUM-5: gate closes on current, mutation, reopen restores',
        () async {
      final manager = _FakeManager();
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      await player.playQueue(
        [track('a'), track('x', explicit: true), track('b')],
        1,
      );
      await settle();
      nsfw = false;
      manager.nsfw = false;
      manager.handleNsfwGateClosed();
      await settle();
      expect(player.queue.map((t) => t.id), ['a', 'b']);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.paused);
      expect(player.hiddenCount, 1);
      await player.removeFromQueue(0);
      await settle();
      expect(player.queue.map((t) => t.id), ['b']);
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      nsfw = true;
      manager.nsfw = true;
      manager.handleNsfwGateReopened();
      await settle();
      expect(player.queue.map((t) => t.id), ['x', 'b']);
      expect(player.current!.id, 'b');
    });

    test('fix3 MEDIUM-6: layered decoding exposes hidden secrets',
        () async {
      String b64(String v) => base64Encode(utf8.encode(v));
      String b64url(String v) => base64UrlEncode(utf8.encode(v));
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'title': 'Song A',
          'extras': {'seed': 'keep-me', 'width': '300'},
          // fix3 key family.
          'passkey': 'k1',
          'hmacValue': 'k2',
          'digest': 'k3',
          'nonce': 'k4',
          'salt': 'k5',
          'checksum': 'k6',
          'embed': 'k7',
          'redirect': 'k8',
          'location': 'k9',
          'magnet': 'k10',
          'mp3': 'k11',
          'dl': 'k12',
          'download_link': 'k13',
          // Obfuscated spellings of a known root.
          'ｔｏｋｅｎ': 'k14', // fullwidth
          't\u043Eken': 'k15', // Cyrillic o
          'tok%65n': 'k16', // percent
          'tok%2565n': 'k17', // double percent
          b64('token'): 'k18', // base64 key
          't0ken': 'k19', // leetspeak
          r't\u006fken': 'k20', // unicode escape
          // Innocent keys, credential values (fix3 family).
          'v1': 'Auth: hunter2value',
          'v2': 'Proxy-Authorization: Basic abc123value',
          'v3': 'sessionid=abc123value',
          'v4': 'PHPSESSID=abc123value; Path=/',
          'v5': 'sid=abc123value',
          'v6': 'hdnea=exp=9999999999~hmac=abc123value',
          'v7': 'X-Amz-Signature=abc123value',
          'v8': 'https%253A%252F%252Fcdn.example.test%252Fx',
          'v9': r'\\fileserver\share\track',
          'v10': b64url('https://cdn.example.test/x.mp3'),
          'v11': b64(b64('https://cdn.example.test/y')),
          'v12': Uri.encodeComponent(
            b64('magnet:?xt=urn:btih:abc123value'),
          ),
          'v13': 'https:\\\\cdn.example.test\\x',
          'v14': '/embed/abc123value',
          'v15': b64('Authorization: Bearer abc123value'),
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      expect(store.favorites.single.trackJson, {
        'id': 'a',
        'title': 'Song A',
        'extras': {'seed': 'keep-me', 'width': '300'},
      });
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      for (var i = 1; i <= 20; i++) {
        expect(raw, isNot(contains('k$i')), reason: 'k$i');
      }
      expect(raw, isNot(contains('abc123value')));
      expect(raw, isNot(contains('hunter2value')));
      expect(raw, isNot(contains('cdn.example.test/x')));
    });

    test('fix3 MEDIUM-6: cover allowlist rejects non-image forms',
        () async {
      EchoTrack withCover(String cover) => EchoTrack(
        extensionKey: 'repo@alpha',
        id: 'a',
        title: 'Song a',
        artists: const ['Fixture Artist'],
        coverUrl: cover,
        isExplicit: false,
        trackJson: const {'id': 'a'},
      );
      String? storedCover(String cover) =>
          echoTrackToStored(withCover(cover))?['coverUrl'] as String?;
      // Image allowlist: plain and image-sizing query kept.
      expect(
        storedCover('https://cdn.example.test/c.png'),
        'https://cdn.example.test/c.png',
      );
      expect(
        storedCover('https://cdn.example.test/c.jpg?w=300&h=300'),
        isNotNull,
      );
      expect(
        storedCover('https://cdn.example.test/media/c.webp?format=webp'),
        isNotNull,
      );
      for (final bad in [
        'https://cdn.example.test/c.png#token=abc',
        'https://cdn.example.test/c.png?token=abc',
        'https://cdn.example.test/c.png?redirect=https://evil.test/x',
        'https://cdn.example.test/c.png?foo=bar',
        'https://cdn.example.test/stream/c.png',
        'https://cdn.example.test/dl/c.png',
        'https://cdn.example.test/embed/c.png',
        'https://cdn.example.test/c.mp3',
        'https://cdn.example.test/c.mp3.png',
        'https://cdn.example.test/cover',
        'https://cdn.example.test/c.png%3Ftoken%3Dabc',
        'https://cdn.example.test/c.svg',
        'https://cdn.example.test/c.png?w=https%3A%2F%2Fevil.test',
      ]) {
        expect(storedCover(bad), isNull, reason: bad);
      }
    });

    test('fix3 MEDIUM-7: favoriteIdentities is unmodifiable', () async {
      await store.toggleFavorite(track('a'));
      final identities = store.favoriteIdentities;
      expect(() => identities.add('repo@alpha\nzzz'), throwsUnsupportedError);
      expect(() => identities.clear(), throwsUnsupportedError);
      expect(identical(identities, store.favoriteIdentities), isTrue);
      expect(store.isFavorite(track('a')), isTrue);
    });

    test('fix3 MEDIUM-5: playNext on all-gated queue keeps hidden',
        () async {
      await store.saveQueue(
        [track('x', explicit: true)],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      );
      nsfw = false;
      final manager = _FakeManager()..nsfw = false;
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      player.restoreQueue(store.savedQueue!);
      expect(player.queue, isEmpty);
      expect(player.hiddenCount, 1);
      await player.playNext(track('y'));
      await settle();
      expect(player.queue.map((t) => t.id), ['y']);
      expect(player.current!.id, 'y');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.hiddenCount, 1);
      expect(store.savedQueue!.tracks.map((t) => t.id), ['y']);
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      nsfw = true;
      manager.nsfw = true;
      manager.handleNsfwGateReopened();
      await settle();
      expect(player.queue.map((t) => t.id), ['x', 'y']);
      expect(player.current!.id, 'y');
      expect(player.hiddenCount, 0);
    });

    test('fix3 MEDIUM-5: addToQueue on all-gated queue keeps hidden',
        () async {
      await store.saveQueue(
        [track('x', explicit: true)],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      );
      nsfw = false;
      final manager = _FakeManager()..nsfw = false;
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      player.restoreQueue(store.savedQueue!);
      expect(player.queue, isEmpty);
      await player.addToQueue(track('y'));
      await settle();
      expect(player.queue.map((t) => t.id), ['y']);
      expect(player.hiddenCount, 1);
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      nsfw = true;
      manager.nsfw = true;
      manager.handleNsfwGateReopened();
      await settle();
      expect(player.queue.map((t) => t.id), ['x', 'y']);
      expect(player.current!.id, 'y');
    });

    test('fix3 MEDIUM-5: next at visible end keeps hidden upcoming',
        () async {
      final manager = _FakeManager();
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      await player.playQueue(
        [track('a'), track('x', explicit: true)],
        0,
      );
      await settle();
      nsfw = false;
      manager.nsfw = false;
      manager.handleNsfwGateClosed();
      await settle();
      expect(player.queue.map((t) => t.id), ['a']);
      expect(player.hiddenCount, 1);
      await player.next();
      await settle();
      // Not stop-cleared: queue, hidden and snapshot survive.
      expect(player.queue.map((t) => t.id), ['a']);
      expect(player.current!.id, 'a');
      expect(player.state, EchoPlaybackState.paused);
      expect(player.hiddenCount, 1);
      expect(store.savedQueue!.tracks.map((t) => t.id), ['a']);
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      nsfw = true;
      manager.nsfw = true;
      manager.handleNsfwGateReopened();
      await settle();
      expect(player.queue.map((t) => t.id), ['a', 'x']);
      expect(player.current!.id, 'a');
    });

    test('fix3 MEDIUM-5: completion at visible end keeps hidden',
        () async {
      final manager = _FakeManager();
      final backend = _FakeBackend();
      final player = wiredPlayer(manager, backend);
      addTearDown(player.dispose);
      await player.playQueue(
        [track('a'), track('x', explicit: true)],
        0,
      );
      await settle();
      nsfw = false;
      manager.nsfw = false;
      manager.handleNsfwGateClosed();
      await settle();
      expect(player.state, EchoPlaybackState.playing);
      backend.completedCtrl.add(true);
      await settle();
      expect(player.queue.map((t) => t.id), ['a']);
      expect(player.current!.id, 'a');
      expect(player.state, EchoPlaybackState.paused);
      expect(player.hiddenCount, 1);
      expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
      nsfw = true;
      manager.nsfw = true;
      manager.handleNsfwGateReopened();
      await settle();
      expect(player.queue.map((t) => t.id), ['a', 'x']);
    });

    test('fix4 MEDIUM-5: head/middle hidden survives next/completion',
        () async {
      // Head hidden: x precedes every visible track.
      // Middle hidden: x sits between a and b, already
      // passed once b is current. In both shapes the
      // visible end (manual next and automatic completion)
      // must preserve queue, hidden and snapshot whole —
      // never stop()-clear them (fix4).
      for (final head in [true, false]) {
        for (final completion in [false, true]) {
          final manager = _FakeManager();
          final backend = _FakeBackend();
          final player = wiredPlayer(manager, backend);
          addTearDown(player.dispose);
          await player.playQueue(
            head
                ? [track('x', explicit: true), track('a'), track('b')]
                : [track('a'), track('x', explicit: true), track('b')],
            head ? 1 : 0,
          );
          await settle();
          nsfw = false;
          manager.nsfw = false;
          manager.handleNsfwGateClosed();
          await settle();
          expect(player.queue.map((t) => t.id), ['a', 'b'],
              reason: 'head=$head completion=$completion');
          expect(player.hiddenCount, 1);
          // Move to the last visible track, then end it.
          await player.next();
          await settle();
          expect(player.current!.id, 'b');
          expect(player.state, EchoPlaybackState.playing);
          if (completion) {
            backend.completedCtrl.add(true);
            await settle();
          } else {
            await player.next();
            await settle();
          }
          expect(player.queue.map((t) => t.id), ['a', 'b'],
              reason: 'head=$head completion=$completion');
          expect(player.current!.id, 'b');
          expect(player.state, EchoPlaybackState.paused);
          expect(player.hiddenCount, 1);
          expect(store.savedQueue!.tracks.map((t) => t.id), ['a', 'b']);
          expect(store.savedQueue!.hiddenTracks.single.track.id, 'x');
          // Reopening restores x at its exact place.
          nsfw = true;
          manager.nsfw = true;
          manager.handleNsfwGateReopened();
          await settle();
          expect(
            player.queue.map((t) => t.id),
            head ? ['x', 'a', 'b'] : ['a', 'x', 'b'],
            reason: 'head=$head completion=$completion',
          );
          expect(player.current!.id, 'b');
          expect(player.hiddenCount, 0);
          await player.stop();
          await settle();
        }
      }
    });

    test('fix4 MEDIUM-6: compound credential assignments dropped',
        () async {
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'title': 'Song A',
          'extras': {
            'seed': 'keep-me',
            'width': '300',
            'note': 'author=Fixture Artist',
            'sort': 'sort_key=title',
            'owner': 'user_id=fixture-1',
            'word': 'tokenizer=fast',
          },
          // Compound names, every separator spelling.
          'v1': 'auth_token=abc123value',
          'v2': 'x-auth-token: abc123value',
          'v3': 'client-secret=abc123value',
          'v4': 'refresh-token=abc123value',
          'v5': 'csrf_token=abc123value',
          'v6': 'secret_key=abc123value',
          'v7': 'private-key=abc123value',
          'v8': '"auth_token": "abc123value"',
          'v9': 'auth.token=abc123value',
          'v10': 'authToken=abc123value',
          'v11': 'authtoken=abc123value',
          'v12': 'clientsecret=abc123value',
          'v13': 'X-Auth-Token abc123value',
          'v14': 'session_token=abc123value; Path=/',
          'v15': 'api_token=abc123value',
          'v16': 'access_key=abc123value',
          'v17': 'id_token=abc123value',
          'v18': 'bearer_token=abc123value',
          'v19': 'password_hash=abc123value',
          'v20': 'x_amz_signature=abc123value',
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      final stored = store.favorites.single.trackJson;
      expect(stored['extras'], {
        'seed': 'keep-me',
        'width': '300',
        'note': 'author=Fixture Artist',
        'sort': 'sort_key=title',
        'owner': 'user_id=fixture-1',
        'word': 'tokenizer=fast',
      });
      for (var i = 1; i <= 20; i++) {
        expect(stored.containsKey('v$i'), isFalse, reason: 'v$i');
      }
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
    });

    test('fix5: padded/repeated-separator, digit-suffix and '
        'mytoken assignments dropped, innocent kept', () async {
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'title': 'Song A',
          'extras': {
            'seed': 'keep-me',
            'note': 'author=Fixture Artist',
            'padded': '_author=Fixture Artist',
            'repeated': 'author__id=fixture-1',
            'hyphens': 'author--id=fixture-1',
            'digit': 'author1=Fixture Artist',
            'word': 'tokenizer1=fast',
            'possessive': 'mytokenizer=fast',
            'office': 'secretary1=Fixture Artist',
            'live': 'authentic1=live',
            'flag': 'passwordless=enabled',
            'mine': 'myauthor=Fixture Artist',
            'sort': 'sort_key1=title',
            'owner': 'user_id=fixture-1',
            'width': 'width=300',
          },
          // Separator padding / repeated separators (fix5).
          'v1': '_auth_token=abc123value',
          'v2': 'auth__token=abc123value',
          'v3': 'auth--token=abc123value',
          'v4': '"_auth_token": "abc123value"',
          'v5': 'auth__token: abc123value',
          'v6': '_auth_token abc123value',
          'v7': 'auth--token abc123value',
          'v8': '__auth__token__=abc123value',
          // Digit-suffixed credential names (fix5).
          'v9': 'password1=abc123value',
          'v10': 'token1=abc123value',
          'v11': 'secret123=abc123value',
          'v12': 'auth123=abc123value',
          'v13': 'auth_token1=abc123value',
          // Possessive concatenated name (fix5).
          'v14': 'mytoken=abc123value',
          'v15': 'mytoken1=abc123value',
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      final stored = store.favorites.single.trackJson;
      expect(stored['extras'], {
        'seed': 'keep-me',
        'note': 'author=Fixture Artist',
        'padded': '_author=Fixture Artist',
        'repeated': 'author__id=fixture-1',
        'hyphens': 'author--id=fixture-1',
        'digit': 'author1=Fixture Artist',
        'word': 'tokenizer1=fast',
        'possessive': 'mytokenizer=fast',
        'office': 'secretary1=Fixture Artist',
        'live': 'authentic1=live',
        'flag': 'passwordless=enabled',
        'mine': 'myauthor=Fixture Artist',
        'sort': 'sort_key1=title',
        'owner': 'user_id=fixture-1',
        'width': 'width=300',
      });
      for (var i = 1; i <= 15; i++) {
        expect(stored.containsKey('v$i'), isFalse, reason: 'v$i');
      }
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
    });

    test('fix6: digit-prefix, dollar/at padding, digit-infix and '
        'wrapped assignments dropped, innocent kept', () async {
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'title': 'Song A',
          'extras': {
            'seed': 'keep-me',
            'dollarNote': r'$author=Fixture Artist',
            'atNote': '@author=Fixture Artist',
            'digitNote': '1author=Fixture Artist',
            'dollarWidth': r'$width=300',
            'atWidth': '@width=300',
            'digitWidth': '123width=300',
            'parenNote': '(author)=Fixture Artist',
            'interpNote': r'${author}=Fixture Artist',
            'interpWidth': r'${width}=300',
            'parenWidth': '(width)=300',
            'digitInfixNote': 'author1a=Fixture Artist',
            'digitInfixWord': 'tokenizer1a=fast',
            'dollarWord': r'$tokenizer=fast',
            'atOffice': '@secretary=Fixture Artist',
            'digitWord': '1tokenizer=fast',
            'sortDigit': 'sort1key=title',
            'ownerDigit': 'user1id=fixture-1',
            'flag': 'passwordless=enabled',
            'live': 'authentic1=live',
            'bareParenNote': '(author)',
            'bareInterpNote': r'${author}',
            'bareInterpWidth': r'${width}',
            'titleWord': 'Token Ring',
            'bareDollarNote': r'$author',
            'bareAtNote': '@author',
            'bareDigitNote': '1author',
            'bareDollarWidth': r'$width',
            'bareParenWidth': '(width)',
            'trailingDollarNote': r'author$=Fixture Artist',
            'trailingAtWidth': 'width@=300',
            'parenWord': '(tokenizer)=fast',
            'interpOffice': r'${secretary}=Fixture Artist',
            'angleWidth': '<width>=300',
            'spaceDollarNote': r'$author Fixture Artist',
            'spaceDigitNote': '1author Fixture Artist',
            'spaceParenNote': '(author) Fixture Artist',
            'spaceInterpWidth': r'${width} 300',
            'bareDigitInfixNote': 'author1a',
          },
          // Digit-prefixed credential names (fix6).
          'v1': '1token=abc123value',
          'v2': '123password=abc123value',
          'v3': '1auth_token=abc123value',
          'v4': '"1token": "abc123value"',
          'v5': '123password: abc123value',
          'v6': '1auth_token abc123value',
          // Dollar/at padding on the credential name (fix6).
          'v7': r'$auth_token=abc123value',
          'v8': '@auth_token=abc123value',
          'v9': r'$token=abc123value',
          'v10': '@token=abc123value',
          'v11': r'$auth_token: abc123value',
          'v12': '@token: abc123value',
          'v13': r'$auth_token abc123value',
          'v14': r'$$token=abc123value',
          'v15': r'$@auth_token=abc123value',
          'v16': r'$_auth_token=abc123value',
          // Digit infix inside the credential name (fix6).
          'v17': 'password1a=abc123value',
          'v18': 'auth1token=abc123value',
          'v19': 'token123auth=abc123value',
          'v20': 'password1a: abc123value',
          'v21': 'auth1token abc123value',
          // Wrapped credential names (fix6).
          'v22': '(auth_token)=abc123value',
          'v23': r'${auth_token}=abc123value',
          'v24': '(auth_token): abc123value',
          'v25': r'${auth_token}: abc123value',
          'v26': '(auth_token) abc123value',
          'v27': r'${auth_token} abc123value',
          'v28': '[auth_token]=abc123value',
          'v29': '{auth_token}=abc123value',
          'v30': '"(auth_token)": "abc123value"',
          'v31': '(auth_token)',
          'v32': r'${auth_token}',
          'v33': r'${token}',
          // Padding/digit/wrapper combinations (fix6).
          'v34': r'$1token=abc123value',
          'v35': '@123password=abc123value',
          'v36': '(1auth_token)=abc123value',
          'v37': r'${1token}=abc123value',
          'v38': r'($auth_token)=abc123value',
          'v39': '@password1a=abc123value',
          'v40': r'@@token=abc123value',
          'v41': r'@$auth_token=abc123value',
          'v42': r'token$=abc123value',
          'v43': 'auth_token@=abc123value',
          'v44': 'password123abc=abc123value',
          'v45': 'secret1x=abc123value',
          'v46': 'token1a=abc123value',
          'v47': '(token)=abc123value',
          'v48': r'${password}=abc123value',
          'v49': '<auth_token>=abc123value',
          'v50': '( auth_token ) = abc123value',
          'v51': r'${auth_token} => abc123value',
          'v52': r'$token abc123value',
          'v53': '@token abc123value',
          'v54': '1token abc123value',
          'v55': '(token) abc123value',
          'v56': r'${token} abc123value',
          'v57': 'password1a abc123value',
          'v58': r'$token',
          'v59': '@token',
          'v60': '1token',
          'v61': '123password',
          'v62': 'password1a',
          'v63': '(token)',
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      final stored = store.favorites.single.trackJson;
      expect(stored['extras'], {
        'seed': 'keep-me',
        'dollarNote': r'$author=Fixture Artist',
        'atNote': '@author=Fixture Artist',
        'digitNote': '1author=Fixture Artist',
        'dollarWidth': r'$width=300',
        'atWidth': '@width=300',
        'digitWidth': '123width=300',
        'parenNote': '(author)=Fixture Artist',
        'interpNote': r'${author}=Fixture Artist',
        'interpWidth': r'${width}=300',
        'parenWidth': '(width)=300',
        'digitInfixNote': 'author1a=Fixture Artist',
        'digitInfixWord': 'tokenizer1a=fast',
        'dollarWord': r'$tokenizer=fast',
        'atOffice': '@secretary=Fixture Artist',
        'digitWord': '1tokenizer=fast',
        'sortDigit': 'sort1key=title',
        'ownerDigit': 'user1id=fixture-1',
        'flag': 'passwordless=enabled',
        'live': 'authentic1=live',
        'bareParenNote': '(author)',
        'bareInterpNote': r'${author}',
        'bareInterpWidth': r'${width}',
        'titleWord': 'Token Ring',
        'bareDollarNote': r'$author',
        'bareAtNote': '@author',
        'bareDigitNote': '1author',
        'bareDollarWidth': r'$width',
        'bareParenWidth': '(width)',
        'trailingDollarNote': r'author$=Fixture Artist',
        'trailingAtWidth': 'width@=300',
        'parenWord': '(tokenizer)=fast',
        'interpOffice': r'${secretary}=Fixture Artist',
        'angleWidth': '<width>=300',
        'spaceDollarNote': r'$author Fixture Artist',
        'spaceDigitNote': '1author Fixture Artist',
        'spaceParenNote': '(author) Fixture Artist',
        'spaceInterpWidth': r'${width} 300',
        'bareDigitInfixNote': 'author1a',
      });
      for (var i = 1; i <= 63; i++) {
        expect(stored.containsKey('v$i'), isFalse, reason: 'v$i');
      }
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
    });

    test('fix7: %!~*^` padding assignment/header/bare/ekor, '
        'spaced wrapper mid-text, glued interpolation, '
        r'password$1, leet t0ken/passw0rd and mid-text '
        'token-> dropped, innocent kept', () async {
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'title': 'Song A',
          'extras': {
            'seed': 'keep-me',
            'pctNote': '%author=Fixture Artist',
            'bangNote': '!author=Fixture Artist',
            'tildeWidth': '~width=300',
            'starNote': '*author=Fixture Artist',
            'caretWidth': '^width=300',
            'tickNote': '`author`=Fixture Artist',
            'pctEkor': 'author%=Fixture Artist',
            'bangEkor': 'width!=300',
            'tildeEkor': 'author~=Fixture Artist',
            'starEkor': 'width*=300',
            'caretEkor': 'author^=Fixture Artist',
            'tickEkor': 'width`=300',
            'pctSpace': '%author Fixture Artist',
            'bangSpace': '!width 300',
            'tildeSpace': '~author Fixture Artist',
            'starSpace': '*width 300',
            'caretSpace': '^author Fixture Artist',
            'tickSpace': '`width` 300',
            'pctBare': '%author',
            'bangBare': '!width',
            'tildeBare': '~author',
            'starBare': '*width',
            'caretBare': '^author',
            'tickBare': '`author`',
            'pctBareEkor': 'author%',
            'bangBareEkor': 'width!',
            'tildeBareEkor': 'author~',
            'starBareEkor': 'width*',
            'caretBareEkor': 'author^',
            'tickBareEkor': 'width`',
            'midEkorNote': 'Song author% live',
            'midEkorWidth': 'Song width! live',
            'midEkorTilde': 'Song author~ live',
            'wrapSpaceNote': 'Song ( author ) Live',
            'wrapSpaceWidth': r'Song ${ width } Live',
            'wrapSpaceWord': 'Song [ tokenizer ] Live',
            'wrapSpaceOffice': 'Song { secretary } Live',
            'wrapSpaceAngle': 'Song < author > Live',
            'wrapSpaceNum': 'Song ( width ) 300',
            'gluedNote': r'Song${author}Live',
            'gluedWidth': r'Song${width}300',
            'gluedTemplate': 'Song{{author}}Live',
            'gluedLeet': r'x${auth0r}y',
            'dollarOneNote': r'author$1=Fixture Artist',
            'dollarOneWidth': r'width$1=300',
            'dollarOneSpace': r'author$1 Fixture Artist',
            'dollarOneBare': r'author$1',
            'dollarOneMid': r'Song author$1 live',
            'dollarOneWrap': r'${author$1}',
            'leetNote': 'auth0r=Fixture Artist',
            'leetWord': 't0kenizer=fast',
            'leetOffice': 's3cretary=Fixture Artist',
            'leetFlag': 'passw0rdless=enabled',
            'leetLive': 'auth3ntic=live',
            'leetSpace': 'auth0r Fixture Artist',
            'leetBareWord': 't0kenizer',
            'leetBareNote': 'auth0r',
            'leetMidNote': 'Song auth0r live',
            'leetMidWord': 'Song t0kenizer live',
            'leetWrap': r'${auth0r}',
            'leetWrapSpace': 'Song ( auth0r ) Live',
            'arrowNote': 'Song author->Fixture Artist',
            'arrowBareNote': 'author->Fixture Artist',
            'arrowWidth': 'Song width -> 300',
            'arrowLeet': 'Song auth0r->Fixture Artist',
            'arrowDollarOne': r'Song author$1->Fixture Artist',
            'arrowPct': 'Song %author->Fixture Artist',
            'midSpaceNote': 'Song author_id Fixture Artist',
            'midSpaceWidth': 'Song width 300',
            'midTitle': 'Song Token Ring',
            'titleWord': 'Token Ring',
            'arrowTitle': 'Song -> Live',
          },
          'v1': '%token=abc123value',
          'v2': '!auth_token=abc123value',
          'v3': '~password: abc123value',
          'v4': '*token=abc123value',
          'v5': '^auth_token=abc123value',
          'v6': '`token`=abc123value',
          'v7': '%%token=abc123value',
          'v8': '%!auth_token=abc123value',
          'v9': '%token abc123value',
          'v10': '!auth_token abc123value',
          'v11': '~password abc123value',
          'v12': '*token abc123value',
          'v13': '^auth_token abc123value',
          'v14': '`token` abc123value',
          'v15': '%token',
          'v16': '!auth_token',
          'v17': '~password',
          'v18': '*token',
          'v19': '^auth_token',
          'v20': '`token`',
          'v21': '*token*',
          'v22': 'token%=abc123value',
          'v23': 'auth_token!=abc123value',
          'v24': 'password~=abc123value',
          'v25': 'token*=abc123value',
          'v26': 'auth_token^=abc123value',
          'v27': 'token`=abc123value',
          'v28': 'token%1=abc123value',
          'v29': 'token% abc123value',
          'v30': 'auth_token! abc123value',
          'v31': 'password~ abc123value',
          'v32': 'token%',
          'v33': 'auth_token!',
          'v34': 'password~',
          'v35': 'Song token% live',
          'v36': 'Song auth_token! live',
          'v37': 'Song password~ live',
          'v38': 'Song ( auth_token ) Live',
          'v39': r'Song ${ token } Live',
          'v40': 'Song [ auth_token ] Live',
          'v41': 'Song { password } Live',
          'v42': 'Song < auth_token > Live',
          'v43': 'Song ( %auth_token ) Live',
          'v44': 'Song ( t0ken ) Live',
          'v45': r'Song${auth_token}Live',
          'v46': r'Song${token}Live',
          'v47': r'Song${password}Live',
          'v48': r'x${t0ken}y',
          'v49': r'Song${ token }Live',
          'v50': 'Song{{token}}Live',
          'v51': 'Song#{token}Live',
          'v52': 'Song%{token}Live',
          'v53': r'password$1=abc123value',
          'v54': r'password$1: abc123value',
          'v55': r'password$1 abc123value',
          'v56': r'password$1',
          'v57': r'Song password$1 live',
          'v58': r'${password$1}',
          'v59': r'(password$1)',
          'v60': r'token$1=abc123value',
          'v61': r'auth_token$2=abc123value',
          'v62': 't0ken=abc123value',
          'v63': 'passw0rd=abc123value',
          'v64': 't0ken: abc123value',
          'v65': 'passw0rd abc123value',
          'v66': 't0ken',
          'v67': 'passw0rd',
          'v68': 'Song t0ken live',
          'v69': 'Song passw0rd live',
          'v70': 'auth_t0ken=abc123value',
          'v71': 't0ken1=abc123value',
          'v72': r'${t0ken}',
          'v73': '%passw0rd',
          'v74': 's3cret=abc123value',
          'v75': 'Song token->abc123value',
          'v76': 'token->abc123value',
          'v77': 'Song token -> abc123value',
          'v78': 'Song auth_token->abc123value',
          'v79': 'Song %token->abc123value',
          'v80': 'Song t0ken->abc123value',
          'v81': r'Song password$1->abc123value',
          'v82': 'Song (auth_token)->abc123value',
          'v83': 'Song auth_token abc123value live',
          'v84': 'Song t0ken abc123value live',
          'v85': 'auth0r_token=abc123value',
          'v86': 'Song ( token ) Live',
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      final stored = store.favorites.single.trackJson;
      expect(stored['extras'], {
        'seed': 'keep-me',
        'pctNote': '%author=Fixture Artist',
        'bangNote': '!author=Fixture Artist',
        'tildeWidth': '~width=300',
        'starNote': '*author=Fixture Artist',
        'caretWidth': '^width=300',
        'tickNote': '`author`=Fixture Artist',
        'pctEkor': 'author%=Fixture Artist',
        'bangEkor': 'width!=300',
        'tildeEkor': 'author~=Fixture Artist',
        'starEkor': 'width*=300',
        'caretEkor': 'author^=Fixture Artist',
        'tickEkor': 'width`=300',
        'pctSpace': '%author Fixture Artist',
        'bangSpace': '!width 300',
        'tildeSpace': '~author Fixture Artist',
        'starSpace': '*width 300',
        'caretSpace': '^author Fixture Artist',
        'tickSpace': '`width` 300',
        'pctBare': '%author',
        'bangBare': '!width',
        'tildeBare': '~author',
        'starBare': '*width',
        'caretBare': '^author',
        'tickBare': '`author`',
        'pctBareEkor': 'author%',
        'bangBareEkor': 'width!',
        'tildeBareEkor': 'author~',
        'starBareEkor': 'width*',
        'caretBareEkor': 'author^',
        'tickBareEkor': 'width`',
        'midEkorNote': 'Song author% live',
        'midEkorWidth': 'Song width! live',
        'midEkorTilde': 'Song author~ live',
        'wrapSpaceNote': 'Song ( author ) Live',
        'wrapSpaceWidth': r'Song ${ width } Live',
        'wrapSpaceWord': 'Song [ tokenizer ] Live',
        'wrapSpaceOffice': 'Song { secretary } Live',
        'wrapSpaceAngle': 'Song < author > Live',
        'wrapSpaceNum': 'Song ( width ) 300',
        'gluedNote': r'Song${author}Live',
        'gluedWidth': r'Song${width}300',
        'gluedTemplate': 'Song{{author}}Live',
        'gluedLeet': r'x${auth0r}y',
        'dollarOneNote': r'author$1=Fixture Artist',
        'dollarOneWidth': r'width$1=300',
        'dollarOneSpace': r'author$1 Fixture Artist',
        'dollarOneBare': r'author$1',
        'dollarOneMid': r'Song author$1 live',
        'dollarOneWrap': r'${author$1}',
        'leetNote': 'auth0r=Fixture Artist',
        'leetWord': 't0kenizer=fast',
        'leetOffice': 's3cretary=Fixture Artist',
        'leetFlag': 'passw0rdless=enabled',
        'leetLive': 'auth3ntic=live',
        'leetSpace': 'auth0r Fixture Artist',
        'leetBareWord': 't0kenizer',
        'leetBareNote': 'auth0r',
        'leetMidNote': 'Song auth0r live',
        'leetMidWord': 'Song t0kenizer live',
        'leetWrap': r'${auth0r}',
        'leetWrapSpace': 'Song ( auth0r ) Live',
        'arrowNote': 'Song author->Fixture Artist',
        'arrowBareNote': 'author->Fixture Artist',
        'arrowWidth': 'Song width -> 300',
        'arrowLeet': 'Song auth0r->Fixture Artist',
        'arrowDollarOne': r'Song author$1->Fixture Artist',
        'arrowPct': 'Song %author->Fixture Artist',
        'midSpaceNote': 'Song author_id Fixture Artist',
        'midSpaceWidth': 'Song width 300',
        'midTitle': 'Song Token Ring',
        'titleWord': 'Token Ring',
        'arrowTitle': 'Song -> Live',
      });
      for (var i = 1; i <= 86; i++) {
        expect(stored.containsKey('v$i'), isFalse, reason: 'v$i');
      }
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
    });

    test(r'fix8: leet + residual $1 composition in every '
        'position dropped, innocent composition kept',
        () async {
      const credentialForms = [
        r'passw0rd$1',
        r't0ken$1',
        r's3cret$1',
        r'p@ssword$1',
        r'pa$$word$1',
      ];
      const innocentForms = [
        r'auth0r$1',
        r't0kenizer$1',
        r's3cretary$1',
        r'passw0rdless$1',
      ];
      // Every position fix7 covers for the separate leet
      // and residual forms: assignment (=, :, quoted),
      // header, bare, mid-text, mid-text header, arrow,
      // wrapped, spaced wrapper, glued interpolation,
      // padded prefix, trailing (ekor) padding and the
      // wrapped header. FORM is the composed name.
      const templates = [
        'FORM=VALUE',
        'FORM: VALUE',
        '"FORM": "VALUE"',
        'FORM VALUE',
        'FORM',
        'Song FORM live',
        'Song FORM VALUE live',
        'Song FORM->VALUE',
        'FORM->VALUE',
        r'${FORM}',
        '(FORM)',
        '( FORM )',
        'Song ( FORM ) Live',
        r'Song${FORM}Live',
        r'$FORM',
        '%FORM',
        '%FORM=VALUE',
        'FORM%=VALUE',
        '(FORM) VALUE',
      ];
      final extras = <String, dynamic>{'seed': 'keep-me'};
      for (var f = 0; f < innocentForms.length; f++) {
        for (var p = 0; p < templates.length; p++) {
          extras['innocent${f}_$p'] = templates[p]
              .replaceAll('FORM', innocentForms[f])
              .replaceAll('VALUE', 'Fixture Artist');
        }
      }
      final trackJson = <String, dynamic>{
        'id': 'a',
        'title': 'Song A',
        'extras': extras,
      };
      var v = 0;
      for (final form in credentialForms) {
        for (final template in templates) {
          trackJson['v${++v}'] = template
              .replaceAll('FORM', form)
              .replaceAll('VALUE', 'abc123value');
        }
        // The composed name as a map key is dropped too.
        trackJson[form] = 'abc123value';
      }
      final dirty = track('a', trackJson: trackJson);
      expect(await store.toggleFavorite(dirty), isTrue);
      final stored = store.favorites.single.trackJson;
      expect(stored['extras'], extras);
      for (var i = 1; i <= v; i++) {
        expect(stored.containsKey('v$i'), isFalse, reason: 'v$i');
      }
      for (final form in credentialForms) {
        expect(stored.containsKey(form), isFalse, reason: form);
      }
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
    });

    test(r'fix9: uppercase/mixed leet+$1, leading-symbol leet+$1 '
        r'and residual variants in every position dropped, '
        r'innocent AUTH0R$1/@uth0r$1 kept',
        () async {
      const credentialForms = [
        // Uppercase / mixed-case leet + residual $1: the
        // leet digit reads as a lowercase letter, so the
        // camel split must not tear PASSWoRD / ToKEN apart.
        r'PASSW0RD$1',
        r'PaSsW0rD$1',
        r'T0KEN$1',
        r'S3CRET$1',
        r'P@SSWORD$1',
        r'PA$$WORD$1',
        r'AUTH_T0KEN$1',
        // Leading-symbol leet + residual $1: the symbol is
        // the first letter ($=s, @=a), not padding, in
        // assignment / wrapped / padded positions too.
        r'$ecret$1',
        r'@uth$1',
        r'$ession$1',
        r'@UTH$1',
        r'$ESSION$1',
        r'$eCrEt$1',
        r'$ecret$12',
        // Residual variants beyond the exact $1 suffix.
        r'passw0rd$12',
        r'passw0rd$$1',
        r'passw0rd$1$1',
        r'passw0rd$%1',
        r'passw0rd$1live',
        r't0ken$2',
      ];
      const innocentForms = [
        r'AUTH0R$1',
        r'@uth0r$1',
        r'T0KENIZER$1',
        r'S3CRETARY$1',
        r'PASSW0RDLESS$1',
        r'$ecretary$1',
        r'@uthentic$1',
        r'AUTH0R$12',
        r'@uth0r$$1',
        r'auth0r$1live',
      ];
      const templates = [
        'FORM=VALUE',
        'FORM: VALUE',
        '"FORM": "VALUE"',
        'FORM VALUE',
        'FORM',
        'Song FORM live',
        'Song FORM VALUE live',
        'Song FORM->VALUE',
        'FORM->VALUE',
        r'${FORM}',
        '(FORM)',
        '( FORM )',
        'Song ( FORM ) Live',
        r'Song${FORM}Live',
        r'$FORM',
        '%FORM',
        '%FORM=VALUE',
        'FORM%=VALUE',
        '(FORM) VALUE',
      ];
      final extras = <String, dynamic>{'seed': 'keep-me'};
      for (var f = 0; f < innocentForms.length; f++) {
        for (var p = 0; p < templates.length; p++) {
          extras['innocent${f}_$p'] = templates[p]
              .replaceAll('FORM', innocentForms[f])
              .replaceAll('VALUE', 'Fixture Artist');
        }
      }
      // One track per credential form: the whole matrix
      // in a single payload would trip the 512-node cap
      // and refuse the favorite outright. The innocent
      // matrix rides the first track only; repeating it
      // per form would just re-sanitize the same values.
      for (var f = 0; f < credentialForms.length; f++) {
        final form = credentialForms[f];
        final trackExtras =
            f == 0 ? extras : <String, dynamic>{'seed': 'keep-me'};
        final trackJson = <String, dynamic>{
          'id': 'a$f',
          'title': 'Song A',
          'extras': trackExtras,
        };
        for (var p = 0; p < templates.length; p++) {
          trackJson['v$p'] = templates[p]
              .replaceAll('FORM', form)
              .replaceAll('VALUE', 'abc123value');
        }
        // The composed name as a map key is dropped too.
        trackJson[form] = 'abc123value';
        final dirty = track('a$f', trackJson: trackJson);
        expect(await store.toggleFavorite(dirty), isTrue, reason: form);
        final stored = store.favorites
            .firstWhere((t) => t.id == 'a$f')
            .trackJson;
        expect(stored['extras'], trackExtras, reason: form);
        for (var p = 0; p < templates.length; p++) {
          expect(stored.containsKey('v$p'), isFalse,
              reason: '$form ${templates[p]}');
        }
        expect(stored.containsKey(form), isFalse, reason: form);
      }
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
    });

    test(r'fix10: residual separator/symbol tails, leading-'
        r'separator names, greedy residual and authortoken '
        r'in every position dropped, innocent counterparts kept',
        () async {
      const credentialForms = [
        // Residual tails led by a leet symbol, carrying a
        // separator, a letter or a whole tail word.
        r'passw0rd$-1',
        r'passw0rd@1',
        r'passw0rd!1',
        r'passw0rd$a1',
        r'passw0rd$live',
        r'passw0rd$live$live',
        r'pa$$word$live',
        // A separator inside a leading-symbol name, and
        // inside a credential spelling generally.
        r'$_ecret',
        r'@-uth',
        r'$e_cret',
        r'$ec-ret',
        r'@u_th',
        r'pass_word',
        // Pad plus leet name plus residual: the greedy
        // residual match used to swallow the whole name.
        r'$5ecret$1',
        // Concatenated author compound, plain and leet,
        // and a credential tail after an innocent base.
        r'authortoken',
        r'auth0rtoken',
        r'author$token',
        r'authtoken',
        r'apikey',
      ];
      const innocentForms = [
        r'auth0r$-1',
        r'auth0r@1',
        r'auth0r!1',
        r'auth0r$a1',
        r'auth0r$live',
        r'auth0r$live$live',
        r'$_ecretary',
        r'@-uth0r',
        r'$e_cretary',
        r'authortokenizer',
        r'auth0rtokenizer',
        r'tokenizer$live',
        r's3cretary$live',
        r'passw0rdless$live',
      ];
      const templates = [
        'FORM=VALUE',
        'FORM: VALUE',
        '"FORM": "VALUE"',
        'FORM VALUE',
        'FORM',
        'Song FORM live',
        'Song FORM VALUE live',
        'Song FORM->VALUE',
        'FORM->VALUE',
        r'${FORM}',
        '(FORM)',
        '( FORM )',
        'Song ( FORM ) Live',
        r'Song${FORM}Live',
        r'$FORM',
        '%FORM',
        '%FORM=VALUE',
        'FORM%=VALUE',
        '(FORM) VALUE',
      ];
      final extras = <String, dynamic>{'seed': 'keep-me'};
      for (var f = 0; f < innocentForms.length; f++) {
        for (var p = 0; p < templates.length; p++) {
          extras['innocent${f}_$p'] = templates[p]
              .replaceAll('FORM', innocentForms[f])
              .replaceAll('VALUE', 'Fixture Artist');
        }
      }
      // One track per credential form, as in fix9: the
      // whole matrix in a single payload would trip the
      // 512-node cap. The innocent matrix rides the
      // first track only.
      for (var f = 0; f < credentialForms.length; f++) {
        final form = credentialForms[f];
        final trackExtras =
            f == 0 ? extras : <String, dynamic>{'seed': 'keep-me'};
        final trackJson = <String, dynamic>{
          'id': 'b$f',
          'title': 'Song B',
          'extras': trackExtras,
        };
        for (var p = 0; p < templates.length; p++) {
          trackJson['v$p'] = templates[p]
              .replaceAll('FORM', form)
              .replaceAll('VALUE', 'abc123value');
        }
        // The composed name as a map key is dropped too.
        trackJson[form] = 'abc123value';
        final dirty = track('b$f', trackJson: trackJson);
        expect(await store.toggleFavorite(dirty), isTrue, reason: form);
        final stored = store.favorites
            .firstWhere((t) => t.id == 'b$f')
            .trackJson;
        expect(stored['extras'], trackExtras, reason: form);
        for (var p = 0; p < templates.length; p++) {
          expect(stored.containsKey('v$p'), isFalse,
              reason: '$form ${templates[p]}');
        }
        expect(stored.containsKey(form), isFalse, reason: form);
      }
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
    });

    test('fix10 perf: long pad run and residual repeat '
        'judged in bounded work, innocent kept', () {
      // Warm the sanitizer so the bound below measures
      // the pad run, not first-call compilation.
      sanitizeEchoTrackJson({
        'id': 'warm',
        'extras': {'seed': 'x'},
        'note': '%author=Fixture Artist',
      });
      final pctPad = '%' * 6000;
      final dollarPad = r'$' * 6000;
      final atPad = '@' * 6000;
      final mixedPad = r'$%@!~*^`' * 800;
      // One payload per entry: a single payload holding
      // every long innocent value would trip the 32 KiB
      // track-JSON cap for a reason unrelated to judging
      // cost. Keys stay innocent (v0) so only the value
      // is judged.
      final innocentValues = <String, String>{
        'pctAuthor': '${pctPad}author=Fixture Artist',
        'pctAuthorBare': '${pctPad}author',
        'pctAuthorMid': 'Song ${pctPad}author live',
        'dollarAuthor': '${dollarPad}author=Fixture Artist',
        'atAuthor': '${atPad}uth0r=Fixture Artist',
        'mixedAuthor': '${mixedPad}author=Fixture Artist',
        'liveTailAuthor': 'auth0r${r'$live' * 800}=Fixture Artist',
        'oneTailAuthor': 'auth0r${r'$1' * 2000}=Fixture Artist',
      };
      final credentialValues = <String, String>{
        'pctToken': '${pctPad}token=abc123value',
        'pctTokenBare': '${pctPad}token',
        'pctTokenMid': 'Song ${pctPad}token live',
        'dollarSecret': '${dollarPad}ecret=abc123value',
        'atAuth': '${atPad}uth=abc123value',
        'mixedToken': '${mixedPad}token=abc123value',
        'liveTailPassword': 'passw0rd${r'$live' * 800}=abc123value',
        'oneTailPassword': 'passw0rd${r'$1' * 2000}=abc123value',
      };
      final watch = Stopwatch()..start();
      for (final entry in innocentValues.entries) {
        final stored = sanitizeEchoTrackJson({
          'id': 'perf',
          'extras': {'seed': 'keep-me'},
          'v0': entry.value,
        });
        expect(stored, isNotNull, reason: entry.key);
        expect(stored!.containsKey('v0'), isTrue, reason: entry.key);
      }
      for (final entry in credentialValues.entries) {
        final stored = sanitizeEchoTrackJson({
          'id': 'perf',
          'extras': {'seed': 'keep-me'},
          'v0': entry.value,
        });
        expect(stored, isNotNull, reason: entry.key);
        expect(stored!.containsKey('v0'), isFalse, reason: entry.key);
      }
      watch.stop();
      // Before fix10 this shape took ~13 s for a single
      // 6000-pad value (quadratic suffix copies in the
      // leading-pad readings); bounded judging is
      // milliseconds per entry. The bound is generous
      // for a loaded 2-vCPU box and still catches the
      // quadratic.
      expect(watch.elapsedMilliseconds, lessThan(3000),
          reason: 'pad-run judging took '
              '${watch.elapsedMilliseconds} ms');
    });

    test(r'fix11: separator+pad leading names, innocent-'
        r'partner compounds and internal-pad leet in every '
        r'position dropped, innocent counterparts kept',
        () async {
      const credentialForms = [
        // Separator and pad interleaved before the leet
        // first letter, with a residual tail too.
        r'$_%ecret',
        r'@_%uth',
        r'%_@uth',
        r'$_%ecret$1',
        r'@_%uth$live',
        // Concatenated compounds whose partner is an
        // innocent whole word, either order, leet and
        // plural root included.
        r'secretarytoken',
        r'authorstoken',
        r'tokenauthors',
        r'secretaryauth',
        r'authsecretary',
        r'tokensecretary',
        r'secretarypassword',
        r'passwordsecretary',
        r'secretauthors',
        r'authorssecret',
        r'tokenizerpassword',
        r'passwordtokenizer',
        r's3cretarytoken',
        r'authorst0ken',
        r't0kenauthors',
        r'secretarytokens',
        r'tokensauthors',
        // A pad inside a leet spelling: extra pads, a
        // non-leet pad among the leet symbols, and a pad
        // symbol dropped from the spelling it interrupts.
        r'pa%$$word',
        r'pa$$$word',
        r'p@%ssword',
        r'pa$$%word',
        r'pa$$$$word',
        r'p@@ssword',
        r'pa$ssword',
        r'p@assword',
        r'pass!word',
        r'pa%$$word$1',
        r'pa$$$word$live',
      ];
      const innocentForms = [
        r'$_%ecretary',
        r'@_%uth0r',
        r'%_@uth0r',
        r'secretarytokenizer',
        r'authorstokenizer',
        r'tokenizerauthors',
        r'secretaryauthor',
        r'authorssecretary',
        r's3cretarytokenizer',
        r'pa%$$wordless',
        r'pa$$$wordless',
        r'p@%sswordless',
        r'pa$$%wordless',
        r'pa$$$$wordless',
        r'p@@sswordless',
        r'pa$sswordless',
        r'p@asswordless',
        r'pass!wordless',
      ];
      const templates = [
        'FORM=VALUE',
        'FORM: VALUE',
        '"FORM": "VALUE"',
        'FORM VALUE',
        'FORM',
        'Song FORM live',
        'Song FORM VALUE live',
        'Song FORM->VALUE',
        'FORM->VALUE',
        r'${FORM}',
        '(FORM)',
        '( FORM )',
        'Song ( FORM ) Live',
        r'Song${FORM}Live',
        r'$FORM',
        '%FORM',
        '%FORM=VALUE',
        'FORM%=VALUE',
        '(FORM) VALUE',
      ];
      final extras = <String, dynamic>{'seed': 'keep-me'};
      for (var f = 0; f < innocentForms.length; f++) {
        for (var p = 0; p < templates.length; p++) {
          extras['innocent${f}_$p'] = templates[p]
              .replaceAll('FORM', innocentForms[f])
              .replaceAll('VALUE', 'Fixture Artist');
        }
      }
      // One track per credential form, as in fix9/fix10:
      // the whole matrix in a single payload would trip
      // the 512-node cap. The innocent matrix rides the
      // first track only.
      for (var f = 0; f < credentialForms.length; f++) {
        final form = credentialForms[f];
        final trackExtras =
            f == 0 ? extras : <String, dynamic>{'seed': 'keep-me'};
        final trackJson = <String, dynamic>{
          'id': 'c$f',
          'title': 'Song C',
          'extras': trackExtras,
        };
        for (var p = 0; p < templates.length; p++) {
          trackJson['v$p'] = templates[p]
              .replaceAll('FORM', form)
              .replaceAll('VALUE', 'abc123value');
        }
        // The composed name as a map key is dropped too.
        trackJson[form] = 'abc123value';
        final dirty = track('c$f', trackJson: trackJson);
        expect(await store.toggleFavorite(dirty), isTrue, reason: form);
        final stored = store.favorites
            .firstWhere((t) => t.id == 'c$f')
            .trackJson;
        expect(stored['extras'], trackExtras, reason: form);
        for (var p = 0; p < templates.length; p++) {
          expect(stored.containsKey('v$p'), isFalse,
              reason: '$form ${templates[p]}');
        }
        expect(stored.containsKey(form), isFalse, reason: form);
      }
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
    });

    test('fix11 HIGH: signed percent pair never throws, '
        'innocent kept and credential dropped in key and '
        'value', () {
      Map<String, dynamic> stored(Map<String, dynamic> raw) =>
          sanitizeEchoTrackJson(raw)!;
      // Innocent values carrying a signed, spaced or
      // non-hex percent pair are literal text and stored
      // verbatim; before fix11 %-1 parsed as byte -1 and
      // sanitisation threw.
      for (final value in [
        '%-1',
        'author=%-1',
        'Song %-1 live',
        '%-1author=Fixture Artist',
        '%-fauthor=Fixture Artist',
        '100%-1',
        'Song 100%-1 live',
        '%+1',
        '%-f',
        '%zz',
        'author=%+1',
        'author=%41rtist',
      ]) {
        final result = stored({
          'id': 'a',
          'extras': {'seed': 'keep-me'},
          'v0': value,
        });
        expect(result['v0'], value, reason: value);
      }
      // The same pairs as innocent map keys are stored.
      for (final key in ['%-1', '%+1', '%-f', '%zz']) {
        final result = stored({
          'id': 'a',
          'extras': {'seed': 'keep-me'},
          key: 'Fixture Artist',
        });
        expect(result[key], 'Fixture Artist', reason: key);
      }
      // A credential carrying the pair is dropped, in
      // value and key position alike, never thrown.
      for (final value in [
        'token=%-1',
        '%-1token=abc123value',
        'auth_token=%-1',
        'Song token=%-1 live',
        'token=%+1',
        '%-token=abc123value',
        '%74oken=abc123value',
      ]) {
        final result = stored({
          'id': 'a',
          'extras': {'seed': 'keep-me'},
          'v0': value,
        });
        expect(result.containsKey('v0'), isFalse, reason: value);
      }
      for (final key in [
        'token%-1',
        '%-1token',
        'token%+1',
        'auth_token%-1',
        '%74oken',
      ]) {
        final result = stored({
          'id': 'a',
          'extras': {'seed': 'keep-me'},
          key: 'abc123value',
        });
        expect(result.containsKey(key), isFalse, reason: key);
      }
      // Inside a list the innocent entries survive and
      // the credential entry is stripped.
      final listed = stored({
        'id': 'a',
        'extras': {
          'seed': 'keep-me',
          'notes': ['%-1', 'author=%-1', 'token=%-1'],
        },
      });
      expect((listed['extras'] as Map)['notes'],
          ['%-1', 'author=%-1']);
    });

    test('fix4 MEDIUM-6: math italic/smallcap/Armenian/Cherokee fold',
        () async {
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'extras': {'seed': 'keep-me'},
          // Mathematical italic / bold-italic / script /
          // fraktur / double-struck spellings of token/auth.
          '𝑡𝑜𝑘𝑒𝑛': 'k1',
          '𝒂𝒖𝒕𝒉': 'k2',
          '𝓈𝑒𝓈𝓈𝒾𝑜𝓃': 'k3',
          '𝔰𝔢𝔠𝔯𝔢𝔱': 'k4',
          '𝕥𝕠𝕜𝕖𝕟': 'k5',
          '𝘁𝗼𝗸𝗲𝗻': 'k6',
          // Small caps and modifier letters.
          'ᴛᴏᴋᴇɴ': 'k7',
          'ᵃᵘᵗʰ': 'k8',
          'ꜱᴇꜱꜱɪᴏɴ': 'k9',
          // Armenian: օ=o, ո=n, հ=h, ս=u/s, ա=a, տ=t.
          'tօkeո': 'k10',
          'աuth': 'k11',
          'հtտpս': 'k12',
          'սession': 'k13',
          'tոken': 'k14',
          // Cherokee: Ꭺ=a, Ꮋ=h, Ꮝ=s, Ꮞ=o, Ꭲ=t, Ꮯ=c, Ꮶ=k.
          'Ꭺuth': 'k15',
          'ᎻttpᏍ': 'k16',
          'tᏎken': 'k17',
          'Ꮝession': 'k18',
          'seᏟret': 'k19',
          // Innocent values under innocent keys, same forms.
          'v1': '𝑡𝑜𝑘𝑒𝑛=abc123value',
          'v2': 'ᴛᴏᴋᴇɴ=abc123value',
          'v3': 'auth_𝑡𝑜𝑘𝑒𝑛=abc123value',
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      expect(store.favorites.single.trackJson, {
        'id': 'a',
        'extras': {'seed': 'keep-me'},
      });
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      for (var i = 1; i <= 19; i++) {
        expect(raw, isNot(contains('k$i')), reason: 'k$i');
      }
      expect(raw, isNot(contains('abc123value')));
    });

    test('fix4 residual: %u and semicolon-less entities decoded',
        () async {
      final dirty = track(
        'a',
        trackJson: {
          'id': 'a',
          'extras': {'seed': 'keep-me'},
          '%u0074oken': 'k1',
          'v1': '%u0068ttps%u003a%u002f%u002fcdn.example.test%u002fx',
          'v2': 'auth%u005ftoken=abc123value',
          '&#116oken': 'k2',
          '&#x74oken': 'k3',
          'v4': 'https&colon&sol&solcdn.example.test&solx',
          'v5': 'https&#58&#47&#47cdn.example.test&#47x',
          'v6': 'https&#x3a&#x2f&#x2fcdn.example.test&#x2fx',
          'v7': 'auth&lowbar;token=abc123value',
          'v8': 'tok\u0000en=abc123value',
        },
      );
      expect(await store.toggleFavorite(dirty), isTrue);
      expect(store.favorites.single.trackJson, {
        'id': 'a',
        'extras': {'seed': 'keep-me'},
      });
      final raw = Hive.box<dynamic>(EchoLibraryStore.boxName)
          .get(EchoLibraryStore.payloadKey)
          .toString();
      expect(raw, isNot(contains('abc123value')));
      expect(raw, isNot(contains('cdn.example.test/x')));
    });

    test('fix4 residual: cover size/path token and NUL rejected',
        () async {
      EchoTrack withCover(String cover) => EchoTrack(
        extensionKey: 'repo@alpha',
        id: 'a',
        title: 'Song a',
        artists: const ['Fixture Artist'],
        coverUrl: cover,
        isExplicit: false,
        trackJson: const {'id': 'a'},
      );
      String? storedCover(String cover) =>
          echoTrackToStored(withCover(cover))?['coverUrl'] as String?;
      // Real sizing shapes survive.
      for (final good in [
        'https://cdn.example.test/c.jpg?w=300&h=300&q=80',
        'https://cdn.example.test/c.jpg?size=large',
        'https://cdn.example.test/c.jpg?size=300x300',
        'https://cdn.example.test/c.jpg?fit=crop&crop=faces,entropy',
        'https://cdn.example.test/c.jpg?auto=format,compress&dpr=2',
        'https://cdn.example.test/my-favorite-song-cover-2024.jpg',
        'https://cdn.example.test/c.jpg?w=300&w=600',
      ]) {
        expect(storedCover(good), isNotNull, reason: good);
      }
      for (final bad in [
        // Token-shaped sizing values.
        'https://cdn.example.test/c.jpg?size=a1b2c3d4e5f6a7b8c9d0e1f2',
        'https://cdn.example.test/c.jpg?w=eyJhbGciOiJIUzI1NiJ9',
        'https://cdn.example.test/c.jpg?thumb=abc123value',
        'https://cdn.example.test/c.jpg?size=abc123value',
        // Duplicate key hiding behind a good first value.
        'https://cdn.example.test/c.jpg?w=300&w=abc123value',
        'https://cdn.example.test/c.jpg?w=300;h=300',
        'https://cdn.example.test/c.jpg?w',
        // Token-shaped / dotted-token path segments.
        'https://cdn.example.test/a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6.jpg',
        'https://cdn.example.test/x9K2mQ7pL4wR8tY3nB6vC1dF5gH0jK2m/c.jpg',
        'https://cdn.example.test/x9K2mQ7pL4wR8tY3nB6vC1dF5/c.jpg',
        'https://cdn.example.test/c.token.jpg',
        'https://cdn.example.test/auth_token=abc123value/c.jpg',
        // NUL, literal and percent-encoded.
        'https://cdn.example.test/c%00.jpg',
        'https://cdn.example.test/c.jpg%00',
        'https://cdn.example.test/c\u0000.jpg',
        'https://cdn.example.test/c.jpg?w=300%00',
      ]) {
        expect(storedCover(bad), isNull, reason: bad);
      }
    });

  });

}
