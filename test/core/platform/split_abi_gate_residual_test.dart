import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/platform/device_test_gate.dart";
import "package:hutatsu/core/platform/final_release_gate.dart";

/// Residual split-per-ABI: gerbang uji perangkat + rilis akhir tidak
/// boleh lagi menuntut APK universal (3 ABI satu file). Artefak yang
/// dikirim adalah satu split APK per ABI; universal memblokir.
void main() {
  test("konstanta split berisi tepat 3 ABI yang bisa jalan", () {
    expect(deviceTestSplitAbis, <String>{
      "armeabi-v7a",
      "arm64-v8a",
      "x86_64",
    });
    expect(finalReleaseSplitAbis, deviceTestSplitAbis);
  });

  test("satu ABI sah, universal/kosong/asing memblokir di dua gerbang", () {
    for (final abi in deviceTestSplitAbis) {
      final device = evaluateDeviceTest(
        DeviceTestSnapshot(
          artifactAbis: <String>{abi},
          abiSplitsPresent: true,
        ),
      );
      expect(
        device.readinessBlockers,
        isNot(contains(DeviceTestBlocker.splitAbiInvalid)),
        reason: abi,
      );
      final release = evaluateFinalRelease(
        FinalReleaseSnapshot(
          artifactAbis: <String>{abi},
          hasAbiSplits: true,
        ),
      );
      expect(
        release.blockers,
        isNot(contains(FinalReleaseBlocker.splitAbiInvalid)),
        reason: abi,
      );
    }
    for (final abis in <Set<String>>[
      deviceTestSplitAbis,
      <String>{},
      <String>{"x86"},
      <String>{"mips"},
    ]) {
      expect(
        evaluateDeviceTest(
          DeviceTestSnapshot(artifactAbis: abis, abiSplitsPresent: true),
        ).readinessBlockers,
        contains(DeviceTestBlocker.splitAbiInvalid),
        reason: "$abis",
      );
      expect(
        evaluateFinalRelease(
          FinalReleaseSnapshot(artifactAbis: abis, hasAbiSplits: true),
        ).blockers,
        contains(FinalReleaseBlocker.splitAbiInvalid),
        reason: "$abis",
      );
    }
  });

  test("tanpa splits memblokir dua gerbang", () {
    expect(
      evaluateDeviceTest(
        const DeviceTestSnapshot(
          artifactAbis: <String>{"arm64-v8a"},
        ),
      ).readinessBlockers,
      contains(DeviceTestBlocker.abiSplitsMissing),
    );
    expect(
      evaluateFinalRelease(
        const FinalReleaseSnapshot(
          artifactAbis: <String>{"arm64-v8a"},
        ),
      ).blockers,
      contains(FinalReleaseBlocker.abiSplitsMissing),
    );
  });

  test("sumber gate tidak lagi mengunci kontrak universal", () {
    for (final path in <String>[
      "lib/core/platform/device_test_gate.dart",
      "lib/core/platform/final_release_gate.dart",
    ]) {
      final source = File(path).readAsStringSync();
      expect(source, isNot(contains("UniversalAbis")), reason: path);
      expect(source, isNot(contains("universalAbisIncomplete")), reason: path);
      expect(source, contains("splitAbiInvalid"), reason: path);
      expect(source, contains("abiSplitsMissing"), reason: path);
    }
  });
}
