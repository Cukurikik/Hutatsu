import "dart:io";

import "package:flutter_test/flutter_test.dart";

/// Split-per-ABI APK gate (owner decision 2026-12-26): one APK per
/// ABI (armeabi-v7a, arm64-v8a, x86_64), each verified on its own.
/// There is no universal APK; this pin stops a careless edit from
/// silently going back to one fat artifact.
String read(String path) => File(path).readAsStringSync();

void main() {
  final ci = read(".github/workflows/ci.yml");
  final release = read(".github/workflows/release.yml");
  final nightly = read(".github/workflows/nightly.yml");
  const abis = <String>["armeabi-v7a", "arm64-v8a", "x86_64"];
  const targets = "--target-platform=android-arm,android-arm64,android-x64";

  test("ci builds + verifies + uploads split debug APKs per ABI", () {
    expect(ci, contains("flutter build apk --debug --split-per-abi $targets"));
    expect(ci, contains("tool/verify_split_apk.py --mode debug"));
    expect(ci, contains("--package com.hutatsu.app"));
    expect(ci, contains("aapt2"));
    for (final abi in abis) {
      expect(ci, contains("app-$abi-debug.apk"), reason: abi);
      expect(ci, contains("hutatsu-ci-debug-$abi-"), reason: abi);
    }
    expect(ci, contains("if-no-files-found: error"));
  });

  test("nightly builds + verifies split debug APKs per ABI", () {
    expect(
      nightly,
      contains("flutter build apk --debug --split-per-abi $targets"),
    );
    expect(nightly, contains("tool/verify_split_apk.py --mode debug"));
    expect(nightly, contains("--package com.hutatsu.app.nightly"));
    for (final abi in abis) {
      expect(nightly, contains("app-$abi-debug.apk"), reason: abi);
      expect(nightly, contains("hutatsu-nightly-$abi-"), reason: abi);
    }
  });

  test("release builds split APKs + AAB, verifies signer per ABI", () {
    expect(
      release,
      contains("flutter build apk --release --split-per-abi $targets"),
    );
    expect(release, contains("flutter build appbundle --release $targets"));
    expect(release, contains("tool/verify_split_apk.py --mode release"));
    expect(release, contains("tool/test_verify_split_apk.py"));
    expect(release, contains("aapt2"));
    expect(release, contains("apksigner"));
    expect(release, contains("--expected-cert-sha256"));
    expect(release, contains("--aab build/app/outputs/bundle/release/app-release.aab"));
    for (final abi in abis) {
      expect(release, contains("app-$abi-release.apk"), reason: abi);
    }
  });

  test("no universal artifact or verifier remains in workflows", () {
    for (final workflow in <String>[ci, release, nightly]) {
      expect(workflow, isNot(contains("app-debug.apk")));
      expect(workflow, isNot(contains("app-release.apk")));
      expect(workflow, isNot(contains("verify_universal_apk")));
    }
    expect(File("tool/verify_universal_apk.py").existsSync(), isFalse);
    expect(File("tool/test_verify_universal_apk.py").existsSync(), isFalse);
  });

  test("gradle has no abiFilters conflicting with splits", () {
    final gradle = read("android/app/build.gradle.kts");
    // --split-per-abi sets splits abi filters; AGP rejects ndk
    // abiFilters alongside them (CI build failure vc23927).
    expect(gradle, isNot(contains("abiFilters.addAll")));
    expect(gradle, contains('excludes += listOf("**/x86/**")'));
    expect(gradle.toLowerCase(), isNot(contains("universal")));
  });

  test("verifier tool contract: ABIs, split vc formula, fail-closed", () {
    final tool = read("tool/verify_split_apk.py");
    expect(tool, contains("ABI_VERSION_CODE"));
    expect(tool, contains('"armeabi-v7a": 1'));
    expect(tool, contains('"arm64-v8a": 2'));
    expect(tool, contains('"x86_64": 4'));
    expect(tool, contains("* 1000"));
    expect(tool, contains("CN=Android Debug"));
    expect(tool, contains("native-code"));
    expect(File("tool/test_verify_split_apk.py").existsSync(), isTrue);
  });
}
