// test/watch_together/sync_math_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/watch_together/model/room_state.dart';
import 'package:hutatsu/features/watch_together/sync_math.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

RoomState _room({required int positionMs, required bool playing, required int updatedAt, double rate = 1.0}) =>
    RoomState(code: 'X', hostId: HostId('h'), hostName: '', hostAvatar: ImageUrl(''), sourceId: SourceId(''),
        sourceLabel: '', showUrl: ShowUrl(''), showTitle: '', cover: ImageUrl(''), episodeId: EpisodeId(''),
        episodeNumber: null, episodeUrl: EpisodeUrl(''), category: 'sub', malId: null, tmdbId: null,
        positionMs: positionMs, playing: playing, rate: rate, updatedAt: updatedAt,
        status: 'active');

RoomParticipant _p(EntityId id, {required int joinedAt, required int lastSeenAt, String state = 'watching'}) =>
    RoomParticipant(userId: UserId(id), name: id, avatar: ImageUrl(''), state: state,
        joinedAt: joinedAt, lastSeenAt: lastSeenAt);

void main() {
  test('expectedPosition advances by elapsed wall-clock while playing', () {
    final r = _room(positionMs: 10000, playing: true, updatedAt: 1000);
    expect(expectedPosition(r, 4000), const Duration(milliseconds: 13000)); // +3000ms
  });

  test('expectedPosition advances at the host rate, not 1x', () {
    final r = _room(positionMs: 10000, playing: true, updatedAt: 1000, rate: 2.0);
    expect(expectedPosition(r, 4000), const Duration(milliseconds: 16000));
    final slow = _room(positionMs: 10000, playing: true, updatedAt: 1000, rate: 0.5);
    expect(expectedPosition(slow, 4000), const Duration(milliseconds: 11500));
  });

  test('expectedPosition clamps a future anchor (host clock ahead)', () {
    final r = _room(positionMs: 10000, playing: true, updatedAt: 999999);
    expect(expectedPosition(r, 4000), const Duration(milliseconds: 10000));
  });

  test('expectedPosition is frozen while paused', () {
    final r = _room(positionMs: 10000, playing: false, updatedAt: 1000);
    expect(expectedPosition(r, 9999999), const Duration(milliseconds: 10000));
  });

  test('needsCorrection only past the threshold', () {
    expect(needsCorrection(const Duration(seconds: 10), const Duration(seconds: 11)), isFalse);
    expect(needsCorrection(const Duration(seconds: 10), const Duration(seconds: 14)), isTrue);
  });

  test('electSuccessor picks oldest non-stale non-host participant', () {
    final list = [
      _p(EntityId('host'), joinedAt: 0, lastSeenAt: 1000),
      _p(EntityId('b'), joinedAt: 50, lastSeenAt: 1000),
      _p(EntityId('a'), joinedAt: 20, lastSeenAt: 1000), // oldest after host
    ];
    expect(electSuccessor(list, leavingHostId: HostId('host'), nowMs: 1000), 'a');
  });

  test('electSuccessor still picks a participant with a stale lastSeenAt '
      '(presence roster membership means they are live)', () {
    final list = [
      _p(EntityId('host'), joinedAt: 0, lastSeenAt: 1000),
      _p(EntityId('stale'), joinedAt: 10, lastSeenAt: 1), // old lastSeenAt, but present -> still eligible
      _p(EntityId('left'), joinedAt: 20, lastSeenAt: 1000, state: 'left'),
    ];
    expect(electSuccessor(list, leavingHostId: HostId('host'), nowMs: 999999), 'stale');
  });

  test('electSuccessor excludes only leavingHost and state==left, null when none remain', () {
    final list = [
      _p(EntityId('host'), joinedAt: 0, lastSeenAt: 1000),
      _p(EntityId('left'), joinedAt: 20, lastSeenAt: 1000, state: 'left'),
    ];
    expect(electSuccessor(list, leavingHostId: HostId('host'), nowMs: 999999), isNull);
  });

  test('electSuccessor tiebreak: same joinedAt, lower userId wins', () {
    final list = [
      _p(EntityId('host'), joinedAt: 0, lastSeenAt: 1000),
      _p(EntityId('z-user'), joinedAt: 50, lastSeenAt: 1000),
      _p(EntityId('a-user'), joinedAt: 50, lastSeenAt: 1000), // same joinedAt, lower userId wins
    ];
    expect(electSuccessor(list, leavingHostId: HostId('host'), nowMs: 1000), 'a-user');
  });

  test('needsCorrection at exact threshold returns false (strict >)', () {
    const local = Duration(milliseconds: 10000);
    const expected = Duration(milliseconds: 12500); // diff = exactly 2500ms
    expect(needsCorrection(local, expected), isFalse);
  });

  test('generateRoomCode is 6 chars from the safe alphabet, deterministic per seed', () {
    final c = generateRoomCode(123456);
    expect(c.length, 6);
    expect(RegExp(r'^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$').hasMatch(c), isTrue);
    expect(generateRoomCode(123456), c); // deterministic
  });
}
