import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/security/key_classification.dart';
import 'package:hutatsu/core/security/logout_wipe.dart';
import 'package:hutatsu/core/security/threat_model.dart';

void main() {
  group('key classification gate', () {
    test('registry is complete and consistent', () {
      expect(validateKeyRegistry(), isEmpty);
    });

    test('server-only and signing keys never allowed in app', () {
      for (final entry in kKeyRegistry.where((e) => e.mustNeverShip)) {
        expect(entry.allowedInApp, isFalse, reason: entry.name);
      }
    });

    test('legacy embedded debt is pinned to the known entry', () {
      expect(legacyEmbeddedKeyNames(), ['simkl-client-secret-legacy']);
    });

    test('validator rejects a server secret allowed in app', () {
      const bad = KeyEntry(
        name: 'x',
        keyClass: KeyClass.serverOnly,
        allowedInApp: true,
        storage: 's',
        rotation: 'r',
      );
      expect(validateKeyRegistry([bad]), isNotEmpty);
    });

    test('lib/ contains no server-secret patterns', () {
      final patterns = <RegExp>[
        RegExp(r'sb_secret_[A-Za-z0-9]'),
        RegExp(r'SUPABASE_SERVICE_ROLE'),
        RegExp(r'BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY'),
        RegExp(r'''['"]service_role['"]'''),
        RegExp(r'CLOUDFLARE_API_TOKEN'),
      ];
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final text = entity.readAsStringSync();
        for (final pattern in patterns) {
          if (pattern.hasMatch(text)) {
            offenders.add('${entity.path}:${pattern.pattern}');
          }
        }
      }
      // Allowlist sempit persis satu: nama env CLOUDFLARE_API_TOKEN
      // di managed_index_publish_policy adalah nama secret server
      // yang boleh dirujuk konfigurasi publish (managedIndexPublish-
      // SecretNames), bukan nilai secret. Offender lain, atau entri
      // ini hilang/bertambah, wajib gagal agar ditinjau ulang.
      expect(
        offenders,
        [
          'lib/core/extensions/managed_index_publish_policy.dart:'
              'CLOUDFLARE_API_TOKEN',
        ],
        reason: 'hanya nama env, tanpa nilai secret di lib/',
      );
    });
  });

  group('threat model gate', () {
    test('model is complete: mitigation, residual, invariants', () {
      expect(validateThreatModel(), isEmpty);
      expect(kThreatModel.length, greaterThanOrEqualTo(12));
      expect(kSecurityInvariants.length, 10);
    });

    test('core invariants are present verbatim by id', () {
      final ids = kSecurityInvariants.map((i) => i.id).toSet();
      expect(ids, containsAll(['I1', 'I2', 'I3', 'I4', 'I5', 'I8']));
    });

    test('human document exists with the required sections', () {
      final doc = File('docs/SECURITY-THREAT-MODEL.md').readAsStringSync();
      for (final section in [
        '## Assets',
        '## Trust boundaries',
        '## Invariants',
        '## Key classification',
        '## Logout wipe',
        '## Residual risks',
      ]) {
        expect(doc, contains(section));
      }
    });
  });

  group('logout wipe runner', () {
    WipeStep step(String name, Future<void> Function() run) =>
        WipeStep(name: name, category: WipeCategory.session, run: run);

    test('clean only when every step succeeds', () async {
      final report = await const LogoutWipeRunner().run([
        step('a', () async {}),
        step('b', () async {}),
      ]);
      expect(report.isClean, isTrue);
      expect(report.failedSteps, isEmpty);
    });

    test('a failing step does not stop later steps and is named',
        () async {
      var laterRan = false;
      final report = await const LogoutWipeRunner().run([
        step('broken', () async => throw StateError('x')),
        step('later', () async => laterRan = true),
      ]);
      expect(laterRan, isTrue);
      expect(report.isClean, isFalse);
      expect(report.failedSteps, ['broken']);
      expect(report.summary, contains('partial'));
    });

    test('a hanging step times out and is reported failed', () async {
      final report = await const LogoutWipeRunner(
        stepTimeout: Duration(milliseconds: 50),
      ).run([
        step('hang', () => Future<void>.delayed(
              const Duration(seconds: 5),
            )),
      ]);
      expect(report.isClean, isFalse);
      expect(report.failedSteps, ['hang']);
    });

    test('empty wipe is vacuously clean but counted', () async {
      final report = await const LogoutWipeRunner().run([]);
      expect(report.isClean, isTrue);
      expect(report.summary, contains('(0)'));
    });
  });
}
