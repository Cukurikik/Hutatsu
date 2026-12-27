import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/analytics/analytics.dart';

// Ronde 60 structural guards: the Firebase gaps closed from code —
// release workflow fail-hard, CI config validation, nightly flavor
// decision, iOS/tvOS plist + entitlement + APNs path, and the
// Analytics observer staying fail-closed without Firebase. The owner-only
// remainder (secrets, plist files, APNs key, Console) is not code and
// is listed in the ronde report, not asserted here.

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('release workflow Firebase (ronde 60)', () {
    final release = _read('.github/workflows/release.yml');

    test('Firebase secret is required and checked up front', () {
      expect(
        release,
        contains(
          'for s in ANDROID_KEYSTORE_BASE64 ANDROID_KEYSTORE_PASSWORD '
          'ANDROID_KEY_PASSWORD ANDROID_KEY_ALIAS '
          'FIREBASE_GOOGLE_SERVICES_JSON; do',
        ),
      );
    });

    test('decode step fail-hard, validates package, runs before build', () {
      final decode = release.indexOf(
        'Provide google-services.json (required for release)',
      );
      final build = release.indexOf('Build release AAB + split APKs per ABI');
      expect(decode, greaterThanOrEqualTo(0));
      expect(build, greaterThan(decode));
      // Decode accepts raw JSON or base64-of-JSON (owner log 27 Dec:
      // a plain-JSON secret base64-decoded to garbage and Firebase
      // shipped dead). Pin that stronger form, and pin against
      // regressing to the base64-only printf decode.
      expect(release, contains('cfg = json.loads(raw)'));
      expect(
        release,
        contains('base64.b64decode(raw, validate=True)'),
      );
      expect(
        release,
        contains(
          'FIREBASE_GOOGLE_SERVICES_JSON did not decode to valid JSON',
        ),
      );
      expect(
        release,
        isNot(contains('base64 -d > android/app/google-services.json')),
      );
      expect(release, contains('FIREBASE_GOOGLE_SERVICES_JSON secret missing'));
      expect(release, contains("'com.hutatsu.app' not in pkgs"));
      // The secret value itself is never printed.
      expect(release, isNot(contains('echo "\$FIREBASE')));
      expect(release, isNot(contains('set -x')));
    });

    test('ci.yml keeps optional decode but validates a present secret', () {
      final ci = _read('.github/workflows/ci.yml');
      expect(ci, contains('building without Firebase config'));
      expect(ci, contains("'com.hutatsu.app' not in pkgs"));
      expect(ci, isNot(contains('echo "\$FIREBASE')));
    });

    test('nightly states the unregistered-flavor decision', () {
      final nightly = _read('.github/workflows/nightly.yml');
      expect(nightly, contains('com.hutatsu.app.nightly'));
      expect(nightly, contains('Firebase is off in nightly by decision'));
      expect(nightly, isNot(contains('FIREBASE_GOOGLE_SERVICES_JSON')));
    });
  });

  group('iOS/tvOS Firebase path (ronde 60)', () {
    test('both projects ship the plist when the owner drops it in', () {
      for (final platform in ['ios', 'tvos']) {
        final pbx = _read('$platform/Runner.xcodeproj/project.pbxproj');
        expect(pbx, contains('GoogleService-Info.plist in Resources'),
            reason: platform);
        expect(pbx, contains('PRODUCT_BUNDLE_IDENTIFIER = com.hutatsu.app'),
            reason: platform);
        // The real plist is never committed.
        expect(_read('$platform/.gitignore'),
            contains('Runner/GoogleService-Info.plist'),
            reason: platform);
      }
      expect(_read('android/.gitignore'), contains('app/google-services.json'));
    });

    test('APNs entitlement + background mode on iOS and tvOS', () {
      for (final platform in ['ios', 'tvos']) {
        final ent = _read('$platform/Runner/Runner.entitlements');
        expect(ent, contains('aps-environment'), reason: platform);
        final info = _read('$platform/Runner/Info.plist');
        expect(info, contains('remote-notification'), reason: platform);
        final pbx = _read('$platform/Runner.xcodeproj/project.pbxproj');
        expect(pbx, contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements'),
            reason: platform);
      }
      // tvOS: all three Runner configurations carry the entitlement.
      final tvosPbx = _read('tvos/Runner.xcodeproj/project.pbxproj');
      expect(
        'CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements'
            .allMatches(tvosPbx)
            .length,
        3,
      );
    });
  });

  group('Analytics observer without Firebase (ronde 60, F2 gate)', () {
    test('gate observer is stable, fail-closed, and not the SDK observer', () {
      // F2 replaced the Firebase observer with Hutatsu's own
      // static-route observer. It can exist before Firebase init
      // because it only reports after the gate opens; without a
      // Firebase app and loaded adult identity it sends nothing.
      final first = Analytics.observer;
      final second = Analytics.observer;
      expect(first, isA<AnalyticsRouteObserver>());
      expect(identical(first, second), isTrue);
      expect(Analytics.enabled, isFalse);
    });
  });
}
