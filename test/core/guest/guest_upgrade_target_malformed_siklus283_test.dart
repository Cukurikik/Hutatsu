import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus283 guest upgrade target malformed', () {
    test('malformed target profile ids are refused, never scoped', () {
      for (final id in [
        '',
        ' ',
        ' profile-a ',
        'a::b',
        'p:evil',
        'a/b',
        '-bad',
        '__device_guest__',
      ]) {
        expect(
          () => planGuestUpgrade(
            guestLegacyKeys: const ['history'],
            existingTargetLegacyKeys: const [],
            targetProfileId: ProfileId(id),
          ),
          throwsArgumentError,
          reason: 'target <$id> must be refused',
        );
      }
    });

    test('valid and default targets keep exact scoped keys', () {
      final scoped = planGuestUpgrade(
        guestLegacyKeys: const ['history'],
        existingTargetLegacyKeys: const [],
        targetProfileId: const ProfileId('profile-a'),
      );
      expect(scoped.moves.single.targetKey, 'p:profile-a::history');
      final fallback = planGuestUpgrade(
        guestLegacyKeys: const ['history'],
        existingTargetLegacyKeys: const [],
        targetProfileId: kDefaultProfileId,
      );
      expect(fallback.moves.single.targetKey, 'history');
    });
  });
}
