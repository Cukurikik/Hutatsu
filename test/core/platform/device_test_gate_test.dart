// Gerbang persiapan uji perangkat: validator fail-closed dari fakta
// tercatat + penjaga fakta repo. Tidak ada perangkat yang diuji di
// sini; yang dijaga adalah kejujuran klaimnya.
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/platform/device_test_gate.dart";

String read(String path) => File(path).readAsStringSync();

// Versi dibaca dari pubspec.yaml (satu-satunya sumber), tidak hardcode.
final RegExp _versionRe =
    RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)', multiLine: true);
final Match _versionMatch = _versionRe.firstMatch(read('pubspec.yaml'))!;
final String versionName = _versionMatch.group(1)!;
final int vc = int.parse(_versionMatch.group(2)!);

DeviceTestSnapshot ready({
  DeviceTestSigning signing = DeviceTestSigning.debug,
  bool claimedAsRelease = false,
  bool serverSuiteGreen = false,
  List<DeviceCheckResult> results = const <DeviceCheckResult>[],
}) => DeviceTestSnapshot(
  expectedVersionCode: vc,
  artifactVersionCode: vc,
  applicationId: deviceTestApplicationId,
  artifactAbis: <String>{"arm64-v8a"},
  abiSplitsPresent: true,
  signing: signing,
  claimedAsRelease: claimedAsRelease,
  bootTapGatePresent: true,
  kidsGateFailClosed: true,
  incognitoGateFailClosed: true,
  nsfwGateFailClosed: true,
  serverSuiteGreen: serverSuiteGreen,
  results: results,
);

List<DeviceCheckResult> allPassed({int artifactVersionCode = vc}) =>
    <DeviceCheckResult>[
      for (final surface in DeviceSurface.values)
        for (final check in requiredDeviceChecks(surface))
          DeviceCheckResult(
            surface: surface,
            check: check,
            status: DeviceCheckStatus.passed,
            evidence: "langkah tercatat, hasil terlihat, 06:30 JST",
            artifactVersionCode: artifactVersionCode,
          ),
    ];

void main() {
  group("kesiapan artefak fail-closed", () {
    test("snapshot kosong jujur: belum siap, belum device-green", () {
      final verdict = evaluateDeviceTest(const DeviceTestSnapshot());
      expect(verdict.mayStartDeviceTest, isFalse);
      expect(verdict.deviceGreen, isFalse);
      expect(
        verdict.readinessBlockers,
        containsAll(<DeviceTestBlocker>[
          DeviceTestBlocker.expectedVersionCodeMissing,
          DeviceTestBlocker.artifactVersionCodeMissing,
          DeviceTestBlocker.applicationIdMismatch,
          DeviceTestBlocker.splitAbiInvalid,
          DeviceTestBlocker.signingUnknown,
          DeviceTestBlocker.bootTapGateMissing,
          DeviceTestBlocker.kidsGateMissing,
        ]),
      );
      expect(
        verdict.outcomeBlockers,
        contains(DeviceTestBlocker.checkNotTested),
      );
    });

    test("artefak persis debug jujur boleh mulai diuji", () {
      final verdict = evaluateDeviceTest(ready());
      expect(verdict.readinessBlockers, isEmpty);
      expect(verdict.mayStartDeviceTest, isTrue);
      // Boleh mulai bukan berarti lulus: belum ada hasil tercatat.
      expect(verdict.deviceGreen, isFalse);
    });

    test("version code artefak beda dari rencana memblokir", () {
      final verdict = evaluateDeviceTest(
        const DeviceTestSnapshot(
          expectedVersionCode: vc,
          artifactVersionCode: vc - 1,
          applicationId: deviceTestApplicationId,
          artifactAbis: <String>{"arm64-v8a"},
          abiSplitsPresent: true,
          signing: DeviceTestSigning.debug,
          bootTapGatePresent: true,
          kidsGateFailClosed: true,
          incognitoGateFailClosed: true,
          nsfwGateFailClosed: true,
        ),
      );
      expect(
        verdict.readinessBlockers,
        contains(DeviceTestBlocker.versionCodeMismatch),
      );
      expect(verdict.mayStartDeviceTest, isFalse);
    });

    test("universal, tanpa splits, x86, ABI asing/kosong memblokir", () {
      DeviceTestSnapshot withAbis(Set<String> abis, {bool splits = true}) =>
          DeviceTestSnapshot(
            expectedVersionCode: vc,
            artifactVersionCode: vc,
            applicationId: deviceTestApplicationId,
            artifactAbis: abis,
            abiSplitsPresent: splits,
            signing: DeviceTestSigning.debug,
            bootTapGatePresent: true,
            kidsGateFailClosed: true,
            incognitoGateFailClosed: true,
            nsfwGateFailClosed: true,
          );
      // Satu split APK per ABI sah untuk tiap ABI yang bisa jalan.
      for (final abi in deviceTestSplitAbis) {
        expect(
          evaluateDeviceTest(withAbis(<String>{abi})).readinessBlockers,
          isNot(contains(DeviceTestBlocker.splitAbiInvalid)),
          reason: abi,
        );
      }
      // APK universal (3 ABI satu file) bukan artefak yang dikirim.
      expect(
        evaluateDeviceTest(
          withAbis(deviceTestSplitAbis),
        ).readinessBlockers,
        contains(DeviceTestBlocker.splitAbiInvalid),
      );
      // Tanpa splits sama sekali juga memblokir.
      expect(
        evaluateDeviceTest(
          withAbis(<String>{"arm64-v8a"}, splits: false),
        ).readinessBlockers,
        contains(DeviceTestBlocker.abiSplitsMissing),
      );
      final withX86 = evaluateDeviceTest(
        withAbis(<String>{"arm64-v8a", "x86"}),
      );
      expect(
        withX86.readinessBlockers,
        containsAll(<DeviceTestBlocker>[
          DeviceTestBlocker.x86_32BitPresent,
          DeviceTestBlocker.splitAbiInvalid,
        ]),
      );
      for (final abis in <Set<String>>[<String>{}, <String>{"mips"}]) {
        expect(
          evaluateDeviceTest(withAbis(abis)).readinessBlockers,
          contains(DeviceTestBlocker.splitAbiInvalid),
          reason: "$abis",
        );
      }
    });

    test("debug diklaim rilis ditolak; release jujur lolos", () {
      expect(
        evaluateDeviceTest(ready(claimedAsRelease: true)).readinessBlockers,
        contains(DeviceTestBlocker.debugClaimedAsRelease),
      );
      expect(
        evaluateDeviceTest(
          ready(signing: DeviceTestSigning.release, claimedAsRelease: true),
        ).mayStartDeviceTest,
        isTrue,
      );
    });

    test("aplikasi lama: klaim tertimpa dan masih terpasang memblokir", () {
      DeviceTestSnapshot legacy({
        bool installed = false,
        bool uninstalled = false,
        bool claimedOverwritten = false,
      }) => DeviceTestSnapshot(
        expectedVersionCode: vc,
        artifactVersionCode: vc,
        applicationId: deviceTestApplicationId,
        artifactAbis: <String>{"arm64-v8a"},
        abiSplitsPresent: true,
        signing: DeviceTestSigning.debug,
        legacyAppInstalled: installed,
        legacyManuallyUninstalled: uninstalled,
        claimedLegacyOverwritten: claimedOverwritten,
        bootTapGatePresent: true,
        kidsGateFailClosed: true,
        incognitoGateFailClosed: true,
        nsfwGateFailClosed: true,
      );
      expect(
        evaluateDeviceTest(legacy(claimedOverwritten: true)).readinessBlockers,
        contains(DeviceTestBlocker.legacyClaimedOverwritten),
      );
      // Klaim sudah uninstall tidak mengalahkan fakta masih ada.
      expect(
        evaluateDeviceTest(
          legacy(installed: true, uninstalled: true),
        ).readinessBlockers,
        contains(DeviceTestBlocker.legacyStillInstalled),
      );
      expect(
        evaluateDeviceTest(legacy(uninstalled: true)).mayStartDeviceTest,
        isTrue,
      );
    });

    test("auto-Continue dan gate keamanan hilang memblokir", () {
      final verdict = evaluateDeviceTest(
        const DeviceTestSnapshot(
          expectedVersionCode: vc,
          artifactVersionCode: vc,
          applicationId: deviceTestApplicationId,
          artifactAbis: <String>{"arm64-v8a"},
          abiSplitsPresent: true,
          signing: DeviceTestSigning.debug,
          bootTapGatePresent: true,
          bootAutoContinuePresent: true,
        ),
      );
      expect(
        verdict.readinessBlockers,
        containsAll(<DeviceTestBlocker>[
          DeviceTestBlocker.bootAutoContinuePresent,
          DeviceTestBlocker.kidsGateMissing,
          DeviceTestBlocker.incognitoGateMissing,
          DeviceTestBlocker.nsfwGateMissing,
        ]),
      );
    });
  });

  group("hasil tercatat dan device-green", () {
    test("server-green tidak pernah cukup untuk device-green", () {
      final verdict = evaluateDeviceTest(ready(serverSuiteGreen: true));
      expect(verdict.mayStartDeviceTest, isTrue);
      expect(verdict.deviceGreen, isFalse);
      expect(
        verdict.outcomeBlockers,
        contains(DeviceTestBlocker.checkNotTested),
      );
    });

    test("semua cek wajib lulus berbukti artefak sama = device-green", () {
      final verdict = evaluateDeviceTest(ready(results: allPassed()));
      expect(verdict.outcomeBlockers, isEmpty);
      expect(verdict.deviceGreen, isTrue);
    });

    test("satu gagal menahan device-green walau sisanya lulus", () {
      final results = allPassed();
      results[0] = DeviceCheckResult(
        surface: results[0].surface,
        check: results[0].check,
        status: DeviceCheckStatus.failed,
        evidence: "crash saat boot, 06:31 JST",
        artifactVersionCode: vc,
      );
      final verdict = evaluateDeviceTest(ready(results: results));
      expect(verdict.deviceGreen, isFalse);
      expect(verdict.outcomeBlockers, contains(DeviceTestBlocker.checkFailed));
    });

    test("kegagalan tidak bisa dicuci dengan hasil ganda lulus", () {
      final results = allPassed()
        ..add(
          const DeviceCheckResult(
            surface: DeviceSurface.phone,
            check: DeviceCheck.player,
            status: DeviceCheckStatus.failed,
            evidence: "gagal pertama tetap tercatat",
            artifactVersionCode: vc,
          ),
        );
      final verdict = evaluateDeviceTest(ready(results: results));
      expect(verdict.deviceGreen, isFalse);
      expect(
        verdict.outcomeBlockers,
        contains(DeviceTestBlocker.duplicateCheckResult),
      );
    });

    test("lulus tanpa bukti dan bukti build lama tidak dihitung", () {
      final noEvidence = allPassed();
      noEvidence[0] = DeviceCheckResult(
        surface: noEvidence[0].surface,
        check: noEvidence[0].check,
        status: DeviceCheckStatus.passed,
        artifactVersionCode: vc,
      );
      expect(
        evaluateDeviceTest(ready(results: noEvidence)).outcomeBlockers,
        contains(DeviceTestBlocker.checkEvidenceMissing),
      );
      final stale = evaluateDeviceTest(
        ready(results: allPassed(artifactVersionCode: vc - 1)),
      );
      expect(stale.deviceGreen, isFalse);
      expect(
        stale.outcomeBlockers,
        contains(DeviceTestBlocker.checkResultForWrongArtifact),
      );
    });

    test("cek permukaan salah ditolak (D-pad di HP, ekstensi auto iOS)", () {
      final results = allPassed()
        ..addAll(const <DeviceCheckResult>[
          DeviceCheckResult(
            surface: DeviceSurface.phone,
            check: DeviceCheck.tvDpad,
            status: DeviceCheckStatus.passed,
            evidence: "tidak berlaku",
            artifactVersionCode: vc,
          ),
          DeviceCheckResult(
            surface: DeviceSurface.ios,
            check: DeviceCheck.officialExtensionsAuto,
            status: DeviceCheckStatus.passed,
            evidence: "iOS tanpa dynamic loading",
            artifactVersionCode: vc,
          ),
        ]);
      final verdict = evaluateDeviceTest(ready(results: results));
      expect(verdict.deviceGreen, isFalse);
      expect(
        verdict.outcomeBlockers,
        contains(DeviceTestBlocker.checkNotRequiredForSurface),
      );
    });

    test("matriks cek wajib per permukaan sesuai runbook", () {
      expect(
        requiredDeviceChecks(DeviceSurface.tv),
        contains(DeviceCheck.tvDpad),
      );
      expect(
        requiredDeviceChecks(DeviceSurface.phone),
        isNot(contains(DeviceCheck.tvDpad)),
      );
      expect(
        requiredDeviceChecks(DeviceSurface.ios),
        contains(DeviceCheck.extensionsHonestUnavailable),
      );
      expect(
        requiredDeviceChecks(DeviceSurface.ios),
        isNot(contains(DeviceCheck.officialExtensionsAuto)),
      );
      for (final surface in DeviceSurface.values) {
        expect(
          requiredDeviceChecks(surface),
          containsAll(<DeviceCheck>[
            DeviceCheck.bootTapGate,
            DeviceCheck.player,
            DeviceCheck.kidsIncognitoNsfwGates,
            DeviceCheck.deepLink,
            DeviceCheck.twoDeviceSync,
          ]),
        );
      }
    });
  });

  group("fakta repo yang dijaga", () {
    test("satu aplikasi, abiFilters 3 ABI split di gradle", () {
      final gradle = read("android/app/build.gradle.kts");
      expect(gradle, contains('applicationId = "com.hutatsu.app"'));
      expect(
        gradle,
        isNot(contains("abiFilters.addAll")),
      );
      expect(gradle, isNot(contains("splits {")));
      expect(gradle, contains('"**/x86/**"'));
    });

    test("deteksi aplikasi lama dihapus seluruhnya", () {
      expect(
        File("lib/core/legacy_app/legacy_app_service.dart").existsSync(),
        isFalse,
      );
    });

    test("boot ketukan tanpa timer auto-Continue", () {
      final bootGate = read("lib/core/boot/boot_gate.dart");
      expect(bootGate, contains("Retry / Continue"));
      expect(bootGate, isNot(contains("Timer")));
    });

    test("NSFW tersaring bawaan dan deep link hutatsu terdaftar", () {
      final prefs = read("lib/core/playback/playback_prefs.dart");
      expect(prefs, contains("defaultValue: false"));
      final manifest = read("android/app/src/main/AndroidManifest.xml");
      expect(manifest, contains('android:scheme="hutatsu"'));
    });

    test("runbook jujur belum diuji dan menyebut gerbang owner", () {
      final runbook = read("docs/DEVICE-TEST.md");
      expect(runbook, contains("belum diuji"));
      expect(runbook, contains("Server-green bukan device-green"));
      expect(runbook, contains("tidak\n  pernah tertimpa"));
      expect(runbook, contains("belum terverifikasi"));
      expect(runbook, contains("Gerbang owner persis"));
      expect(runbook, contains("device_test_gate.dart"));
    });

    test("version code dibaca dari pubspec", () {
      expect(vc, greaterThan(0));
      expect(read("pubspec.yaml"), contains("version: $versionName+$vc"));
    });
  });
}
