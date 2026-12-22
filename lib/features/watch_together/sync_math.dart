import 'dart:math';

import 'model/room_state.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

Duration expectedPosition(RoomState room, int localNowMs) {
  if (!room.playing) return Duration(milliseconds: room.positionMs);
  // Elapsed wall-clock advances playback at the host's rate, not 1x:
  // at rate 2.0 a 3s-old anchor is 6s ahead. A future updatedAt
  // (host clock ahead of ours) clamps to zero elapsed rather than
  // rewinding the viewer.
  final elapsed = localNowMs - room.updatedAt;
  if (elapsed <= 0) return Duration(milliseconds: room.positionMs);
  final rate = room.rate.isFinite && room.rate > 0 ? room.rate : 1.0;
  final ms = room.positionMs + (elapsed * rate).round();
  return Duration(milliseconds: ms < 0 ? 0 : ms);
}

bool needsCorrection(Duration localPos, Duration expected,
        {Duration threshold = const Duration(milliseconds: 2500)}) =>
    (localPos - expected).abs() > threshold;

// nowMs/staleMs are kept for API compatibility with existing callers, but no
// longer used to filter candidates: with Supabase Presence, the participants
// list IS the live roster (membership = currently connected), so a separate
// lastSeenAt staleness check is redundant and was wrongly excluding every
// live participant once they'd been present longer than staleMs.
String? electSuccessor(List<RoomParticipant> participants,
    {required HostId leavingHostId, required int nowMs, int staleMs = 30000}) {
  final candidates = participants
      .where((p) => p.userId != UserId(leavingHostId))
      .where((p) => p.state != 'left')
      .toList()
    ..sort((a, b) {
      final j = a.joinedAt.compareTo(b.joinedAt);
      return j != 0 ? j : a.userId.compareTo(b.userId);
    });
  return candidates.isEmpty ? null : candidates.first.userId;
}

String generateRoomCode(int seed) {
  // Use dart:math Random for a well-distributed code over the FULL 32^6 (~1B)
  // space. The old hand-rolled LCG took the LOW 5 bits (`x % 32`), which for an
  // LCG mod 2^31 cycle with period 32 — so the whole 6-char code was determined
  // by `seed % 32`, i.e. only 32 distinct codes ever existed. Once ~32 rooms
  // had been created, every new code collided (409 document_already_exists) and
  // room creation failed permanently. Random(seed) is uniform AND deterministic
  // per seed (so getRoom/retry behaviour and tests still hold).
  final rng = Random(seed);
  final b = StringBuffer();
  for (var i = 0; i < 6; i++) {
    b.write(_alphabet[rng.nextInt(_alphabet.length)]);
  }
  return b.toString();
}


/// AY21: a fresh room code from [Random.secure]. The seeded
/// [generateRoomCode] above is deterministic — seeding it with a
/// timestamp made live room codes predictable/enumerable inside a
/// time window. Room creation must use this; the seeded form stays
/// only for compatibility/tests. [rng] is injectable for tests.
String generateSecureRoomCode([Random? rng]) {
  final random = rng ?? Random.secure();
  final b = StringBuffer();
  for (var i = 0; i < 6; i++) {
    b.write(_alphabet[random.nextInt(_alphabet.length)]);
  }
  return b.toString();
}
