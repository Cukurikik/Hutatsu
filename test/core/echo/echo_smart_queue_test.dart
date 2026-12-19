// Echo smart queue: deterministic local ordering of the
// upcoming entries only. Fixtures only.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_smart_queue.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track(String id, {String artist = 'A', String? album}) =>
    EchoTrack(
      extensionKey: 'repo@alpha',
      id: id,
      title: 'Song $id',
      artists: [artist],
      album: album,
      trackJson: {'id': id},
    );

class _FakeManager extends EchoManager {
  _FakeManager() : super(dio: Dio(), androidSupported: false);
  @override
  bool get nsfwAllowed => true;
  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId,
          {String? viewerIdentity}) =>
      true;
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
    String? viewerIdentity,
  }) async =>
      [EchoStream(url: 'https://example.test/${track.id}.mp3')];
}

class _FakeBackend implements EchoAudioBackend {
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();
  @override
  Future<void> open(EchoStream stream) async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setRate(double rate) async {}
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
  group('echoSmartQueueOrder', () {
    test('is a deterministic permutation, ties keep order', () {
      final upcoming = [_track('a'), _track('b', artist: 'B'), _track('c', artist: 'C')];
      final first = echoSmartQueueOrder(upcoming);
      expect(first, echoSmartQueueOrder(upcoming));
      expect(first.toSet(), {0, 1, 2});
      expect(first, [0, 1, 2]);
      expect(echoSmartQueueOrder(const []), isEmpty);
    });

    test('favorites and often-played rise first', () {
      final upcoming = [
        _track('plain', artist: 'A'),
        _track('fav', artist: 'B'),
        _track('often', artist: 'C'),
      ];
      final order = echoSmartQueueOrder(
        upcoming,
        favoriteIdentities: {echoTrackIdentity(upcoming[1])},
        playCounts: {echoTrackIdentity(upcoming[2]): 10},
      );
      expect(order.first, 1);
      expect(order[1], 2);
    });

    test('same-artist runs spread and current duplicate sinks', () {
      final current = _track('now', artist: 'A');
      final upcoming = [
        _track('now', artist: 'A'),
        _track('a2', artist: 'A'),
        _track('b1', artist: 'B'),
        _track('c1', artist: 'C'),
      ];
      final order = echoSmartQueueOrder(upcoming, current: current);
      expect(order.first, isNot(0));
      expect(order.last, 0);
      final artists = [for (final i in order) upcoming[i].artists.first];
      for (var i = 1; i < artists.length; i++) {
        expect(artists[i], isNot(artists[i - 1]));
      }
    });
  });

  group('EchoPlayer.smartShuffleUpcoming', () {
    test('reorders upcoming only, unshuffle restores source', () async {
      final player = EchoPlayer(manager: _FakeManager(), backend: _FakeBackend());
      addTearDown(player.dispose);
      final tracks = [
        _track('now', artist: 'A'),
        _track('plain', artist: 'B'),
        _track('fav', artist: 'C'),
        _track('often', artist: 'D'),
      ];
      await player.playQueue(tracks, 0);
      final applied = player.smartShuffleUpcoming(
        favoriteIdentities: {echoTrackIdentity(tracks[2])},
        playCounts: {echoTrackIdentity(tracks[3]): 5},
      );
      expect(applied, isTrue);
      expect(player.shuffle, isTrue);
      expect(player.current?.id, 'now');
      expect(player.index, 0);
      expect([for (final t in player.queue) t.id],
          ['now', 'fav', 'often', 'plain']);
      player.setShuffle(false);
      expect([for (final t in player.queue) t.id],
          ['now', 'plain', 'fav', 'often']);
    });

    test('refuses with fewer than two upcoming', () async {
      final player = EchoPlayer(manager: _FakeManager(), backend: _FakeBackend());
      addTearDown(player.dispose);
      expect(player.smartShuffleUpcoming(), isFalse);
      await player.playQueue([_track('a'), _track('b', artist: 'B')], 0);
      expect(player.smartShuffleUpcoming(), isFalse);
      expect(player.shuffle, isFalse);
    });
  });
}
