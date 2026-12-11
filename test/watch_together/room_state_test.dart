// test/watch_together/room_state_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/watch_together/model/room_state.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('RoomState survives a map round-trip', () {
    const r = RoomState(
      code: 'ABC234', hostId: HostId('u1'), hostName: 'Kr', hostAvatar: ImageUrl(''),
      sourceId: SourceId('cs:hd'), sourceLabel: '4K HDHUB', showUrl: ShowUrl('https://x/y'),
      showTitle: 'Demo', cover: ImageUrl('https://x/c.jpg'), episodeId: EpisodeId('S1E1'),
      episodeNumber: 1, episodeUrl: EpisodeUrl('data://1'), category: 'sub',
      malId: MalId(42), tmdbId: null, positionMs: 1000, playing: true, rate: 1.0,
      updatedAt: 99, status: 'active',
    );
    final back = RoomState.fromMap(r.toMap());
    expect(back, equals(r));
    expect(back.positionMs, 1000);
    expect(back.playing, true);
  });

  test('RoomParticipant + RoomMessage round-trip', () {
    const p = RoomParticipant(
        userId: UserId('u1'), name: 'Kr', avatar: ImageUrl(''), state: 'watching',
        joinedAt: 10, lastSeenAt: 20);
    expect(RoomParticipant.fromMap(p.toMap()), equals(p));
    const m = RoomMessage(userId: UserId('u1'), name: 'Kr', avatar: ImageUrl(''), text: 'hi', createdAt: 5);
    expect(RoomMessage.fromMap(m.toMap()), equals(m));
  });

  test('RoomState.mode round-trips and defaults to lobby', () {
    final base = RoomState.fromMap({'code': 'X'}); // missing mode
    expect(base.mode, 'lobby');
    final playing = base.copyWith(mode: 'playing');
    expect(RoomState.fromMap(playing.toMap()).mode, 'playing');
  });
}
