import 'dart:io';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/analytics/analytics.dart';

// Ronde 60 structural guards: the Firebase gaps closed from code —
// release workflow fail-hard, CI config validation, nightly flavor
// decision, iOS/tvOS plist + entitlement + APNs path, and the
// Analytics observer fallback never being cached. The owner-only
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
      final build = release.indexOf('Build release AAB + APK');
      expect(decode, greaterThanOrEqualTo(0));
      expect(build, greaterThan(decode));
      expect(
        release,
        contains(
          'printf \'%s\' "\$FIREBASE_GOOGLE_SERVICES_JSON" | base64 -d '
          '> android/app/google-services.json',
        ),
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

  group('Analytics observer without Firebase (ronde 60)', () {
    test('fallback observer is a no-op and is never cached', () {
      // No Firebase app in this process: the real observer cannot be
      // built. Each access must re-check (not serve a cached no-op), so
      // a later successful Firebase init can upgrade screen_view.
      final first = Analytics.observer;
      final second = Analytics.observer;
      expect(first, isA<NavigatorObserver>());
      expect(first, isNot(isA<FirebaseAnalyticsObserver>()));
      expect(identical(first, second), isFalse);
      expect(Analytics.enabled, isFalse);
    });
  });
}
