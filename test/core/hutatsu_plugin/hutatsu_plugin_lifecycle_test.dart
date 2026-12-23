import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-lifecycle-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

List<int> entryBytes(String id, {bool nsfw = false}) {
  return utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': id,
      'version': '1.0.0',
      'kind': 'extension',
      'runtime': 'declarative',
      'hooks': ['catalogProvide', 'networkFetch'],
    }),
  );
}

HutatsuPluginManifest manifest(
  String id, {
  bool nsfw = false,
  String version = '1.0.0',
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Ekstensi $id',
    version: version,
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://plugins.example.com/$id/entry.json',
    artifactUrl: 'https://cdn.example.com/$id.zip',
    sha256: artifactHash,
    entrySha256: artifactHash,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: const {
      HutatsuPluginCapability.networkFetch,
    },
  );
}

void installAndEnable(
  HutatsuManagedInstallManager manager,
  String id, {
  bool nsfw = false,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  String profile = 'profil-a',
  bool adult = false,
}) {
  final plugin = manifest(id, nsfw: nsfw);
  final entry = entryBytes(id);
  final pin = hutatsuPluginSha256Hex(entry);
  final result = manager.install(
    context(adultToggle18: adult),
    HutatsuPluginInstallRequest(
      manifest: plugin,
      source: source,
      artifactBytes: artifactBytes,
      entryBytes: entry,
      entrySha256Pin: pin,
      consentBinding:
          HutatsuPluginConsentBinding.fromManifest(plugin),
      approvedEntrySha256: pin,
      sideloadWarningAcknowledged:
          source == HutatsuPluginSource.manualSideload,
      sideloadExplicitConsent:
          source == HutatsuPluginSource.manualSideload,
      sideloadExpectedSha256:
          source == HutatsuPluginSource.manualSideload
          ? artifactHash
          : null,
      approvedSensitiveCapabilities:
          plugin.sensitiveCapabilities.toSet(),
      consentProfileKey: profile,
    ),
  );
  expect(result.isInstalled, isTrue, reason: '${result.decision}');
  final enabled = manager.enable(
    context(adultToggle18: adult),
    id,
    profile,
  );
  expect(enabled.isEnabled, isTrue, reason: '${enabled.decision}');
}

void main() {
  group('ekstensi terkelola 2.3 lifecycle', () {
    test('data terisolasi per ekstensi dan per profil', () {
      final manager = HutatsuManagedInstallManager();
      final store = HutatsuPluginDataStore();
      installAndEnable(manager, 'satu.ekstensi');
      installAndEnable(manager, 'dua.ekstensi');
      installAndEnable(
        manager,
        'satu.ekstensi',
        profile: 'profil-b',
      );
      expect(
        store
            .write(
              manager,
              context(),
              'satu.ekstensi',
              'profil-a',
              'posisi',
              'bab-3',
            )
            .isOk,
        isTrue,
      );
      // Ekstensi lain dan profil lain tidak melihat data.
      expect(
        store
            .read(
              manager,
              context(),
              'dua.ekstensi',
              'profil-a',
              'posisi',
            )
            .value,
        isNull,
      );
      expect(
        store
            .read(
              manager,
              context(),
              'satu.ekstensi',
              'profil-b',
              'posisi',
            )
            .value,
        isNull,
      );
      expect(
        store
            .read(
              manager,
              context(),
              'satu.ekstensi',
              'profil-a',
              'posisi',
            )
            .value,
        'bab-3',
      );
      expect(
        hutatsuPluginDataNamespaceKey('a.b', 'c'),
        isNot(hutatsuPluginDataNamespaceKey('a', 'b.c')),
      );
    });

    test('data fail-closed: nonaktif, incognito, '
        'identitas, kunci kredensial; kids boleh', () {
      final manager = HutatsuManagedInstallManager();
      final store = HutatsuPluginDataStore();
      installAndEnable(manager, 'satu.ekstensi');
      manager.disable('satu.ekstensi', 'profil-a');
      expect(
        store
            .write(
              manager,
              context(),
              'satu.ekstensi',
              'profil-a',
              'k',
              'v',
            )
            .decision,
        HutatsuPluginDataDecision.notEnabled,
      );
      manager.enable(context(), 'satu.ekstensi', 'profil-a');
      expect(
        store
            .write(
              manager,
              context(isKids: true),
              'satu.ekstensi',
              'profil-a',
              'k',
              'v',
            )
            .isOk,
        isTrue,
      );
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        expect(
          store
              .write(
                manager,
                ctx,
                'satu.ekstensi',
                'profil-a',
                'k',
                'v',
              )
              .isOk,
          isFalse,
        );
        expect(
          store
              .read(manager, ctx, 'satu.ekstensi', 'profil-a', 'k')
              .isOk,
          isFalse,
        );
      }
      for (final key in ['token', 'apiKey', '../escape', 'a/b']) {
        expect(
          store
              .write(
                manager,
                context(),
                'satu.ekstensi',
                'profil-a',
                key,
                'v',
              )
              .decision,
          HutatsuPluginDataDecision.invalidKey,
          reason: key,
        );
      }
      expect(
        store
            .write(
              manager,
              context(),
              'tidak.ada',
              'profil-a',
              'k',
              'v',
            )
            .decision,
        HutatsuPluginDataDecision.notInstalled,
      );
    });

    test('uninstall bersih menghapus record + data semua '
        'profil, tetangga utuh', () {
      final manager = HutatsuManagedInstallManager();
      final store = HutatsuPluginDataStore();
      installAndEnable(manager, 'satu.ekstensi');
      installAndEnable(
        manager,
        'satu.ekstensi',
        profile: 'profil-b',
      );
      installAndEnable(manager, 'dua.ekstensi');
      store.write(
        manager,
        context(),
        'satu.ekstensi',
        'profil-a',
        'k',
        'a',
      );
      store.write(
        manager,
        context(),
        'satu.ekstensi',
        'profil-b',
        'k',
        'b',
      );
      store.write(
        manager,
        context(),
        'dua.ekstensi',
        'profil-a',
        'k',
        'tetangga',
      );
      final result = hutatsuPluginUninstallClean(
        manager,
        store,
        context(),
        'satu.ekstensi',
      );
      expect(result.isClean, isTrue);
      expect(result.purgedNamespaces, 2);
      expect(manager.recordFor('satu.ekstensi'), isNull);
      expect(store.hasDataFor('satu.ekstensi'), isFalse);
      expect(
        store
            .read(
              manager,
              context(),
              'dua.ekstensi',
              'profil-a',
              'k',
            )
            .value,
        'tetangga',
      );
      // Pasang ulang tidak menghidupkan data lama.
      installAndEnable(manager, 'satu.ekstensi');
      expect(
        store
            .read(
              manager,
              context(),
              'satu.ekstensi',
              'profil-a',
              'k',
            )
            .value,
        isNull,
      );
    });

    test('uninstall NSFW identitas tidak menghapus, '
        'Kids menghapus bersih', () {
      final manager = HutatsuManagedInstallManager();
      final store = HutatsuPluginDataStore();
      installAndEnable(manager, 'dewasa.ekstensi', nsfw: true,
          adult: true);
      store.write(
        manager,
        context(adultToggle18: true),
        'dewasa.ekstensi',
        'profil-a',
        'k',
        'v',
      );
      expect(
        hutatsuPluginUninstallClean(
          manager,
          store,
          context(identityLoaded: false),
          'dewasa.ekstensi',
        ).decision,
        HutatsuPluginCleanUninstallDecision.identityNotLoaded,
      );
      expect(manager.recordFor('dewasa.ekstensi'), isNotNull);
      expect(store.hasDataFor('dewasa.ekstensi'), isTrue);
      expect(
        hutatsuPluginUninstallClean(
          manager,
          store,
          context(isKids: true),
          'dewasa.ekstensi',
        ).decision,
        HutatsuPluginCleanUninstallDecision.uninstalledClean,
      );
      expect(manager.recordFor('dewasa.ekstensi'), isNull);
      expect(store.hasDataFor('dewasa.ekstensi'), isFalse);
    });

    test('purge yatim hanya identitas non-incognito',
        () {
      final manager = HutatsuManagedInstallManager();
      final store = HutatsuPluginDataStore();
      installAndEnable(manager, 'satu.ekstensi');
      store.write(
        manager,
        context(),
        'satu.ekstensi',
        'profil-a',
        'k',
        'v',
      );
      // Record hilang lewat jalur lama = data yatim.
      manager.uninstall(context(), 'satu.ekstensi');
      expect(store.hasDataFor('satu.ekstensi'), isTrue);
      expect(
        store.purgeOrphans(manager, context(isIncognito: true)),
        isNull,
      );
      expect(store.hasDataFor('satu.ekstensi'), isTrue);
      expect(store.purgeOrphans(manager, context()), 1);
      expect(store.hasDataFor('satu.ekstensi'), isFalse);
    });

    test('state data round-trip ketat, dokumen rusak null',
        () {
      final manager = HutatsuManagedInstallManager();
      final store = HutatsuPluginDataStore();
      installAndEnable(manager, 'satu.ekstensi');
      store.write(
        manager,
        context(),
        'satu.ekstensi',
        'profil-a',
        'k',
        'v',
      );
      final encoded = store.encodeState()!;
      final decoded = HutatsuPluginDataStore.decodeState(encoded)!;
      expect(
        decoded
            .read(
              manager,
              context(),
              'satu.ekstensi',
              'profil-a',
              'k',
            )
            .value,
        'v',
      );
      expect(
        HutatsuPluginDataStore.decodeState(
          encoded.replaceFirst('"name":"k"', '"name":"token"'),
        ),
        isNull,
      );
      expect(
        HutatsuPluginDataStore.decodeState(
          '{"schemaVersion":1,"schemaVersion":1,'
          '"namespaces":[]}',
        ),
        isNull,
      );
      expect(
        HutatsuPluginDataStore.decodeState(
          jsonEncode({
            'schemaVersion': 1,
            'namespaces': [
              {
                'pluginId': 'satu.ekstensi',
                'profile': 'profil-a',
                'entries': [
                  {'name': 'k', 'value': 'v'},
                  {'name': 'k', 'value': 'w'},
                ],
              },
            ],
          }),
        ),
        isNull,
      );
    });

    test('ekspor tanpa byte/profil, NSFW ikut toggle, '
        'komunitas belum terverifikasi', () {
      final manager = HutatsuManagedInstallManager();
      installAndEnable(manager, 'resmi.ekstensi');
      installAndEnable(
        manager,
        'komunitas.ekstensi',
        source: HutatsuPluginSource.communityVerified,
      );
      installAndEnable(manager, 'dewasa.ekstensi', nsfw: true,
          adult: true);
      final exported = hutatsuPluginExportList(manager, context());
      expect(exported.isExported, isTrue);
      expect(exported.entryCount, 2);
      expect(exported.excludedNsfwCount, 1);
      expect(exported.document, isNot(contains('profil-a')));
      expect(exported.document, isNot(contains('Base64')));
      expect(exported.document, isNot(contains('dewasa')));
      final doc =
          jsonDecode(exported.document!) as Map<String, dynamic>;
      final entries = doc['entries'] as List;
      final community = entries.firstWhere(
        (e) => (e['manifest'] as Map)['id'] == 'komunitas.ekstensi',
      );
      expect(community['unverified'], isTrue);
      final official = entries.firstWhere(
        (e) => (e['manifest'] as Map)['id'] == 'resmi.ekstensi',
      );
      expect(official['unverified'], isFalse);
      final adult = hutatsuPluginExportList(
        manager,
        context(adultToggle18: true),
      );
      expect(adult.entryCount, 3);
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        expect(
          hutatsuPluginExportList(manager, ctx).isExported,
          isFalse,
        );
      }
    });

    test('impor hanya rencana: tidak memasang apa pun, '
        'klasifikasi sumber benar', () {
      final source = HutatsuManagedInstallManager();
      installAndEnable(source, 'resmi.ekstensi');
      installAndEnable(
        source,
        'komunitas.ekstensi',
        source: HutatsuPluginSource.communityVerified,
      );
      installAndEnable(
        source,
        'sideload.ekstensi',
        source: HutatsuPluginSource.manualSideload,
      );
      final document =
          hutatsuPluginExportList(source, context()).document!;
      final target = HutatsuManagedInstallManager();
      final imported = hutatsuPluginImportList(
        target,
        context(),
        document,
      );
      expect(imported.isPlanned, isTrue);
      expect(target.records, isEmpty);
      final byId = {
        for (final e in imported.entries) e.manifest.id: e,
      };
      expect(
        byId['resmi.ekstensi']!.decision,
        HutatsuPluginListImportEntryDecision
            .requiresOfficialInstall,
      );
      expect(
        byId['komunitas.ekstensi']!.decision,
        HutatsuPluginListImportEntryDecision
            .requiresManualInstallUnverified,
      );
      expect(byId['komunitas.ekstensi']!.unverified, isTrue);
      expect(
        byId['sideload.ekstensi']!.decision,
        HutatsuPluginListImportEntryDecision.requiresSideloadFlow,
      );
      // Impor ke manager asal: sama persis.
      final again = hutatsuPluginImportList(
        source,
        context(),
        document,
      );
      expect(
        again.entries.every(
          (e) =>
              e.decision ==
              HutatsuPluginListImportEntryDecision
                  .alreadyInstalledSame,
        ),
        isTrue,
      );
    });

    test('impor menolak label palsu, id ganda, kredensial, '
        'NSFW tanpa toggle terblokir', () {
      final source = HutatsuManagedInstallManager();
      installAndEnable(
        source,
        'komunitas.ekstensi',
        source: HutatsuPluginSource.communityVerified,
      );
      installAndEnable(source, 'dewasa.ekstensi', nsfw: true,
          adult: true);
      final document = hutatsuPluginExportList(
        source,
        context(adultToggle18: true),
      ).document!;
      final target = HutatsuManagedInstallManager();
      // Komunitas mengaku terverifikasi = dokumen invalid.
      expect(
        hutatsuPluginImportList(
          target,
          context(adultToggle18: true),
          document.replaceFirst(
            '"unverified":true',
            '"unverified":false',
          ),
        ).decision,
        HutatsuPluginListImportDecision.documentInvalid,
      );
      // NSFW tanpa toggle: terblokir, bukan terpasang.
      final blocked = hutatsuPluginImportList(
        target,
        context(),
        document,
      );
      expect(blocked.isPlanned, isTrue);
      expect(
        blocked.entries
            .firstWhere((e) => e.manifest.id == 'dewasa.ekstensi')
            .decision,
        HutatsuPluginListImportEntryDecision.blockedNsfw,
      );
      expect(target.records, isEmpty);
      final doc =
          jsonDecode(document) as Map<String, dynamic>;
      final entries = doc['entries'] as List;
      doc['entries'] = [entries.first, entries.first];
      expect(
        hutatsuPluginImportList(
          target,
          context(adultToggle18: true),
          jsonEncode(doc),
        ).decision,
        HutatsuPluginListImportDecision.documentInvalid,
      );
      expect(
        hutatsuPluginImportList(
          target,
          context(),
          document.replaceFirst(
            '"kind":"hutatsu-extension-list"',
            '"kind":"hutatsu-extension-list","token":"x"',
          ),
        ).decision,
        HutatsuPluginListImportDecision.documentInvalid,
      );
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        expect(
          hutatsuPluginImportList(target, ctx, document)
              .isPlanned,
          isFalse,
        );
      }
    });
  });
}
