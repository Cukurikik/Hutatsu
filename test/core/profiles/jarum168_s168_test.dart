import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/profiles/profile_avatar_reference.dart';

void main() {
  group('jarum168 isKlipyAvatarMediaUrl fail-closed', () {
    test('rejects credentials, odd ports, empty path, fragment, raw space',
        () {
      for (final bad in [
        'https://user:pass@static.klipy.com/a.gif',
        'https://static.klipy.com:8443/a.gif',
        'https://static.klipy.com:0/a.gif',
        'https://static.klipy.com',
        'https://static.klipy.com/',
        'https://static.klipy.com/a.gif#frag',
        'https://static.klipy.com/a b.gif',
      ]) {
        expect(isKlipyAvatarMediaUrl(bad), isFalse, reason: bad);
      }
    });

    test('keeps valid Klipy media URLs exactly', () {
      for (final good in [
        'https://static.klipy.com/zoro-avatar.gif',
        'https://static1.klipy.com/a/b.gif?x=1',
        'https://static2.klipy.com:443/a.gif',
        'HTTPS://STATIC.KLIPY.COM/a.gif',
      ]) {
        expect(isKlipyAvatarMediaUrl(good), isTrue, reason: good);
      }
      expect(isKlipyAvatarMediaUrl(null), isFalse);
      expect(isKlipyAvatarMediaUrl('http://static.klipy.com/a.gif'), isFalse);
      expect(isKlipyAvatarMediaUrl('https://evil.com/a.gif'), isFalse);
    });
  });
}
