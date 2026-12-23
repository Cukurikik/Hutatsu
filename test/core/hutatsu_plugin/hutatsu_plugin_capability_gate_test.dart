import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-capability-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);
final entryPin =
    hutatsuPluginSha256Hex(utf8.encode('entry-capability-fixture'));
final otherPin =
    hutatsuPluginSha256Hex(utf8.encode('entry-lain-fixture'));

HutatsuPluginManifest manifest({
  String id = 'contoh.ekstensi',
  String name = 'Contoh Ekstensi',
  HutatsuPluginKind kind = HutatsuPluginKind.extension,
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.searchProvide,
    HutatsuPluginCapability.catalogProvide,
    HutatsuPluginCapability.networkFetch,
  ],
  String entryUrl = 'https://plugins.example.com/entry.json',
  String artifactUrl = 'https://cdn.example.com/plugin.zip',
  String? homepageUrl,
  String minAppVersion = '2.3.0',
  String? sha256,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: name,
    version: '1.2.3',
    kind: kind,
    capabilities: capabilities,
    entryUrl: entryUrl,
    artifactUrl: artifactUrl,
    sha256: sha256 ?? fixtureHash,
    entrySha256: entryPin,
    nsfw: nsfw,
    minAppVersion: minAppVersion,
    homepageUrl: homepageUrl,
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  String currentAppVersion = '2.3.7',
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.searchProvide,
    HutatsuPluginCapability.networkFetch,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: currentAppVersion,
    approvedCapabilities: approved,
  );
}

HutatsuPluginCapabilityGateRequest request(
  HutatsuPluginManifest plugin, {
  HutatsuPluginCapability hook =
      HutatsuPluginCapability.searchProvide,
  Set<HutatsuPluginCapability>? declaredEntryHooks,
  bool enabledForProfile = true,
  HutatsuPluginConsentBinding? consentBinding,
  bool useBinding = true,
  String? pin,
  String? actual,
  bool usePin = true,
  bool requireEntryPin = true,
  bool contentIsAdult = false,
  Set<HutatsuPluginCapability> companionHooks = const {
    HutatsuPluginCapability.networkFetch,
  },
  HutatsuPluginApprovalScope approvalScope =
      HutatsuPluginApprovalScope.perHook,
}) {
  return HutatsuPluginCapabilityGateRequest(
    manifest: plugin,
    hook: hook,
    declaredEntryHooks:
        declaredEntryHooks ?? plugin.capabilities.toSet(),
    enabledForProfile: enabledForProfile,
    consentBinding: useBinding
        ? consentBinding ??
            HutatsuPluginConsentBinding.fromManifest(plugin)
        : null,
    entrySha256Pin: usePin ? pin ?? entryPin : pin,
    entrySha256Actual: usePin ? actual ?? entryPin : actual,
    requireEntryPin: requireEntryPin,
    contentIsAdult: contentIsAdult,
    companionHooks: companionHooks,
    approvalScope: approvalScope,
  );
}

HutatsuPluginCapabilityGateDecision decide(
  HutatsuPluginGateContext ctx,
  HutatsuPluginCapabilityGateRequest req,
) =>
    hutatsuPluginCapabilityGate(ctx, req).decision;

void main() {
  group('capability gate per hook 3.2', () {
    test('keluarga hook per wilayah, subtitle ikut jenis',
        () {
      expect(
        hutatsuPluginHookFamily(
          HutatsuPluginCapability.searchProvide,
        ),
        HutatsuPluginHookFamily.extension,
      );
      expect(
        hutatsuPluginHookFamily(
          HutatsuPluginCapability.playbackProvide,
        ),
        HutatsuPluginHookFamily.player,
      );
      expect(
        hutatsuPluginHookFamily(
          HutatsuPluginCapability.ttsProvide,
        ),
        HutatsuPluginHookFamily.reader,
      );
      expect(
        hutatsuPluginHookFamily(
          HutatsuPluginCapability.metadataProvide,
        ),
        HutatsuPluginHookFamily.metadata,
      );
      expect(
        hutatsuPluginHookFamily(
          HutatsuPluginCapability.trackerSyncProvide,
        ),
        HutatsuPluginHookFamily.sync,
      );
      expect(
        hutatsuPluginHookFamily(
          HutatsuPluginCapability.subtitleProvide,
          kind: HutatsuPluginKind.reader,
        ),
        HutatsuPluginHookFamily.reader,
      );
      expect(
        hutatsuPluginHookFamily(
          HutatsuPluginCapability.networkFetch,
        ),
        HutatsuPluginHookFamily.general,
      );
    });

    test('hook pencarian + pendamping network lolos', () {
      final result = hutatsuPluginCapabilityGate(
        context(),
        request(manifest()),
      );
      expect(result.isAllowed, isTrue);
      expect(result.family, HutatsuPluginHookFamily.extension);
      expect(result.message, contains('boleh'));
    });

    test(
        'identitas/incognito paling dulu tanpa oracle '
        'manifest rusak, isKids lolos seam capability',
        () {
      final rusak = manifest(id: 'ID RUSAK!!');
      expect(
        decide(context(identityLoaded: false, isKids: true),
            request(rusak)),
        HutatsuPluginCapabilityGateDecision.identityNotLoaded,
      );
      // Siklus107: isKids tidak lagi ditahan seam ini,
      // manifest rusak tetap ditolak fail-closed.
      expect(
        decide(context(isKids: true), request(rusak)),
        HutatsuPluginCapabilityGateDecision.manifestInvalid,
      );
      expect(
        decide(context(isIncognito: true), request(rusak)),
        HutatsuPluginCapabilityGateDecision.incognito,
      );
    });

    test('belum diaktifkan per profil ditahan', () {
      expect(
        decide(
          context(),
          request(manifest(), enabledForProfile: false),
        ),
        HutatsuPluginCapabilityGateDecision
            .notEnabledForProfile,
      );
    });

    test('manifest rusak dan hash artefak rusak ditolak',
        () {
      final duplikat = manifest(
        capabilities: const [
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      final result = hutatsuPluginCapabilityGate(
        context(),
        request(duplikat),
      );
      expect(
        result.decision,
        HutatsuPluginCapabilityGateDecision.manifestInvalid,
      );
      expect(
        result.manifestReject,
        HutatsuPluginManifestReject.duplicateCapability,
      );
      expect(
        decide(context(), request(manifest(sha256: 'xyz'))),
        HutatsuPluginCapabilityGateDecision.manifestInvalid,
      );
    });

    test('versi aplikasi terlalu lama ditahan', () {
      expect(
        decide(
          context(currentAppVersion: '2.2.0'),
          request(manifest()),
        ),
        HutatsuPluginCapabilityGateDecision.appVersionTooOld,
      );
    });

    test('URL non-https/privat/blacklist/non-kanonik', () {
      expect(
        decide(
          context(),
          request(
            manifest(
              entryUrl: 'http://plugins.example.com/e.json',
            ),
          ),
        ),
        HutatsuPluginCapabilityGateDecision.nonHttpsUrl,
      );
      expect(
        decide(
          context(),
          request(
            manifest(entryUrl: 'https://127.0.0.1/e.json'),
          ),
        ),
        HutatsuPluginCapabilityGateDecision.privateHost,
      );
      expect(
        decide(
          context(),
          request(
            manifest(
              entryUrl: 'https://animeindo.cloud/e.json',
            ),
          ),
        ),
        HutatsuPluginCapabilityGateDecision.blacklistedHost,
      );
      expect(
        decide(
          context(),
          request(
            manifest(
              entryUrl: 'https://PLUGINS.example.com/e.json',
            ),
          ),
        ),
        HutatsuPluginCapabilityGateDecision.nonCanonicalUrl,
      );
    });

    test(
        'NSFW manifest dan konten dewasa per panggilan '
        'butuh toggle 18+', () {
      expect(
        decide(context(), request(manifest(nsfw: true))),
        HutatsuPluginCapabilityGateDecision
            .nsfwNeedsAdultToggle,
      );
      expect(
        decide(
          context(adultToggle18: true),
          request(manifest(nsfw: true)),
        ),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
      expect(
        decide(
          context(),
          request(manifest(), contentIsAdult: true),
        ),
        HutatsuPluginCapabilityGateDecision
            .adultContentNeedsToggle,
      );
      expect(
        decide(
          context(adultToggle18: true),
          request(manifest(), contentIsAdult: true),
        ),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
    });

    test('hook beda jenis dan tidak dinyatakan manifest',
        () {
      final reader = manifest(
        id: 'contoh.reader',
        kind: HutatsuPluginKind.reader,
        capabilities: const [
          HutatsuPluginCapability.chapterProvide,
        ],
      );
      expect(
        decide(
          context(),
          request(
            reader,
            hook: HutatsuPluginCapability.playbackProvide,
            companionHooks: const {},
          ),
        ),
        HutatsuPluginCapabilityGateDecision.hookKindMismatch,
      );
      expect(
        decide(
          context(),
          request(
            manifest(),
            hook: HutatsuPluginCapability.mediaResolve,
          ),
        ),
        HutatsuPluginCapabilityGateDecision.hookNotInManifest,
      );
      expect(
        decide(
          context(),
          request(
            manifest(
              capabilities: const [
                HutatsuPluginCapability.searchProvide,
              ],
            ),
          ),
        ),
        HutatsuPluginCapabilityGateDecision
            .companionNotInManifest,
      );
    });

    test('pin entry: hilang/rusak/beda/setengah pin', () {
      expect(
        decide(
          context(),
          request(manifest(), usePin: false),
        ),
        HutatsuPluginCapabilityGateDecision.entryPinMissing,
      );
      expect(
        decide(
          context(),
          request(manifest(), pin: 'bukan-hash'),
        ),
        HutatsuPluginCapabilityGateDecision.entryPinMalformed,
      );
      expect(
        decide(
          context(),
          request(manifest(), actual: otherPin),
        ),
        HutatsuPluginCapabilityGateDecision.entryPinMismatch,
      );
      // Setengah pin ditolak walau pin tidak dituntut.
      expect(
        decide(
          context(),
          request(
            manifest(),
            usePin: false,
            pin: entryPin,
            requireEntryPin: false,
          ),
        ),
        HutatsuPluginCapabilityGateDecision.entryPinMissing,
      );
      // Pin diperiksa sebelum daftar hook entry
      // dipercaya: pin beda menang atas hook absen.
      expect(
        decide(
          context(),
          request(
            manifest(),
            actual: otherPin,
            declaredEntryHooks: const {},
          ),
        ),
        HutatsuPluginCapabilityGateDecision.entryPinMismatch,
      );
    });

    test('hook/pendamping tidak ada di entry terpin', () {
      expect(
        decide(
          context(),
          request(
            manifest(),
            declaredEntryHooks: const {
              HutatsuPluginCapability.networkFetch,
            },
          ),
        ),
        HutatsuPluginCapabilityGateDecision.hookNotInEntry,
      );
      expect(
        decide(
          context(),
          request(
            manifest(),
            declaredEntryHooks: const {
              HutatsuPluginCapability.searchProvide,
            },
          ),
        ),
        HutatsuPluginCapabilityGateDecision
            .companionNotInEntry,
      );
    });

    test('binding persetujuan wajib dan wajib cocok', () {
      expect(
        decide(
          context(),
          request(manifest(), useBinding: false),
        ),
        HutatsuPluginCapabilityGateDecision
            .consentBindingMissing,
      );
      final lain = manifest(name: 'Nama Lain');
      expect(
        decide(
          context(),
          request(
            manifest(),
            consentBinding:
                HutatsuPluginConsentBinding.fromManifest(lain),
          ),
        ),
        HutatsuPluginCapabilityGateDecision
            .consentBindingMismatch,
      );
      // Binding yang diberikan selalu wajib cocok,
      // walau hook-nya tidak sensitif.
      final metadata = manifest(
        id: 'contoh.metadata',
        kind: HutatsuPluginKind.metadata,
        capabilities: const [
          HutatsuPluginCapability.metadataProvide,
        ],
      );
      expect(
        decide(
          context(approved: const {}),
          request(
            metadata,
            hook: HutatsuPluginCapability.metadataProvide,
            companionHooks: const {},
            consentBinding:
                HutatsuPluginConsentBinding.fromManifest(
              manifest(),
            ),
          ),
        ),
        HutatsuPluginCapabilityGateDecision
            .consentBindingMismatch,
      );
      // Tanpa binding hook metadata non-sensitif lolos.
      expect(
        decide(
          context(approved: const {}),
          request(
            metadata,
            hook: HutatsuPluginCapability.metadataProvide,
            companionHooks: const {},
            useBinding: false,
          ),
        ),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
    });

    test('sensitif belum disetujui: missing dinyatakan',
        () {
      final result = hutatsuPluginCapabilityGate(
        context(approved: const {}),
        request(manifest()),
      );
      expect(
        result.decision,
        HutatsuPluginCapabilityGateDecision
            .sensitiveNotApproved,
      );
      expect(
        result.missingCapabilities,
        {HutatsuPluginCapability.searchProvide, HutatsuPluginCapability.networkFetch},
      );
    });

    test(
        'perHook: sensitif lain dicabut tidak mematikan '
        'hook lokal; wholeManifest: mematikan', () {
      final plugin = manifest();
      // Hook katalog lokal tanpa pendamping network.
      expect(
        decide(
          context(approved: const {}),
          request(
            plugin,
            hook: HutatsuPluginCapability.catalogProvide,
            companionHooks: const {},
            useBinding: false,
          ),
        ),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
      final whole = hutatsuPluginCapabilityGate(
        context(approved: const {}),
        request(
          plugin,
          hook: HutatsuPluginCapability.catalogProvide,
          companionHooks: const {},
          approvalScope:
              HutatsuPluginApprovalScope.wholeManifest,
        ),
      );
      expect(
        whole.decision,
        HutatsuPluginCapabilityGateDecision
            .sensitiveNotApproved,
      );
      expect(
        whole.missingCapabilities,
        {HutatsuPluginCapability.searchProvide, HutatsuPluginCapability.networkFetch},
      );
    });

    test(
        'reader: chapter/ownStorage setara sensitif '
        'di gate ini', () {
      final reader = manifest(
        id: 'contoh.reader',
        kind: HutatsuPluginKind.reader,
        capabilities: const [
          HutatsuPluginCapability.chapterProvide,
          HutatsuPluginCapability.ownStorage,
        ],
      );
      final blocked = hutatsuPluginCapabilityGate(
        context(approved: const {}),
        request(
          reader,
          hook: HutatsuPluginCapability.chapterProvide,
          companionHooks: const {},
        ),
      );
      expect(
        blocked.decision,
        HutatsuPluginCapabilityGateDecision
            .sensitiveNotApproved,
      );
      expect(
        blocked.missingCapabilities,
        {HutatsuPluginCapability.chapterProvide},
      );
      expect(
        decide(
          context(
            approved: const {
              HutatsuPluginCapability.chapterProvide,
            },
          ),
          request(
            reader,
            hook: HutatsuPluginCapability.chapterProvide,
            companionHooks: const {},
          ),
        ),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
      expect(
        hutatsuPluginHookRequiresApproval(
          HutatsuPluginCapability.ownStorage,
          HutatsuPluginKind.reader,
        ),
        isTrue,
      );
      expect(
        hutatsuPluginHookRequiresApproval(
          HutatsuPluginCapability.ownStorage,
          HutatsuPluginKind.metadata,
        ),
        isFalse,
      );
    });

    test('sync sensitif dan player lokal per wilayah', () {
      final sync = manifest(
        id: 'contoh.sync',
        kind: HutatsuPluginKind.sync,
        capabilities: const [
          HutatsuPluginCapability.trackerSyncProvide,
        ],
      );
      expect(
        decide(
          context(approved: const {}),
          request(
            sync,
            hook: HutatsuPluginCapability.trackerSyncProvide,
            companionHooks: const {},
          ),
        ),
        HutatsuPluginCapabilityGateDecision
            .sensitiveNotApproved,
      );
      expect(
        decide(
          context(
            approved: const {
              HutatsuPluginCapability.trackerSyncProvide,
            },
          ),
          request(
            sync,
            hook: HutatsuPluginCapability.trackerSyncProvide,
            companionHooks: const {},
          ),
        ),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
      final player = manifest(
        id: 'contoh.player',
        kind: HutatsuPluginKind.player,
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.subtitleProvide,
        ],
      );
      expect(
        decide(
          context(approved: const {}),
          request(
            player,
            hook: HutatsuPluginCapability.subtitleProvide,
            companionHooks: const {},
            useBinding: false,
          ),
        ),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
    });

    test('batch: campuran, kosong, duplikat, isKids lolos',
        () {
      final plugin = manifest();
      HutatsuPluginCapabilityGateRequest forHook(
        HutatsuPluginCapability hook,
      ) =>
          request(
            plugin,
            hook: hook,
            companionHooks:
                hook == HutatsuPluginCapability.searchProvide
                    ? const {
                        HutatsuPluginCapability.networkFetch,
                      }
                    : const {},
          );
      final batch = hutatsuPluginCapabilityGateBatch(
        context(approved: const {}),
        const [
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.catalogProvide,
        ],
        forHook,
      );
      expect(batch.results.length, 2);
      expect(
        batch.allowedHooks,
        {HutatsuPluginCapability.catalogProvide},
      );
      expect(
        batch.blockedHooks,
        {HutatsuPluginCapability.searchProvide},
      );
      expect(batch.isFullyAllowed, isFalse);
      expect(
        batch.decision,
        HutatsuPluginCapabilityGateDecision
            .sensitiveNotApproved,
      );

      final empty = hutatsuPluginCapabilityGateBatch(
        context(),
        const [],
        forHook,
      );
      expect(empty.isFullyAllowed, isFalse);
      expect(
        empty.decision,
        HutatsuPluginCapabilityGateDecision.emptyHookRequest,
      );

      final kids = hutatsuPluginCapabilityGateBatch(
        context(isKids: true),
        const [
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.searchProvide,
        ],
        forHook,
      );
      expect(kids.allowedHooks, {
        HutatsuPluginCapability.catalogProvide,
        HutatsuPluginCapability.searchProvide,
      });
      expect(kids.isFullyAllowed, isTrue);
      expect(
        kids.decision,
        HutatsuPluginCapabilityGateDecision.allowed,
      );
    });

    test('batch: requestFor hook beda dibangun ulang', () {
      final plugin = manifest();
      final batch = hutatsuPluginCapabilityGateBatch(
        context(),
        const [HutatsuPluginCapability.catalogProvide],
        // Sengaja mengembalikan hook pencarian.
        (_) => request(plugin),
      );
      expect(
        batch.results.keys,
        [HutatsuPluginCapability.catalogProvide],
      );
      expect(batch.isFullyAllowed, isTrue);
    });

    test('probe adversarial: toggle dewasa tidak '
        'menyelamatkan incognito, isKids+toggle lolos, '
        'entry superset '
        'tidak memberi hook, notificationShow bukan '
        'untuk kind notification', () {
      expect(
        decide(
          context(isKids: true, adultToggle18: true),
          request(manifest(nsfw: true)),
        ),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
      expect(
        decide(
          context(isIncognito: true, adultToggle18: true),
          request(manifest(nsfw: true)),
        ),
        HutatsuPluginCapabilityGateDecision.incognito,
      );
      // Entry menyatakan hook di luar manifest: tetap
      // ditolak, entry tidak bisa memperluas izin.
      expect(
        decide(
          context(),
          request(
            manifest(),
            hook: HutatsuPluginCapability.mediaResolve,
            declaredEntryHooks: const {
              HutatsuPluginCapability.mediaResolve,
              HutatsuPluginCapability.networkFetch,
            },
          ),
        ),
        HutatsuPluginCapabilityGateDecision.hookNotInManifest,
      );
      final notification = manifest(
        id: 'contoh.notifikasi',
        kind: HutatsuPluginKind.notification,
        capabilities: const [
          HutatsuPluginCapability.notificationPolicyProvide,
        ],
      );
      expect(
        decide(
          context(
            approved: const {
              HutatsuPluginCapability.notificationShow,
            },
          ),
          request(
            notification,
            hook: HutatsuPluginCapability.notificationShow,
            companionHooks: const {},
            declaredEntryHooks: const {
              HutatsuPluginCapability.notificationShow,
            },
          ),
        ),
        HutatsuPluginCapabilityGateDecision.hookKindMismatch,
      );
    });

    test('set permintaan salinan defensif', () {
      final declared = <HutatsuPluginCapability>{
        HutatsuPluginCapability.searchProvide,
        HutatsuPluginCapability.networkFetch,
      };
      final req = request(
        manifest(),
        declaredEntryHooks: declared,
      );
      declared.clear();
      expect(
        decide(context(), req),
        HutatsuPluginCapabilityGateDecision.allowed,
      );
      expect(
        () => req.declaredEntryHooks
            .add(HutatsuPluginCapability.catalogProvide),
        throwsUnsupportedError,
      );
    });
  });

  group('Kids/incognito/identitas di semua jalur', () {
    final contexts = <String, HutatsuPluginGateContext>{
      'identitas': context(identityLoaded: false),
      'kids': context(isKids: true),
      'incognito': context(isIncognito: true),
    };

    test('gate reader dan sync menolak ketiganya', () {
      final reader = manifest(
        id: 'contoh.reader',
        kind: HutatsuPluginKind.reader,
        capabilities: const [
          HutatsuPluginCapability.ttsProvide,
        ],
      );
      final sync = manifest(
        id: 'contoh.sync',
        kind: HutatsuPluginKind.sync,
        capabilities: const [
          HutatsuPluginCapability.trackerSyncProvide,
        ],
      );
      for (final entry in contexts.entries) {
        final readerResult = hutatsuPluginReaderGate(
          context: entry.value,
          manifest: reader,
          operation: HutatsuPluginReaderOperation.tts,
          request: const HutatsuPluginReaderRequest(
            schemaVersion: 1,
            operation: HutatsuPluginReaderOperation.tts,
            text: 'Bab satu.',
            locale: 'id',
            sourceKind: HutatsuPluginReaderSourceKind.chapter,
            textApproved: true,
          ),
          consentBinding:
              HutatsuPluginConsentBinding.fromManifest(reader),
        );
        expect(readerResult.isAllowed, isFalse,
            reason: entry.key);
        final syncResult = hutatsuPluginSyncGate(
          context: entry.value,
          manifest: sync,
          operation: HutatsuPluginSyncOperation.trackerPull,
          request: HutatsuPluginSyncRequest(
            schemaVersion: 1,
            operation: HutatsuPluginSyncOperation.trackerPull,
            dataApproved: true,
          ),
          consentBinding:
              HutatsuPluginConsentBinding.fromManifest(sync),
        );
        expect(syncResult.isAllowed, isFalse,
            reason: entry.key);
      }
    });

    test(
        'dispatch player dan metadata tidak memanggil '
        'hook pada konteks terlarang', () async {
      var playerCalls = 0;
      final player = manifest(
        id: 'contoh.player',
        kind: HutatsuPluginKind.player,
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
        ],
      );
      final playerRegistry = HutatsuPlayerPluginRegistry();
      expect(
        playerRegistry
            .register(
              context: context(approved: const {}),
              gateRequest: HutatsuPluginGateRequest(
                manifest: player,
                action: HutatsuPluginGateAction.activate,
                artifactBytes: fixtureBytes,
              ),
              hooks: HutatsuPlayerPluginHooks(
                skipSegments: (_) {
                  playerCalls++;
                  return HutatsuPlayerSkipResult(const [
                    HutatsuPlayerSkipSegment(
                      kind: HutatsuPlayerSkipKind.intro,
                      startMs: 0,
                      endMs: 1000,
                    ),
                  ]);
                },
              ),
            )
            .isOk,
        isTrue,
      );

      var metadataCalls = 0;
      final metadata = manifest(
        id: 'contoh.metadata',
        kind: HutatsuPluginKind.metadata,
        capabilities: const [
          HutatsuPluginCapability.metadataProvide,
        ],
      );
      final metadataRegistry =
          HutatsuMetadataPluginRegistry();
      expect(
        metadataRegistry
            .register(
              context: context(approved: const {}),
              gateRequest: HutatsuPluginGateRequest(
                manifest: metadata,
                action: HutatsuPluginGateAction.activate,
                artifactBytes: fixtureBytes,
              ),
              hooks: HutatsuMetadataPluginHooks(
                poster: (_) {
                  metadataCalls++;
                  return const HutatsuMetadataPosterResult(
                    posterUrl:
                        'https://cdn.example.com/poster.jpg',
                  );
                },
              ),
            )
            .isOk,
        isTrue,
      );

      for (final entry in contexts.entries) {
        final playerResult =
            await playerRegistry.dispatchSkipSegments(
          entry.value,
          const HutatsuPlayerSkipRequest(
            positionMs: 0,
            durationMs: 100000,
          ),
        );
        // Siklus106+107+108: seam player+capability+
        // metadata tidak memblokir kids (hook player
        // dan metadata jalan sekali); identity/
        // incognito tetap blokir keduanya.
        expect(playerResult.isBlocked, entry.key != 'kids',
            reason: entry.key);
        final metadataResult =
            await metadataRegistry.dispatchPoster(
          entry.value,
          const HutatsuMetadataLookupRequest(
            kind: HutatsuMetadataMediaKind.anime,
            title: 'Contoh',
          ),
        );
        expect(metadataResult.isBlocked, entry.key != 'kids',
            reason: entry.key);
      }
      expect(playerCalls, 1);
      expect(metadataCalls, 1);

      // Konteks sah: kedua hook benar-benar jalan,
      // membuktikan blokir di atas bukan registry mati.
      final okPlayer =
          await playerRegistry.dispatchSkipSegments(
        context(approved: const {}),
        const HutatsuPlayerSkipRequest(
          positionMs: 0,
          durationMs: 100000,
        ),
      );
      expect(okPlayer.value, isNotNull);
      final okMetadata =
          await metadataRegistry.dispatchPoster(
        context(approved: const {}),
        const HutatsuMetadataLookupRequest(
          kind: HutatsuMetadataMediaKind.anime,
          title: 'Contoh',
        ),
      );
      expect(okMetadata.value, isNotNull);
      // isKids sekali (siklus107/108) + konteks sah sekali.
      expect(playerCalls, 2);
      expect(metadataCalls, 2);
    });
  });
}
