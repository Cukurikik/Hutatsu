import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_auth.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('jarum72 S72 avatarUrl hash/id fail-closed', () {
    // A real Discord avatar hash is alphanumeric, a_-prefixed
    // (animated). Anything else must form no URL: the hash only
    // passed a trim-nonempty clean, so traversal/query shapes
    // flowed verbatim into the stored CDN avatar URL.
    const badHashes = <String>[
      '../../x',
      'a/b',
      r'a\b',
      'h?size=4096',
      'h#frag',
      'h.png?x=1',
      'a b',
      '%2e%2e%2fx',
      'a_../../x',
      'a_',
      'xyz!',
      'h1.png',
      ' abc ',
    ];
    for (final bad in badHashes) {
      test('bad hash <$bad> forms no avatar URL', () {
        expect(DiscordAuth.avatarUrl(UserId('123456789'), bad), isNull);
      });
    }

    const badIds = <String>[
      '../123',
      '12/34',
      '0',
      '000',
      '0123',
      '123456789012345678901',
      '12a3',
      ' 123 ',
      '-123',
    ];
    for (final bad in badIds) {
      test('bad id <$bad> forms no avatar URL', () {
        expect(DiscordAuth.avatarUrl(UserId(bad), 'abc123'), isNull);
      });
    }

    test('pin valid hashes keep gif/png URLs', () {
      expect(
        DiscordAuth.avatarUrl(UserId('1'), 'a_abc'),
        'https://cdn.discordapp.com/avatars/1/a_abc.gif?size=256',
      );
      expect(
        DiscordAuth.avatarUrl(UserId('123456789012345678'), 'abc123'),
        'https://cdn.discordapp.com/avatars/123456789012345678/'
        'abc123.png?size=256',
      );
      // S56 fixture pin: short alphanumeric hash stays valid.
      expect(
        DiscordAuth.avatarUrl(UserId('123456789012345678'), 'h1'),
        'https://cdn.discordapp.com/avatars/123456789012345678/'
        'h1.png?size=256',
      );
      expect(DiscordAuth.avatarUrl(UserId('1'), ''), isNull);
      expect(DiscordAuth.avatarUrl(UserId('1'), null), isNull);
      expect(DiscordAuth.avatarUrl(UserId(''), 'abc'), isNull);
    });
  });
}
