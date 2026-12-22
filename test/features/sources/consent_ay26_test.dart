import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

HutatsuPluginManifest _manifest({bool nsfw = false}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.komunitas',
    name: 'Contoh Komunitas',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: hutatsuPluginSha256Hex(utf8.encode('artefak')),
    entrySha256: hutatsuPluginSha256Hex(utf8.encode('entry')),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext _context({
  bool isKids = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: true,
    isKids: isKids,
    isIncognito: false,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
  );
}

void main() {
  group('AY26 consent sensitif', () {
    test(
      'gate umur dicabut: NSFW tanpa toggle dan profil '
      'Kids lama tidak memblokir presentasi consent',
      () {
        final presentation =
            HutatsuSensitiveConsentPresentation.evaluate(
          manifest: _manifest(nsfw: true),
          provenance:
              HutatsuExtensionProvenance.official,
          quarantineUntilWallClockMs: null,
          context: _context(isKids: true),
          profileKey: 'owner-a:default',
          nowWallClockMs: 1000000,
        );
        expect(presentation.isBlocked, isFalse);
        expect(presentation.visibleName, 'Contoh Komunitas');
        expect(
          presentation.sensitivePermissions,
          hasLength(1),
        );
      },
    );

    test(
      'teks izin memuat tujuan, retensi, dan kuota '
      'nyata policy runtime',
      () {
        final info = HutatsuSensitivePermissionInfo(
          HutatsuPluginCapability.networkFetch,
        );
        expect(info.purposeId, contains('jaringan'));
        expect(info.retentionId, contains('profil'));
        expect(info.retentionId, contains('cabut'));
        // Kuota nyata HutatsuRuntimeQuotaPolicy bawaan:
        // 60 panggilan/60 detik, 8 MiB, 30 detik, 4 konkuren.
        expect(info.quotaId, contains('60'));
        expect(info.quotaId, contains('8 MiB'));
        expect(info.quotaId, contains('30 detik'));
        expect(info.quotaId, contains('4'));
      },
    );

    test(
      'record persisten: consent per profil, profil '
      'lain tidak mewarisi',
      () {
        final manifest = _manifest();
        final record = HutatsuPluginInstalledRecord(
          manifest: manifest,
          manifestSha256:
              hutatsuPluginManifestPin(manifest),
          entrySha256: manifest.entrySha256,
          provenance: HutatsuPluginProvenance.community,
          indexUrl: 'https://index.example.com/index.json',
          approvedCapabilities: const {
            HutatsuPluginCapability.networkFetch,
          },
          consentByProfile: const {
            'owner-a:default': {
              HutatsuPluginCapability.networkFetch,
            },
          },
          enabledProfileIds: const {},
          installedAt: DateTime.utc(2026, 12, 22),
          updatedAt: DateTime.utc(2026, 12, 22),
          sideloadWarningAcknowledged: false,
        );
        expect(
          record.consentCoversProfile('owner-a:default'),
          isTrue,
        );
        expect(
          record.consentCoversProfile('owner-a:lain'),
          isFalse,
        );
        final roundTrip =
            HutatsuPluginInstalledRecord.fromJson(
          jsonDecode(jsonEncode(record.toJson()))
              as Map<String, dynamic>,
        );
        expect(roundTrip, isNotNull);
        expect(
          roundTrip!.consentCoversProfile(
            'owner-a:default',
          ),
          isTrue,
        );
        expect(
          roundTrip.consentCoversProfile('owner-a:lain'),
          isFalse,
        );
      },
    );

    test(
      'confirmation hub membawa grant profil+izin; '
      'plan wiring menerima consent confirmation, '
      'menolak tanpa profil',
      () {
        final manifest = _manifest();
        final candidate = HutatsuPluginCatalogCandidate(
          manifest: manifest,
          source: HutatsuPluginSource.communityVerified,
          entrySha256Pin: manifest.entrySha256,
        );
        final wiring = HutatsuPluginInstallWiring(
          manager: HutatsuManagedInstallManager(),
        );
        final withGrant = HutatsuPluginInstallConfirmation
            .fromDisplayedCandidate(
          candidate,
          unverifiedAcknowledged: true,
          approvedSensitiveCapabilities: const {
            HutatsuPluginCapability.networkFetch,
          },
          consentProfileKey: 'owner-a:default',
        );
        expect(
          wiring.plan(
            _context(),
            candidate,
            confirmation: withGrant,
          ),
          HutatsuPluginInstallPlanDecision
              .readyCommunityManual,
        );
        final noProfile = HutatsuPluginInstallConfirmation
            .fromDisplayedCandidate(
          candidate,
          unverifiedAcknowledged: true,
          approvedSensitiveCapabilities: const {
            HutatsuPluginCapability.networkFetch,
          },
        );
        expect(
          wiring.plan(
            _context(),
            candidate,
            confirmation: noProfile,
          ),
          HutatsuPluginInstallPlanDecision
              .sensitiveCapabilityNotApproved,
        );
      },
    );
  });
}
