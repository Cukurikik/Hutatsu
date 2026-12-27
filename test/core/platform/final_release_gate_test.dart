// Gerbang audit rilis akhir: validator fail-closed dari fakta tercatat
// + penjaga fakta repo. Tidak ada rilis yang dilakukan di sini; yang
// dijaga adalah kejujuran klaim siap-rilisnya.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/final_release_gate.dart';

String read(String path) => File(path).readAsStringSync();

// Versi dibaca dari pubspec.yaml (satu-satunya sumber), tidak hardcode.
final RegExp _versionRe = RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)', multiLine: true);
final Match _versionMatch = _versionRe.firstMatch(read('pubspec.yaml'))!;
final String versionName = _versionMatch.group(1)!;
final int vc = int.parse(_versionMatch.group(2)!);

FinalReleaseSnapshot ready() => FinalReleaseSnapshot(
  plannedVersionCode: vc,
  artifactVersionCode: vc,
  artifactVersionName: '2.4.0',
  releaseVersionName: '2.4.0',
  applicationId: finalReleaseApplicationId,
  artifactAbis: <String>{'arm64-v8a'},
  hasAbiSplits: true,
  ownerKeystorePresent: true,
  releaseSigningSecretsPresent: true,
  signerFingerprintMatchesOwner: true,
  signerIsDebugKey: false,
  releaseChannelDecided: true,
  fullSuiteGreenOnArtifactHead: true,
  analyzeCleanOnArtifactHead: true,
  legacyTraceGateGreen: true,
  deviceGreenOnArtifactVersionCode: true,
  platformCutoverReady: true,
  changelogInRepoWithDatedRelease: true,
  changelogHistoryIntact: true,
  workflowActionsPinnedToSha: true,
  noTrackedSecrets: true,
  sensitivePermissionsJustified: true,
  publicClaimsVerified: true,
  previousReleaseRetainedForRollback: true,
  ownerExplicitlyOrderedRelease: true,
);

void main() {
  group('verdict rilis fail-closed', () {
    test('snapshot kosong jujur: belum boleh rilis stabil', () {
      final verdict = evaluateFinalRelease(const FinalReleaseSnapshot());
      expect(verdict.mayReleaseStable, isFalse);
      expect(
        verdict.blockers,
        containsAll(<FinalReleaseBlocker>[
          FinalReleaseBlocker.plannedVersionCodeMissing,
          FinalReleaseBlocker.versionNameNotRelease,
          FinalReleaseBlocker.applicationIdMismatch,
          FinalReleaseBlocker.splitAbiInvalid,
          FinalReleaseBlocker.abiSplitsMissing,
          FinalReleaseBlocker.ownerKeystoreMissing,
          FinalReleaseBlocker.signerIsDebugKey,
          FinalReleaseBlocker.deviceNotGreen,
          FinalReleaseBlocker.changelogMissingOrUndated,
          FinalReleaseBlocker.workflowActionsNotPinnedToSha,
          FinalReleaseBlocker.ownerReleaseOrderMissing,
        ]),
      );
    });

    test('semua fakta terbukti: boleh rilis stabil', () {
      final verdict = evaluateFinalRelease(ready());
      expect(verdict.blockers, isEmpty);
      expect(verdict.mayReleaseStable, isTrue);
    });

    test('debug-signed tidak pernah lolos sehijau apa pun suite', () {
      final s = ready();
      final verdict = evaluateFinalRelease(
        FinalReleaseSnapshot(
          plannedVersionCode: s.plannedVersionCode,
          artifactVersionCode: s.artifactVersionCode,
          artifactVersionName: s.artifactVersionName,
          releaseVersionName: s.releaseVersionName,
          applicationId: s.applicationId,
          artifactAbis: s.artifactAbis,
          hasAbiSplits: true,
          ownerKeystorePresent: true,
          releaseSigningSecretsPresent: true,
          signerFingerprintMatchesOwner: true,
          signerIsDebugKey: true,
          releaseChannelDecided: true,
          fullSuiteGreenOnArtifactHead: true,
          analyzeCleanOnArtifactHead: true,
          legacyTraceGateGreen: true,
          deviceGreenOnArtifactVersionCode: true,
          platformCutoverReady: true,
          changelogInRepoWithDatedRelease: true,
          changelogHistoryIntact: true,
          workflowActionsPinnedToSha: true,
          noTrackedSecrets: true,
          sensitivePermissionsJustified: true,
          publicClaimsVerified: true,
          previousReleaseRetainedForRollback: true,
          ownerExplicitlyOrderedRelease: true,
        ),
      );
      expect(verdict.blockers, <FinalReleaseBlocker>[
        FinalReleaseBlocker.signerIsDebugKey,
      ]);
    });

    test('version code artefak beda rencana merge memblokir', () {
      final verdict = evaluateFinalRelease(
        const FinalReleaseSnapshot(
          plannedVersionCode: vc,
          artifactVersionCode: vc - 1,
        ),
      );
      expect(
        verdict.blockers,
        contains(FinalReleaseBlocker.artifactVersionCodeMismatch),
      );
    });

    test('version name internal bukan SemVer rilis memblokir', () {
      for (final name in <String?>[null, '2.4', '2.4.0-beta', 'v2.4.0']) {
        final verdict = evaluateFinalRelease(
          FinalReleaseSnapshot(
            artifactVersionName: name,
            releaseVersionName: name,
          ),
        );
        expect(
          verdict.blockers,
          contains(FinalReleaseBlocker.versionNameNotRelease),
          reason: '$name',
        );
      }
    });

    test('universal, x86, ABI kosong/asing memblokir; satu ABI sah', () {
      for (final abi in finalReleaseSplitAbis) {
        expect(
          evaluateFinalRelease(
            FinalReleaseSnapshot(
              artifactAbis: <String>{abi},
              hasAbiSplits: true,
            ),
          ).blockers,
          isNot(contains(FinalReleaseBlocker.splitAbiInvalid)),
          reason: abi,
        );
      }
      for (final abis in <Set<String>>[
        <String>{'armeabi-v7a', 'arm64-v8a', 'x86_64'},
        <String>{'arm64-v8a', 'x86'},
        <String>{'mips'},
        <String>{},
      ]) {
        final verdict = evaluateFinalRelease(
          FinalReleaseSnapshot(artifactAbis: abis),
        );
        expect(
          verdict.blockers,
          contains(FinalReleaseBlocker.splitAbiInvalid),
          reason: '$abis',
        );
      }
    });

    test('tanpa perintah owner eksplisit tidak ada rilis', () {
      final verdict = evaluateFinalRelease(const FinalReleaseSnapshot());
      expect(
        verdict.blockers,
        contains(FinalReleaseBlocker.ownerReleaseOrderMissing),
      );
      final badVc = evaluateFinalRelease(
        const FinalReleaseSnapshot(plannedVersionCode: 0),
      );
      expect(
        badVc.blockers,
        contains(FinalReleaseBlocker.plannedVersionCodeMissing),
      );
    });
  });

  group('fakta repo hari ini (jujur, bukan klaim siap)', () {
    test('pubspec version dibaca dari pubspec, tidak hardcode', () {
      final pubspec = read('pubspec.yaml');
      expect(vc, greaterThan(0));
      expect(pubspec, contains('version: $versionName+$vc'));
    });

    test('applicationId dan abiFilters split persis', () {
      final gradle = read('android/app/build.gradle.kts');
      expect(gradle, contains('applicationId = "com.hutatsu.app"'));
      expect(
        gradle,
        isNot(contains("abiFilters.addAll")),
      );
      expect(gradle, contains('HUTATSU_REQUIRE_RELEASE_SIGNING'));
    });

    test('material signing dan secret di luar git', () {
      final androidIgnore = read('android/.gitignore');
      expect(androidIgnore, contains('key.properties'));
      expect(androidIgnore, contains('**/*.keystore'));
      expect(androidIgnore, contains('app/google-services.json'));
      expect(File('android/key.properties').existsSync(), isFalse);
    });

    test('semua workflow pin SHA penuh: bukan pemblokir lagi', () {
      final files = Directory('.github/workflows')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.yml') || f.path.endsWith('.yaml'))
          .toList();
      expect(files, isNotEmpty);
      final uses = <String>[];
      for (final file in files) {
        uses.addAll(
          RegExp(
            r'uses:\s*(\S+)',
          ).allMatches(file.readAsStringSync()).map((m) => m.group(1)!),
        );
      }
      expect(uses.length, greaterThanOrEqualTo(24));
      // Fail-closed: action eksternal wajib owner/repo@SHA-40 persis.
      // Tag/branch yang bisa berpindah, SHA pendek, docker://, dan
      // action lokal tanpa review pin semuanya gagal di sini.
      for (final use in uses) {
        expect(
          RegExp(
            r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+@[0-9a-f]{40}$',
          ).hasMatch(use),
          isTrue,
          reason: 'uses tidak pin SHA penuh: $use',
        );
      }
      final verdict = evaluateFinalRelease(
        const FinalReleaseSnapshot(workflowActionsPinnedToSha: true),
      );
      expect(
        verdict.blockers,
        isNot(contains(FinalReleaseBlocker.workflowActionsNotPinnedToSha)),
      );
    });

    test('changelog di repo, seksi rilis bertanggal penuh belum: '
        'pemblokir jujur tercatat', () {
      // CHANGELOG.md + PRIVACY.md kini di repo (Unreleased teratas,
      // riwayat utuh), tetapi itu bukan seksi rilis bertanggal penuh
      // untuk SemVer rilis: pemblokir hanya gugur bila ada heading
      // ## [x.y.z] - YYYY-MM-DD di bawah Unreleased.
      final file = File('CHANGELOG.md');
      expect(file.existsSync(), isTrue);
      expect(File('docs/PRIVACY.md').existsSync(), isTrue);
      final text = file.readAsStringSync();
      final dated = RegExp(
        r'^## \[\d+\.\d+\.\d+\] - \d{4}-\d{2}-\d{2}',
        multiLine: true,
      ).hasMatch(text);
      final verdict = evaluateFinalRelease(
        FinalReleaseSnapshot(
          changelogInRepoWithDatedRelease: dated,
          changelogHistoryIntact: text.contains('## [2.3.7]'),
        ),
      );
      expect(
        verdict.blockers.contains(
          FinalReleaseBlocker.changelogMissingOrUndated,
        ),
        !dated,
      );
    });

    test('runbook audit rilis menyebut klaim terlarang', () {
      final runbook = read('docs/RELEASE-AUDIT.md');
      expect(runbook, contains('server-green bukan device-green'));
      expect(runbook, contains('Debug-signed bukan rilis'));
      expect(runbook, contains('pin SHA'));
      expect(runbook, contains('perintah owner'));
    });
  });
}
