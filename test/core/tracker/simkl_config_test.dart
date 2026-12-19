import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';

void main() {
  group('Simkl OAuth configuration', () {
    test('redirect is exactly the registered hutatsu://auth/simkl', () {
      expect(Environment.simklRedirectScheme, 'hutatsu');
      expect(Environment.simklRedirectHost, 'auth');
      expect(Environment.simklRedirectPath, '/simkl');
      expect(Environment.simklRedirectUri, 'hutatsu://auth/simkl');
    });

    test('client id is provisioned (non-empty 64-char hex)', () {
      expect(Environment.simklClientId, isNotEmpty);
      expect(Environment.simklClientId.length, 64);
      expect(
        RegExp(r'^[0-9a-f]+$').hasMatch(Environment.simklClientId),
        isTrue,
      );
    });

    test('no client secret is hardcoded (dart-define, empty default)', () {
      expect(Environment.simklClientSecret, isEmpty);
    });

    test('authorize URL carries code flow + exact redirect', () {
      final uri = SimklService.authorizeUri;
      expect(uri.scheme, 'https');
      expect(uri.host, 'simkl.com');
      expect(uri.path, '/oauth/authorize');
      expect(uri.queryParameters['response_type'], 'code');
      expect(uri.queryParameters['client_id'], Environment.simklClientId);
      expect(uri.queryParameters['redirect_uri'], 'hutatsu://auth/simkl');
    });

    test('redirect parser accepts only hutatsu://auth/simkl', () {
      expect(
        SimklService.isSimklRedirect(
            Uri.parse('hutatsu://auth/simkl?code=abc')),
        isTrue,
      );
      for (final bad in [
        'hutatsu://simkl-auth?code=abc',
        'hutatsu://auth/other?code=abc',
        'hutatsu://auth?code=abc',
        'https://auth/simkl?code=abc',
      ]) {
        expect(SimklService.isSimklRedirect(Uri.parse(bad)), isFalse,
            reason: bad);
      }
    });

    test('Android manifest claims hutatsu://auth/simkl only for Simkl', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(
        manifest,
        contains('<data android:scheme="hutatsu" android:host="auth" '
            'android:pathPrefix="/simkl"/>'),
      );
      expect(manifest, isNot(contains('android:host="simkl-auth"')));
    });
  });
}
