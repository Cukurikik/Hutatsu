import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// B5 guard: split APK per ABI contract + Paket 5 fail-closed signing.
/// Reads build files only; artifact proof lives in
/// tool/verify_split_apk.py (+ its synthetic tests).
void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  final workflow = File('.github/workflows/release.yml').readAsStringSync();

  test('abiFilters carry exactly the three runnable release ABIs', () {
    expect(
      gradle,
      contains(
        'abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a", "x86_64"))',
      ),
    );
  });

  test('only 32-bit x86 jniLibs are excluded, never x86_64', () {
    expect(gradle, contains('excludes += listOf("**/x86/**")'));
    expect(gradle, isNot(contains('"**/x86_64/**"')));
  });

  test('libtorrent x86_64 declared, x86 not declared', () {
    expect(gradle, contains('libtorrent4j-android-x86_64'));
    expect(gradle, isNot(contains('libtorrent4j-android-x86:')));
  });

  test('release signing fails closed when required', () {
    expect(gradle, contains('HUTATSU_REQUIRE_RELEASE_SIGNING'));
    expect(workflow, contains('HUTATSU_REQUIRE_RELEASE_SIGNING: "1"'));
  });

  test('workflow builds split APKs per ABI and verifies each', () {
    expect(workflow, contains('--target-platform=android-arm,android-arm64,android-x64'));
    expect(workflow, contains('flutter build apk --release --split-per-abi'));
    expect(workflow, contains('tool/verify_split_apk.py --mode release'));
    expect(workflow, isNot(contains('verify_universal_apk')));
    expect(workflow, isNot(contains('app-release.apk')));
  });

  test('R8 stays off with documented plugin-DEX reason', () {
    expect(gradle, contains('isMinifyEnabled = false'));
    expect(File('tool/PAKET5-CLOSING-PREP.md').existsSync(), isTrue);
  });

  test('verifier tool exists and rejects debug certs fail-closed', () {
    final tool = File('tool/verify_split_apk.py').readAsStringSync();
    expect(tool, contains('CN=Android Debug'));
    expect(tool, contains('REQUIRED_ABIS'));
    expect(tool, contains('ABI_VERSION_CODE'));
  });
}
