// Guards the Patrol E2E nightly wiring so a careless edit cannot
// silently unpin the dev dependency, point the tests at the wrong
// package/bundle, drop the native runners, or turn the nightly
// workflow into a push-triggered/secret-using job. The Patrol tests
// themselves run on an emulator (patrol_test/), not here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String read(String path) => File(path).readAsStringSync();

void main() {
  group('patrol E2E config', () {
    test('patrol is an exact dev-only pin with Hutatsu identity', () {
      final pubspec = read('pubspec.yaml');
      final devDeps = pubspec.split('dev_dependencies:').last;
      expect(devDeps, contains('patrol: 4.11.0'));
      // Not a runtime dependency: the main dependencies block (before
      // dev_dependencies) must not mention patrol at all.
      expect(pubspec.split('dev_dependencies:').first, isNot(contains('patrol')));
      expect(pubspec, contains('app_name: Hutatsu'));
      expect(pubspec, contains('package_name: com.hutatsu.app'));
      expect(pubspec, contains('bundle_id: com.hutatsu.app'));
    });

    test('smoke test pumps only the boot seam, no credentials/content', () {
      final smoke = read('patrol_test/boot_smoke_test.dart');
      expect(smoke, contains('BootSplashApp'));
      expect(smoke, contains('patrolTest'));
      for (final banned in <String>[
        'bootHutatsu',
        'getIt',
        'supabase',
        'Supabase',
        'password',
        'token',
      ]) {
        expect(smoke, isNot(contains(banned)), reason: banned);
      }
    });

    test('native runners are wired for Android and iOS', () {
      final gradle = read('android/app/build.gradle.kts');
      expect(gradle, contains('pl.leancode.patrol.PatrolJUnitRunner'));
      expect(gradle, contains('clearPackageData'));
      expect(gradle, contains('ANDROIDX_TEST_ORCHESTRATOR'));
      expect(gradle, contains('androidx.test:orchestrator:1.5.1'));

      final androidTest = read(
        'android/app/src/androidTest/java/com/hutatsu/app/'
        'MainActivityTest.java',
      );
      expect(androidTest, contains('package com.hutatsu.app;'));
      expect(androidTest, contains('PatrolJUnitRunner'));

      final iosTest = read('ios/RunnerUITests/RunnerUITests.m');
      expect(iosTest, contains('PATROL_INTEGRATION_TEST_IOS_RUNNER'));
      expect(read('ios/Podfile'), contains("target 'RunnerUITests'"));
    });

    test('nightly workflow is schedule/dispatch only, pinned, no secrets',
        () {
      final workflow = read('.github/workflows/patrol-nightly.yml');
      expect(workflow, contains('schedule:'));
      expect(workflow, contains('cron:'));
      expect(workflow, contains('workflow_dispatch:'));
      expect(workflow, isNot(contains('push:')));
      expect(workflow, isNot(contains('pull_request:')));
      expect(workflow, isNot(contains('secrets.')));
      expect(workflow, contains('patrol_cli 4.10.0'));
      expect(workflow, contains('android-emulator-runner'));
      expect(
        workflow,
        contains('patrol test --verbose --target patrol_test/boot_smoke_test.dart'),
      );
    });

    test('generated bundle and patrol env stay gitignored', () {
      final gitignore = read('.gitignore');
      expect(gitignore, contains('test_bundle.dart'));
      expect(gitignore, contains('.patrol.env'));
    });
  });
}
