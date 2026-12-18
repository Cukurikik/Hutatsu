// Paket 5 release-signing preparation guards.
//
// The owner keystore does not exist in this repo and must never be
// invented here. What CAN be locked down without it: Gradle fails closed
// when a release build is demanded without key.properties, a present but
// incomplete key.properties fails naming keys (never values), and the
// release workflow writes secrets 0600 with properties escaping, proves
// the alias exists before building, and proves the APK signer is the
// owner key (not the shared debug key) after building.
import "dart:io";

import "package:flutter_test/flutter_test.dart";

String read(String path) => File(path).readAsStringSync();

void main() {
  group("Paket 5 release signing preparation", () {
    test("gradle fails closed when release signing is required", () {
      final gradle = read("android/app/build.gradle.kts");
      expect(gradle, contains("HUTATSU_REQUIRE_RELEASE_SIGNING"));
      expect(gradle, contains("requireReleaseSigning"));
      expect(
        gradle,
        contains("refusing to build a release artifact with debug"),
      );
      // Debug fallback without the flag must stay loud, never silent.
      expect(gradle, contains("NOT distributable releases"));
    });

    test("incomplete key.properties fails naming keys, never values", () {
      final gradle = read("android/app/build.gradle.kts");
      for (final key in ["storePassword", "keyPassword", "keyAlias", "storeFile"]) {
        expect(gradle, contains('"$key"'), reason: key);
      }
      expect(gradle, contains("missing or blank"));
      expect(gradle, contains("example placeholders"));
      expect(gradle, contains("storeFile does not exist"));
      expect(gradle, contains("values are never printed"));
      // The validated file object is what the signing configs consume.
      expect(gradle, contains("storeFile = releaseStoreFile"));
    });

    test("keystore material stays out of git", () {
      final ignore = read("android/.gitignore");
      expect(ignore, contains("key.properties"));
      expect(ignore, contains("**/*.keystore"));
      expect(ignore, contains("**/*.jks"));
      final example = read("android/key.properties.example");
      expect(example, contains("YOUR_STORE_PASSWORD"));
      expect(example, contains("never commit"));
    });

    test("release workflow demands signing and writes secrets safely", () {
      final workflow = read(".github/workflows/release.yml");
      expect(workflow, contains('HUTATSU_REQUIRE_RELEASE_SIGNING: "1"'));
      // Strict base64, 0600 files, properties escaping via Python.
      expect(workflow, contains("validate=True"));
      expect(workflow, contains("0o600"));
      // Alias proven before the build; password only via environment.
      expect(workflow, contains("-storepass:env ANDROID_KEYSTORE_PASSWORD"));
      // No secret value is ever interpolated into a run script.
      expect(workflow, isNot(contains(r"${{ secrets.ANDROID_KEYSTORE_PASSWORD }} |")));
      expect(workflow, isNot(contains("echo \$ANDROID_KEYSTORE")));
    });

    test("release workflow proves signer is owner key, not debug", () {
      final workflow = read(".github/workflows/release.yml");
      expect(workflow, contains("apksigner"));
      expect(workflow, contains("--print-certs"));
      expect(workflow, contains("does not match the owner keystore"));
      expect(workflow, contains("CN=Android Debug"));
    });
  });
}
