import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('jarum133 status presence tak dikenal tidak terkirim', () {
    test('status bogus/kosong/uppercase jatuh ke online', () {
      for (final bad in ['bogus', '', '   ', 'ONLINE', 'away']) {
        final p = discordPresenceUpdate(
          const DiscordActivity(name: 'Hutatsu', type: 3),
          AppId('app'),
          status: bad,
        );
        expect(p['status'], 'online', reason: 'status=$bad');
      }
    });

    test('status sah utuh', () {
      for (final ok in ['online', 'idle', 'dnd', 'invisible']) {
        final p = discordPresenceUpdate(
          const DiscordActivity(name: 'Hutatsu', type: 3),
          AppId('app'),
          status: ok,
        );
        expect(p['status'], ok);
      }
    });

    test('clear null-activity status bogus jatuh ke online', () {
      final p = discordPresenceUpdate(null, AppId('app'), status: 'bogus');
      expect(p['status'], 'online');
      expect(p['activities'], isEmpty);
    });
  });
}
