import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus287 guest upgrade unsafe key chars', () {
    GuestUpgradePlan plan(List<String> keys) => planGuestUpgrade(
      guestLegacyKeys: keys,
      existingTargetLegacyKeys: const [],
      targetProfileId: const ProfileId('profile-a'),
    );

    test('C1 control keys are skipped unsafe, never moved', () {
      final p = plan(['bad\u0085key', 'bad\u009fkey', 'history']);
      expect(p.moves.map((m) => m.legacyKey), ['history']);
      expect(p.skippedUnsafe, ['bad\u0085key', 'bad\u009fkey']);
    });

    test('bidi and format keys are skipped unsafe, never moved', () {
      final unsafe = [
        'bad\u061ckey',
        'bad\u200ekey',
        'bad\u200fkey',
        'bad\u202akey',
        'bad\u202ekey',
        'bad\u2066key',
        'bad\u2069key',
        'bad\ufeffkey',
      ];
      final p = plan([...unsafe, 'favorites']);
      expect(p.moves.map((m) => m.legacyKey), ['favorites']);
      expect(p.skippedUnsafe, containsAll(unsafe));
      expect(p.skippedUnsafe, hasLength(unsafe.length));
    });

    test('C0 and DEL keys stay refused exactly as before', () {
      final p = plan(['bad\nkey', 'bad\u007fkey', 'history']);
      expect(p.moves.map((m) => m.legacyKey), ['history']);
      expect(p.skippedUnsafe, hasLength(2));
    });

    test('valid unicode and padded keys still move unchanged', () {
      final p = plan(['judul éè', ' padded ', 'history']);
      expect(
        p.moves.map((m) => m.legacyKey),
        containsAll(['judul éè', ' padded ', 'history']),
      );
      expect(p.skippedUnsafe, isEmpty);
      expect(
        p.moves.firstWhere((m) => m.legacyKey == 'history').targetKey,
        'p:profile-a::history',
      );
    });
  });
}
