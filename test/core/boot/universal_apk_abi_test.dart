// Guards the split-per-ABI APK contract (owner decision 2026-12-26:
// one APK per ABI, each verified alone, no universal APK) so a
// careless edit cannot silently drop x86_64 again (packaging used to
// exclude x86 AND x86_64), go back to one fat artifact, or ship an
// incomplete 32-bit x86 lib folder.
//
// Flutter 3.44.7 release targets are exactly android-arm,
// android-arm64 and android-x64; there is no android-x86 release
// engine/AOT. So armeabi-v7a, arm64-v8a and x86_64 each ship as
// their own split APK, and x86 native extras (libmpv, keyframe
// thumbs) are stripped so an x86 device can never select an ABI
// folder without libflutter/libapp.
import "dart:io";

import "package:flutter_test/flutter_test.dart";

String read(String path) => File(path).readAsStringSync();

void main() {
  group("split APK per ABI contract", () {
    test("abiFilters carry every runnable Flutter release ABI, no x86", () {
      final gradle = read("android/app/build.gradle.kts");
      expect(
        gradle,
        contains(
          "abiFilters.addAll(listOf(\"armeabi-v7a\", \"arm64-v8a\", \"x86_64\"))",
        ),
      );
    });

    test("packaging strips only 32-bit x86, never x86_64", () {
      final gradle = read("android/app/build.gradle.kts");
      expect(gradle, contains("excludes += listOf(\"**/x86/**\")"));
      expect(gradle, isNot(contains("**/x86_64/**")));
    });

    test("libtorrent declares arm, arm64 and x86_64 artifacts", () {
      final gradle = read("android/app/build.gradle.kts");
      for (final abi in <String>["arm", "arm64", "x86_64"]) {
        expect(
          gradle,
          contains("org.libtorrent4j:libtorrent4j-android-$abi:2.1.0-31"),
          reason: abi,
        );
      }
      // The upstream x86 artifact must stay undeclared: no Flutter
      // release engine runs on 32-bit x86.
      expect(gradle, isNot(contains("libtorrent4j-android-x86:")));
    });

    test("keyframe thumbs ship for the three runnable ABIs", () {
      for (final abi in <String>["armeabi-v7a", "arm64-v8a", "x86_64"]) {
        final lib = File(
          "android/app/src/main/jniLibs/$abi/libkeyframe_thumbs.so",
        );
        expect(lib.existsSync(), isTrue, reason: abi);
        expect(lib.lengthSync(), greaterThan(0), reason: abi);
      }
    });

    test("release workflow builds split APKs per ABI + AAB", () {
      final workflow = read(".github/workflows/release.yml");
      const targets =
          "--target-platform=android-arm,android-arm64,android-x64";
      expect(workflow, contains("flutter build appbundle --release $targets"));
      expect(
        workflow,
        contains("flutter build apk --release --split-per-abi $targets"),
      );
      // Each split APK is verified alone by the tool (own ABI lib
      // folder only, badging, signer); no universal artifact remains.
      expect(workflow, contains("tool/verify_split_apk.py --mode release"));
      for (final abi in <String>["armeabi-v7a", "arm64-v8a", "x86_64"]) {
        expect(workflow, contains("app-$abi-release.apk"), reason: abi);
      }
      expect(workflow, isNot(contains("app-release.apk")));
      expect(workflow, isNot(contains("verify_universal_apk")));
    });
  });
}
