// test/watch_together/room_state_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/watch_together/model/room_state.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('RoomState survives a map round-trip', () {
    const r = RoomState(
      code: 'ABC234', hostId: 'u1', hostName: 'Kr', hostAvatar: '',
      sourceId: 'cs:hd', sourceLabel: '4K HDHUB', showUrl: ShowUrl('https://x/y'),
      showTitle: ShowUrl('Demo'), cover: ShowUrl('https://x/c.jpg'), episodeId: ShowUrl('S1E1'),
      episodeNumber: 1, episodeUrl: ShowUrl('data://1'), category: ShowUrl('sub'),
      malId: MalId(42), tmdbId: null, positionMs: 1000, playing: true, rate: 1.0,
      updatedAt: 99, status: ShowUrl('active'),
    );
    final back = RoomState.fromMap(r.toMap());
    expect(back, equals(r));
    expect(back.positionMs, 1000);
    expect(back.playing, true);
  });

  test('RoomParticipant + RoomMessage round-trip', () {
    const p = RoomParticipant(
        userId: UserId('u1'), name: UserId('Kr'), avatar: UserId(''), state: UserId('watching'),
        joinedAt: 10, lastSeenAt: 20);
    expect(RoomParticipant.fromMap(p.toMap()), equals(p));
    const m = RoomMessage(userId: UserId('u1'), name: UserId('Kr'), avatar: UserId(''), text: UserId('hi'), createdAt: 5);
    expect(RoomMessage.fromMap(m.toMap()), equals(m));
  });

  test('RoomState.mode round-trips and defaults to lobby', () {
    final base = RoomState.fromMap({'code': 'X'}); // missing mode
    expect(base.mode, 'lobby');
    final playing = base.copyWith(mode: 'playing');
    expect(RoomState.fromMap(playing.toMap()).mode, 'playing');
  });
}
