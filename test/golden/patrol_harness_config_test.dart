// Host-side guard for the Patrol E2E harness (patrol_test/).
//
// The on-device scenarios cannot run on a plain test host, so this
// guard pins the contract they rely on: patrol is an exact-pinned
// dev-only dependency (never shipped in the app), its config names
// the real application identity, the scenarios drive only the boot
// seam, and no credential/network/storage surface creeps into the
// E2E tree. Native runner wiring (Android instrumentation, iOS UI
// test target, nightly workflow) is owned by the patrol setup round;
// this guard deliberately does not duplicate it.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('patrol harness config', () {
    final pubspec = _read('pubspec.yaml');

    test('patrol is exact-pinned in dev_dependencies only', () {
      final devSection = pubspec.split('dev_dependencies:').last;
      expect(devSection, contains('patrol: 4.11.0'));
      final runtimeSection =
          pubspec.split('dev_dependencies:').first.split('dependencies:').last;
      expect(runtimeSection, isNot(contains('patrol')));
    });

    test('patrol config names the real application identity', () {
      expect(pubspec, contains('app_name: Hutatsu'));
      expect(pubspec, contains('package_name: com.hutatsu.app'));
      expect(pubspec, contains('bundle_id: com.hutatsu.app'));
    });

    test('scenarios drive only the boot seam, no sensitive surface', () {
      final harness = _read('patrol_test/support/boot_e2e_harness.dart');
      final scenarios = _read('patrol_test/boot_decision_e2e_test.dart');
      // Comments may name the forbidden surfaces to explain why they
      // are forbidden; only code is guarded.
      String codeOnly(String source) => source
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      for (final source in [codeOnly(harness), codeOnly(scenarios)]) {
        expect(source, isNot(contains('bootHutatsu')));
        expect(source, isNot(contains('http')));
        expect(source, isNot(contains('password')));
        expect(source, isNot(contains('token')));
      }
      expect(harness, contains('BootSplashApp'));
      expect(scenarios, contains('patrolTest'));
    });

    test('generated patrol artefacts stay out of git', () {
      final gitignore = _read('.gitignore');
      expect(gitignore, contains('patrol_test/test_bundle.dart'));
      expect(gitignore, contains('.patrol.env'));
    });
  });
}
