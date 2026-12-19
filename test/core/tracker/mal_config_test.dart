import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/environment.dart';

void main() {
  group('MyAnimeList OAuth configuration', () {
    test('redirect uses the hutatsu scheme', () {
      expect(Environment.malRedirectScheme, 'hutatsu');
      expect(Environment.malRedirectUri, 'hutatsu://mal-auth');
    });

    test('client id is a provisioned 32-char hex id', () {
      expect(Environment.malClientId.length, 32);
      expect(
        RegExp(r'^[0-9a-f]+$').hasMatch(Environment.malClientId),
        isTrue,
      );
    });
  });
}
