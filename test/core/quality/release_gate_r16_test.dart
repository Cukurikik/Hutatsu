// R16 RELEASE-GATE guards for .github/workflows/release.yml.
//
// A release artifact must never be built from a SHA that has not just
// passed, in the same workflow run: tag-vs-pubspec validation,
// flutter analyze (info ratchet 0), the full test suite, and the SBOM
// freshness + licence/OSV audit. The draft attaches SBOM +
// SHA256SUMS.txt and takes its notes from CHANGELOG.md. The Paket 5
// owner gate (keystore + signing secrets supplied by the owner, never
// created here) stays exactly as release_signing_paket5_test pins it.
import "dart:io";

import "package:flutter_test/flutter_test.dart";

String read(String path) => File(path).readAsStringSync();

void main() {
  final workflow = read(".github/workflows/release.yml");
  // Split the two jobs so ordering assertions cannot pass on text that
  // only exists in the wrong job.
  final splitAt = workflow.indexOf("\n  release:\n");
  final verifyJob = splitAt < 0 ? "" : workflow.substring(0, splitAt);
  final releaseJob = splitAt < 0 ? "" : workflow.substring(splitAt);

  group("R16 release gate", () {
    test("release job needs the verify job, build lives in release", () {
      expect(splitAt, greaterThan(0), reason: "release job present");
      expect(verifyJob, contains("\n  verify:\n"));
      expect(releaseJob, contains("needs: verify"));
      // The build step must be behind the gate, never in verify.
      expect(verifyJob, isNot(contains("flutter build")));
      expect(releaseJob, contains("flutter build appbundle --release"));
      expect(releaseJob, contains("flutter build apk --release"));
      // Verify is read-only and never sees signing secrets.
      expect(verifyJob, contains("contents: read"));
      expect(verifyJob, isNot(contains("secrets.ANDROID_KEYSTORE")));
      expect(verifyJob, isNot(contains("contents: write")));
    });

    test("verify validates inputs.tag against pubspec before testing", () {
      expect(verifyJob, contains("Validate tag matches pubspec version"));
      expect(verifyJob, contains(r"RELEASE_TAG: ${{ inputs.tag }}"));
      expect(verifyJob, contains("pubspec.yaml"));
      expect(verifyJob, contains("does not match pubspec version"));
      // Tag validation runs before the expensive suite.
      expect(
        verifyJob.indexOf("Validate tag matches pubspec version"),
        lessThan(verifyJob.indexOf("run: flutter test")),
      );
      // The tag is never interpolated into a run script: the only
      // occurrences are the two env bindings and tag_name.
      final occurrences = r"${{ inputs.tag }}".allMatches(workflow).length;
      expect(occurrences, 3);
      expect(workflow, contains(r"tag_name: ${{ inputs.tag }}"));
    });

    test("verify runs analyze ratchet, full test, SBOM audit", () {
      expect(verifyJob, contains("flutter analyze --no-fatal-infos"));
      expect(verifyJob, contains('INFO_RATCHET_BASELINE: "0"'));
      expect(verifyJob, contains("run: flutter test --concurrency=2"));
      // QuickJS blob pinned by sha256, not by size alone.
      expect(
        verifyJob,
        contains(
          "38e8e9fd71bb040ef3bfb26b32b8866687be20492c1f03ed0c31578abeecf9da",
        ),
      );
      expect(verifyJob, contains("sha256sum -c -"));
      // Same SBOM checks as sbom.yml: tool tests, freshness, audit.
      expect(verifyJob, contains("python3 -m unittest tool.test_sbom"));
      expect(verifyJob, contains("git diff --exit-code -- tool/sbom/sbom.cdx.json"));
      expect(verifyJob, contains("tool/sbom/sbom.py audit"));
      // Order: analyze and test and audit all precede the release job.
      expect(
        verifyJob.indexOf("flutter analyze"),
        lessThan(verifyJob.indexOf("run: flutter test")),
      );
      expect(
        verifyJob.indexOf("run: flutter test"),
        lessThan(verifyJob.indexOf("sbom.py audit")),
      );
    });

    test("every pub get in release.yml enforces the lockfile", () {
      expect(workflow, isNot(contains("run: flutter pub get\n")));
      expect(
        "flutter pub get --enforce-lockfile".allMatches(workflow).length,
        greaterThanOrEqualTo(2),
      );
    });

    test("draft attaches SBOM + SHA256SUMS and CHANGELOG notes", () {
      expect(releaseJob, contains("sbom.py generate --out hutatsu-sbom.cdx.json"));
      expect(releaseJob, contains("SHA256SUMS.txt"));
      expect(releaseJob, contains("sha256sum"));
      // Notes from CHANGELOG, never auto-generated.
      expect(releaseJob, contains("Release notes from CHANGELOG"));
      expect(releaseJob, contains("body_path: release-notes.md"));
      expect(workflow, isNot(contains("generate_release_notes")));
      // A missing attachment fails the draft instead of shipping bare.
      expect(releaseJob, contains("fail_on_unmatched_files: true"));
      expect(releaseJob, contains("draft: true"));
      final filesAt = releaseJob.indexOf("files: |");
      expect(filesAt, greaterThan(0));
      final filesBlock = releaseJob.substring(filesAt);
      for (final f in [
        "app-release.aab",
        "app-armeabi-v7a-release.apk",
        "app-arm64-v8a-release.apk",
        "app-x86_64-release.apk",
        "hutatsu-sbom.cdx.json",
        "SHA256SUMS.txt",
      ]) {
        // No universal APK asset (split per ABI, owner 2026-12-26).
        expect(filesBlock, isNot(contains("app-release.apk")));
        expect(filesBlock, contains(f), reason: f);
      }
      // Checksums and notes are produced before the draft step.
      expect(
        releaseJob.indexOf("Generate SBOM + checksums"),
        lessThan(releaseJob.indexOf("Draft GitHub Release")),
      );
      expect(
        releaseJob.indexOf("Release notes from CHANGELOG"),
        lessThan(releaseJob.indexOf("Draft GitHub Release")),
      );
    });

    test("Paket 5 owner gate unchanged, no keystore is created", () {
      expect(releaseJob, contains("Check release secrets"));
      expect(releaseJob, contains('HUTATSU_REQUIRE_RELEASE_SIGNING: "1"'));
      expect(workflow, isNot(contains("-genkey")));
      expect(workflow, isNot(contains("keytool -genkeypair")));
      // Manual dispatch only; the gate adds no auto trigger.
      expect(workflow, contains("workflow_dispatch:"));
      expect(workflow, isNot(contains("\n  push:")));
      expect(workflow, isNot(contains("schedule:")));
      // A release is never cancelled mid-flight.
      expect(workflow, contains("cancel-in-progress: false"));
    });
  });
}
