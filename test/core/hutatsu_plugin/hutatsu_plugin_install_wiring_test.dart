import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-wiring-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);
final entryHash = hutatsuPluginSha256Hex(utf8.encode('entry-wiring-fixture'));

List<int> entryBytes({
  String version = '1.0.0',
  String runtime = 'declarative',
}) {
  return utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': 'contoh.ekstensi',
      'version': version,
      'kind': 'extension',
      'runtime': runtime,
      'hooks': const ['catalogProvide', 'networkFetch'],
    }),
  );
}

HutatsuPluginManifest manifest({
  String version = '1.0.0',
  bool nsfw = false,
  String name = 'Contoh Ekstensi',
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.ekstensi',
    name: name,
    version: version,
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://plugins.example.com/ext/entry.json',
    artifactUrl: 'https://cdn.example.com/ext.zip',
    sha256: artifactHash,
    entrySha256: entryHash,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.networkFetch,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuPluginCatalogCandidate candidate({
  HutatsuPluginManifest? plugin,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  List<int>? entry,
  String? pin,
}) {
  final pluginManifest = plugin ?? manifest();
  final entryData =
      entry ?? entryBytes(version: pluginManifest.version);
  return HutatsuPluginCatalogCandidate(
    manifest: pluginManifest,
    source: source,
    entrySha256Pin: pin ?? hutatsuPluginSha256Hex(entryData),
  );
}

HutatsuPluginInstallConfirmation confirmation(
  HutatsuPluginCatalogCandidate item, {
  bool unverifiedAcknowledged = false,
  bool sideloadWarningAcknowledged = false,
  bool sideloadExplicitConsent = false,
  String? sideloadExpectedSha256,
  bool withGrant = true,
}) {
  return HutatsuPluginInstallConfirmation.fromDisplayedCandidate(
    item,
    unverifiedAcknowledged: unverifiedAcknowledged,
    sideloadWarningAcknowledged: sideloadWarningAcknowledged,
    sideloadExplicitConsent: sideloadExplicitConsent,
    sideloadExpectedSha256: sideloadExpectedSha256,
    approvedSensitiveCapabilities: withGrant
        ? item.manifest.sensitiveCapabilities.toSet()
        : const {},
    consentProfileKey: withGrant ? 'akun:p1' : null,
  );
}

void main() {
  group('wiring install manager katalog/hub', () {
    test(
      'resmi otomatis: consent binding+pin, install mulai '
      'nonaktif semua profil, enable eksplisit per profil',
      () async {
        var fetches = 0;
        final manager = HutatsuManagedInstallManager();
        final wiring = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (item) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(),
            );
          },
        );
        final item = candidate();
        final presentation = wiring.presentation(context(), item);
        expect(presentation.visible, isTrue);
        expect(
          presentation.channel,
          HutatsuPluginInstallChannel.officialAutomatic,
        );
        expect(presentation.unverified, isFalse);
        expect(
          wiring.plan(
            context(),
            item,
            confirmation: confirmation(item),
          ),
          HutatsuPluginInstallPlanDecision.readyOfficialAutomatic,
        );

        final result = await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(item),
        );
        expect(fetches, 1);
        expect(result.isInstalled, isTrue);
        expect(result.startsDisabled, isTrue);
        expect(
          wiring.statusFor(context(), item.manifest.id, 'akun:p1'),
          HutatsuPluginInstallStatus.installedDisabled,
        );
        expect(
          wiring.statusFor(context(), item.manifest.id, null),
          HutatsuPluginInstallStatus.installedDisabled,
        );
        expect(
          wiring.enable(context(), item.manifest.id, 'akun:p1')
              .isEnabled,
          isTrue,
        );
        expect(
          wiring.statusFor(context(), item.manifest.id, 'akun:p1'),
          HutatsuPluginInstallStatus.enabled,
        );
        expect(
          wiring.statusFor(context(), item.manifest.id, 'akun:p2'),
          HutatsuPluginInstallStatus.installedDisabled,
        );
        expect(wiring.disable(item.manifest.id, 'akun:p1'), isTrue);
        expect(
          wiring.statusFor(context(), item.manifest.id, 'akun:p1'),
          HutatsuPluginInstallStatus.installedDisabled,
        );
      },
    );

    test(
      'komunitas manual belum terverifikasi: tanpa pengakuan '
      'eksplisit ditolak sebelum fetch, dengan pengakuan '
      'install nonaktif',
      () async {
        var fetches = 0;
        final manager = HutatsuManagedInstallManager();
        final wiring = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (item) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(),
            );
          },
        );
        final item = candidate(
          source: HutatsuPluginSource.communityVerified,
        );
        final presentation = wiring.presentation(context(), item);
        expect(presentation.unverified, isTrue);
        expect(
          presentation.requiresExplicitUnverifiedConfirmation,
          isTrue,
        );

        final rejected = await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(item),
        );
        expect(
          rejected.planDecision,
          HutatsuPluginInstallPlanDecision
              .unverifiedNotAcknowledged,
        );
        expect(fetches, 0);
        expect(manager.records, isEmpty);

        final accepted = await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(
            item,
            unverifiedAcknowledged: true,
          ),
        );
        expect(
          accepted.planDecision,
          HutatsuPluginInstallPlanDecision.readyCommunityManual,
        );
        expect(accepted.startsDisabled, isTrue);
        expect(fetches, 1);
      },
    );

    test(
      'sideload wajib peringatan+consent+hash sebelum fetch',
      () async {
        var fetches = 0;
        final manager = HutatsuManagedInstallManager();
        final wiring = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (item) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(),
            );
          },
        );
        final item = candidate(
          source: HutatsuPluginSource.manualSideload,
        );
        final rejected = await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(
            item,
            unverifiedAcknowledged: true,
          ),
        );
        expect(
          rejected.planDecision,
          HutatsuPluginInstallPlanDecision
              .sideloadConfirmationMissing,
        );
        expect(fetches, 0);

        final accepted = await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(
            item,
            unverifiedAcknowledged: true,
            sideloadWarningAcknowledged: true,
            sideloadExplicitConsent: true,
            sideloadExpectedSha256: artifactHash,
          ),
        );
        expect(accepted.startsDisabled, isTrue);
        expect(fetches, 1);
      },
    );

    test(
      'identitas/Kids/incognito/NSFW fail-closed sebelum '
      'fetch dan kandidat NSFW tersembunyi dari Kids',
      () async {
        var fetches = 0;
        final manager = HutatsuManagedInstallManager();
        final wiring = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (item) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(),
            );
          },
        );
        final item = candidate();
        final nsfwItem = candidate(plugin: manifest(nsfw: true));
        final cases = <(HutatsuPluginGateContext,
            HutatsuPluginCatalogCandidate,
            HutatsuPluginInstallPlanDecision)>[
          (
            context(identityLoaded: false),
            item,
            HutatsuPluginInstallPlanDecision.identityNotLoaded,
          ),
          (
            context(isKids: true),
            item,
            HutatsuPluginInstallPlanDecision.kidsProfile,
          ),
          (
            context(isIncognito: true),
            item,
            HutatsuPluginInstallPlanDecision.incognito,
          ),
          (
            context(),
            nsfwItem,
            HutatsuPluginInstallPlanDecision.nsfwNeedsAdultToggle,
          ),
        ];
        for (final (ctx, target, decision) in cases) {
          final result = await wiring.install(
            contextProvider: () => ctx,
            candidate: target,
            confirmation: confirmation(target),
          );
          expect(result.planDecision, decision);
          expect(
            wiring.presentation(ctx, target).visible,
            isFalse,
          );
        }
        expect(
          wiring
              .presentation(context(isKids: true), nsfwItem)
              .visible,
          isFalse,
        );
        expect(fetches, 0);
        expect(manager.records, isEmpty);

        final adult = await wiring.install(
          contextProvider: () => context(adultToggle18: true),
          candidate: nsfwItem,
          confirmation: confirmation(nsfwItem),
        );
        expect(adult.startsDisabled, isTrue);
        expect(fetches, 1);
      },
    );

    test(
      'binding/pin konfirmasi kandidat lain dan pin rusak '
      'ditolak sebelum fetch',
      () async {
        var fetches = 0;
        final wiring = HutatsuPluginInstallWiring(
          manager: HutatsuManagedInstallManager(),
          fetcher: (item) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(),
            );
          },
        );
        final item = candidate();
        final other = candidate(
          plugin: manifest(name: 'Nama Diganti'),
        );
        expect(
          wiring.plan(
            context(),
            item,
            confirmation: confirmation(other),
          ),
          HutatsuPluginInstallPlanDecision.consentBindingMismatch,
        );
        final wrongPin = HutatsuPluginInstallConfirmation(
          consentBinding:
              HutatsuPluginConsentBinding.fromManifest(item.manifest),
          approvedEntrySha256: artifactHash,
        );
        expect(
          wiring.plan(context(), item, confirmation: wrongPin),
          HutatsuPluginInstallPlanDecision.entryPinNotApproved,
        );
        expect(
          wiring.plan(context(), item),
          HutatsuPluginInstallPlanDecision.confirmationMissing,
        );
        final malformed = candidate(pin: 'bukan-hash');
        expect(
          wiring.plan(
            context(),
            malformed,
            confirmation: confirmation(malformed),
          ),
          HutatsuPluginInstallPlanDecision.entryPinMalformed,
        );
        final rejected = await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(other),
        );
        expect(rejected.isInstalled, isFalse);
        expect(fetches, 0);
      },
    );

    test(
      'konteks berubah selama fetch membatalkan sebelum '
      'manager mencatat',
      () async {
        final manager = HutatsuManagedInstallManager();
        var calls = 0;
        final wiring = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (item) async {
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(),
            );
          },
        );
        final item = candidate();
        final result = await wiring.install(
          contextProvider: () {
            calls++;
            return calls == 1
                ? context()
                : context(isIncognito: true);
          },
          candidate: item,
          confirmation: confirmation(item),
        );
        expect(
          result.planDecision,
          HutatsuPluginInstallPlanDecision.incognito,
        );
        expect(manager.records, isEmpty);
      },
    );

    test(
      'fetcher bawaan/gagal jujur: tidak ada record, '
      'tidak ada klaim terpasang',
      () async {
        final manager = HutatsuManagedInstallManager();
        final wiring = HutatsuPluginInstallWiring(manager: manager);
        final item = candidate();
        final result = await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(item),
        );
        expect(
          result.decision,
          HutatsuPluginInstallWiringDecision.fetchUnavailable,
        );
        expect(result.fetchError, isNotNull);
        expect(manager.records, isEmpty);

        final throwing = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (candidate) async {
            throw StateError('rahasia internal');
          },
        );
        final failed = await throwing.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(item),
        );
        expect(
          failed.decision,
          HutatsuPluginInstallWiringDecision.fetchUnavailable,
        );
        expect(failed.fetchError, isNot(contains('rahasia')));
        expect(manager.records, isEmpty);
      },
    );

    test(
      'sudah terpasang identik tanpa fetch ulang; versi beda '
      'dan republish ditolak tanpa fetch',
      () async {
        var fetches = 0;
        final manager = HutatsuManagedInstallManager();
        final wiring = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (item) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(
                version: item.manifest.version,
              ),
            );
          },
        );
        final item = candidate();
        await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(item),
        );
        expect(fetches, 1);

        final again = await wiring.install(
          contextProvider: context,
          candidate: item,
          confirmation: confirmation(item),
        );
        expect(
          again.decision,
          HutatsuPluginInstallWiringDecision.alreadyInstalled,
        );
        expect(again.startsDisabled, isFalse);
        expect(fetches, 1);

        final newer = candidate(plugin: manifest(version: '2.0.0'));
        final update = await wiring.install(
          contextProvider: context,
          candidate: newer,
          confirmation: confirmation(newer),
        );
        expect(
          update.planDecision,
          HutatsuPluginInstallPlanDecision
              .alreadyInstalledDifferentVersion,
        );
        expect(fetches, 1);

        final republish = candidate(pin: artifactHash);
        final rejected = await wiring.install(
          contextProvider: context,
          candidate: republish,
          confirmation: confirmation(republish),
        );
        expect(
          rejected.planDecision,
          HutatsuPluginInstallPlanDecision.republishRejected,
        );
        expect(fetches, 1);
        expect(manager.records, hasLength(1));
      },
    );

    test(
      'manifest URL blacklist/non-kanonik ditolak sebelum '
      'fetch dan tidak tampil',
      () async {
        var fetches = 0;
        final wiring = HutatsuPluginInstallWiring(
          manager: HutatsuManagedInstallManager(),
          fetcher: (item) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(),
            );
          },
        );
        final blacklisted = HutatsuPluginCatalogCandidate(
          manifest: HutatsuPluginManifest(
            schemaVersion: 1,
            id: 'contoh.ekstensi',
            name: 'Contoh Ekstensi',
            version: '1.0.0',
            kind: HutatsuPluginKind.extension,
            capabilities: const [
              HutatsuPluginCapability.catalogProvide,
            ],
            entryUrl: 'https://animeindo.cloud/ext/entry.json',
            artifactUrl: 'https://cdn.example.com/ext.zip',
            sha256: artifactHash,
            entrySha256: entryHash,
            nsfw: false,
            minAppVersion: '2.3.0',
          ),
          source: HutatsuPluginSource.officialIndex,
          entrySha256Pin: hutatsuPluginSha256Hex(entryBytes()),
        );
        expect(
          wiring.presentation(context(), blacklisted).visible,
          isFalse,
        );
        final result = await wiring.install(
          contextProvider: context,
          candidate: blacklisted,
          confirmation: confirmation(blacklisted),
        );
        expect(
          result.planDecision,
          HutatsuPluginInstallPlanDecision.manifestInvalid,
        );
        expect(fetches, 0);
      },
    );

    test(
      'gate manager tetap berlaku lewat wiring: kemampuan '
      'sensitif belum disetujui dan entry non-deklaratif '
      'ditolak, kode arbitrer tidak dijalankan',
      () async {
        final manager = HutatsuManagedInstallManager();
        final item = candidate();
        final wiring = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (candidate) async {
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes(),
            );
          },
        );
        final unapproved = await wiring.install(
          contextProvider: () => context(approved: const {}),
          candidate: item,
          confirmation: confirmation(item, withGrant: false),
        );
        expect(
          unapproved.decision,
          HutatsuPluginInstallWiringDecision.blocked,
        );
        expect(
          unapproved.planDecision,
          HutatsuPluginInstallPlanDecision
              .sensitiveCapabilityNotApproved,
        );
        expect(manager.records, isEmpty);

        final jsEntry = entryBytes(runtime: 'js');
        final jsItem = candidate(entry: jsEntry);
        final jsWiring = HutatsuPluginInstallWiring(
          manager: manager,
          fetcher: (candidate) async {
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: jsEntry,
            );
          },
        );
        final rejected = await jsWiring.install(
          contextProvider: context,
          candidate: jsItem,
          confirmation: confirmation(jsItem),
        );
        expect(
          rejected.installResult?.seamResult?.decision,
          HutatsuPluginSeamDecision.runtimeNotDeclarative,
        );
        expect(manager.records, isEmpty);
      },
    );
  });
}
