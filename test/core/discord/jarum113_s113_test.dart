import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_gateway.dart';

void main() {
  group('jarum113 discord dispatch cast mentah', () {
    test('tipe dispatch sah utuh, bukan-String null', () {
      expect(discordDispatchType('READY'), 'READY');
      expect(discordDispatchType('PRESENCE_UPDATE'), 'PRESENCE_UPDATE');
      expect(discordDispatchType(0), isNull);
      expect(discordDispatchType(true), isNull);
      expect(discordDispatchType(const {'t': 'READY'}), isNull);
      expect(discordDispatchType(null), isNull);
    });

    test('nama READY sah utuh, d/user/nama malformed jadi ?', () {
      expect(
        discordReadyName({'user': {'username': 'andi', 'global_name': 'Andi'}}),
        'andi',
      );
      expect(
        discordReadyName({'user': {'global_name': 'Andi'}}),
        'Andi',
      );
      expect(discordReadyName('x'), '?');
      expect(discordReadyName(const ['x']), '?');
      expect(discordReadyName({'user': 'andi'}), '?');
      expect(discordReadyName({'user': {'username': 123}}), '?');
      expect(
        discordReadyName({'user': {'username': '  ', 'global_name': 'Andi'}}),
        'Andi',
      );
      expect(discordReadyName(null), '?');
      expect(discordReadyName(const {}), '?');
    });
  });
}
