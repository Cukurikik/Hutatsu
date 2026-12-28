// Gerbang persiapan cutover platform: validator fail-closed tanpa
// secret + penjaga fakta repo/config yang diverifikasi ronde ini.
// Snapshot hanya fakta kehadiran; nilai secret tidak pernah diuji
// karena tidak pernah boleh masuk modul.
import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/platform/platform_cutover_gate.dart";

String read(String path) => File(path).readAsStringSync();

PlatformCutoverSnapshot allReady({DateTime? indexGeneratedAt}) =>
    PlatformCutoverSnapshot(
      ownerKeystorePresent: true,
      releaseSigningSecretsPresent: true,
      releaseChannelDecided: true,
      customDomainReady: true,
      smtpReady: true,
      vercelEnvPresent: true,
      cloudflareEnvPresent: true,
      extKvNamespaceReady: true,
      extBillingAlertConfirmed: true,
      extIndexSigningKeyInCi: true,
      extOfficialManifestPresent: true,
      iosPlistAndApnsReady: true,
      appleTeamReady: true,
      indexGeneratedAt: indexGeneratedAt,
    );

void main() {
  final now = DateTime.utc(2026, 12, 19, 6);

  group("validator cutover fail-closed", () {
    test("snapshot kosong jujur: semua gerbang owner memblokir", () {
      final verdict = evaluatePlatformCutover(
        const PlatformCutoverSnapshot(),
        now: now,
      );
      expect(verdict.mayStartCutover, isFalse);
      expect(
        verdict.blockers,
        containsAll(<PlatformCutoverBlocker>[
          PlatformCutoverBlocker.ownerKeystoreMissing,
          PlatformCutoverBlocker.customDomainMissing,
          PlatformCutoverBlocker.smtpMissing,
          PlatformCutoverBlocker.extKvPlaceholder,
          PlatformCutoverBlocker.extBillingAlertUnconfirmed,
          PlatformCutoverBlocker.iosPlistApnsMissing,
        ]),
      );
      // Keadaan hari ini bukan kesalahan auth: login Supabase dan
      // Firebase bukan auth, jadi dua pemblokir itu tidak muncul.
      expect(
        verdict.blockers,
        isNot(contains(PlatformCutoverBlocker.firebaseAuthInstalled)),
      );
      expect(
        verdict.blockers,
        isNot(contains(PlatformCutoverBlocker.supabaseNotLoginAuthority)),
      );
    });

    test("semua gerbang siap + index segar boleh mulai", () {
      final verdict = evaluatePlatformCutover(
        allReady(indexGeneratedAt: DateTime.utc(2026, 12, 18)),
        now: now,
      );
      expect(verdict.blockers, isEmpty);
      expect(verdict.mayStartCutover, isTrue);
    });

    test("Firebase Auth terpasang menolak keras walau sisanya siap", () {
      final verdict = evaluatePlatformCutover(
        PlatformCutoverSnapshot(
          firebaseAuthInstalled: true,
          ownerKeystorePresent: true,
          releaseSigningSecretsPresent: true,
          releaseChannelDecided: true,
          customDomainReady: true,
          smtpReady: true,
          vercelEnvPresent: true,
          cloudflareEnvPresent: true,
          extKvNamespaceReady: true,
          extBillingAlertConfirmed: true,
          extIndexSigningKeyInCi: true,
          extOfficialManifestPresent: true,
          iosPlistAndApnsReady: true,
          appleTeamReady: true,
        ),
        now: now,
      );
      expect(verdict.mayStartCutover, isFalse);
      expect(
        verdict.blockers.first,
        PlatformCutoverBlocker.firebaseAuthInstalled,
      );
    });

    test("override Supabase tak berpasangan memblokir dua arah", () {
      for (final s in const [
        PlatformCutoverSnapshot(supabaseOverrideUrlPresent: true),
        PlatformCutoverSnapshot(supabaseOverrideKeyPresent: true),
      ]) {
        expect(
          evaluatePlatformCutover(s, now: now).blockers,
          contains(PlatformCutoverBlocker.supabaseOverrideUnpaired),
        );
      }
    });

    test("index v2: tenggat basi 30 hari, republish lead 7 hari", () {
      final generated = DateTime.utc(2026, 12, 18);
      expect(indexStaleDeadline(generated), DateTime.utc(2027, 1, 17));
      expect(indexRepublishDue(null, now: now), isTrue);
      expect(indexRepublishDue(generated, now: now), isFalse);
      expect(
        indexRepublishDue(generated, now: DateTime.utc(2027, 1, 10)),
        isTrue,
      );
      final stale = evaluatePlatformCutover(
        allReady(indexGeneratedAt: generated),
        now: DateTime.utc(2027, 1, 17),
      );
      expect(stale.blockers, [PlatformCutoverBlocker.indexStale]);
      final dueSoon = evaluatePlatformCutover(
        allReady(indexGeneratedAt: generated),
        now: DateTime.utc(2027, 1, 11),
      );
      expect(dueSoon.blockers, [PlatformCutoverBlocker.indexRepublishDueSoon]);
    });

    test("flip autoconfirm hanya langkah terakhir", () {
      expect(
        mayFlipMailerAutoconfirmOff(const PlatformCutoverSnapshot()),
        isFalse,
      );
      expect(mayFlipMailerAutoconfirmOff(allReady()), isTrue);
      expect(
        mayFlipMailerAutoconfirmOff(
          const PlatformCutoverSnapshot(
            customDomainReady: true,
            smtpReady: true,
            vercelEnvPresent: true,
            mailerAutoconfirmStillOn: false,
          ),
        ),
        isFalse,
      );
    });

    test("Ekstensi Terkelola belum live selama rantai R2 belum beres", () {
      expect(
        extManagedMayBeCalledLive(const PlatformCutoverSnapshot(), now: now),
        isFalse,
      );
      expect(
        extManagedMayBeCalledLive(
          allReady(indexGeneratedAt: DateTime.utc(2026, 12, 18)),
          now: now,
        ),
        isTrue,
      );
      // Rantai R2 beres tetapi index belum pernah terbit / sudah
      // jatuh tempo republish: tetap belum boleh disebut live.
      expect(extManagedMayBeCalledLive(allReady(), now: now), isFalse);
    });
  });

  group("fakta repo/config cutover", () {
    test("login Supabase, Firebase bukan auth", () {
      final pubspec = read("pubspec.yaml");
      expect(pubspec, contains("supabase_flutter"));
      expect(pubspec, isNot(contains("firebase_auth")));
      final authBoot = read("lib/core/boot/auth_boot.dart");
      expect(
        authBoot,
        contains("SUPABASE_URL and SUPABASE_ANON_KEY must be provided"),
      );
    });

    test("material Firebase/signing di luar git", () {
      expect(read("android/.gitignore"), contains("app/google-services.json"));
      expect(
        read("ios/.gitignore"),
        contains("Runner/GoogleService-Info.plist"),
      );
      expect(read(".gitignore"), contains(".env"));
    });

    test("ext-packages jujur belum live: KV nyata + billing false", () {
      final wrangler = read("cloudflare/ext-packages/wrangler.toml");
      // KV namespace asli sudah terpasang (id publik, bukan secret):
      // placeholder lama wajib hilang. Selama billing alert belum
      // terkonfirmasi, Worker fail-closed dan runbook wajib menyebut
      // belum live; test ini memaksa fakta dan klaim bergerak bersama.
      expect(wrangler, isNot(contains("REPLACE_WITH_KV_NAMESPACE_ID")));
      expect(wrangler, contains('binding = "EXT_INDEX_KV"'));
      expect(
        RegExp(r'id = "[0-9a-f]{32}"').hasMatch(wrangler),
        isTrue,
        reason: "KV namespace id nyata (publik, bukan secret)",
      );
      expect(wrangler, contains('BILLING_ALERT_CONFIRMED = "false"'));
      final runbook = read("docs/PLATFORM-CUTOVER.md");
      expect(runbook, contains("belum live"));
      expect(runbook, isNot(contains("REPLACE_WITH_KV_NAMESPACE_ID")));
    });

    test("republish index ter-guard secret, nama saja", () {
      final workflow = read(".github/workflows/ext-index-republish.yml");
      for (final name in [
        "CLOUDFLARE_API_TOKEN",
        "CLOUDFLARE_ACCOUNT_ID",
        "EXT_INDEX_SIGNING_KEY_PEM",
      ]) {
        expect(workflow, contains("secrets.$name"), reason: name);
      }
      expect(workflow, contains("manifest.official.json"));
      // 28 Des 2026: cron dimatikan sampai secret server +
      // manifest resmi ada (run 52287709187); dispatch tetap.
      expect(workflow, contains('workflow_dispatch:'));
      expect(workflow, isNot(contains('- cron:')));
    });

    test("situs: auth no-store/no-referrer, release.json jujur null", () {
      final vercel = read("site/vercel.json");
      expect(vercel, contains("/reset-password/(.*)"));
      expect(vercel, contains("/confirm-email/(.*)"));
      expect(vercel, contains("no-store"));
      expect(vercel, contains("no-referrer"));
      final release =
          jsonDecode(read("site/release.json")) as Map<String, dynamic>;
      // Tanpa keystore owner tidak ada rilis stabil yang boleh
      // diklaim; checksum/fingerprint tetap null sampai signing
      // owner terbukti.
      expect(release["status"], "no-stable-release-published");
      expect(release["sha256"], isNull);
      expect(release["signing_fingerprint_sha256"], isNull);
    });

    test("runbook menyebut gerbang owner + rollback, tanpa secret", () {
      final runbook = read("docs/PLATFORM-CUTOVER.md");
      for (final needle in [
        "mailer_autoconfirm",
        "2027-01-17",
        "Rollback",
        "keystore",
        "SMTP",
        "APNs",
      ]) {
        expect(runbook, contains(needle), reason: needle);
      }
    });
  });
}
