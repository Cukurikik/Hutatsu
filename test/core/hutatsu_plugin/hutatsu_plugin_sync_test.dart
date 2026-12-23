import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-sync-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

const allSyncCapabilities = <HutatsuPluginCapability>{
  HutatsuPluginCapability.trackerSyncProvide,
  HutatsuPluginCapability.backupProvide,
};

final blobBytes = List<int>.generate(64, (i) => (i * 7) % 256);
final blobBase64 = base64Encode(blobBytes);
final blobHash = hutatsuPluginSha256Hex(blobBytes);

Map<String, dynamic> manifestJson({
  String kind = 'sync',
  List<Object?> capabilities = const [
    'trackerSyncProvide',
    'backupProvide',
  ],
  String entry = 'https://plugins.example.com/sync/entry.json',
  String artifact = 'https://cdn.example.com/sync.zip',
  Object? nsfw = false,
  Map<String, dynamic> extra = const {},
}) {
  return <String, dynamic>{
    'schemaVersion': 1,
    'id': 'contoh.sync',
    'name': 'Contoh Sync',
    'version': '1.0.0',
    'kind': kind,
    'capabilities': capabilities,
    'entry': entry,
    'artifact': artifact,
    'sha256': fixtureHash,
    'entrySha256': fixtureHash,
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
    ...extra,
  };
}

HutatsuPluginManifest manifest({
  HutatsuPluginKind kind = HutatsuPluginKind.sync,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.trackerSyncProvide,
    HutatsuPluginCapability.backupProvide,
  ],
  String entryUrl = 'https://plugins.example.com/sync/entry.json',
  String artifactUrl = 'https://cdn.example.com/sync.zip',
  String? homepageUrl,
  bool nsfw = false,
  String name = 'Contoh Sync',
  String version = '1.0.0',
  String minAppVersion = '2.3.0',
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.sync',
    name: name,
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: entryUrl,
    artifactUrl: artifactUrl,
    sha256: fixtureHash,
    entrySha256: fixtureHash,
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
  Set<HutatsuPluginCapability> approved = allSyncCapabilities,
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

HutatsuPluginSyncTrackerItem item({
  String externalId = 'mal-12345',
  HutatsuPluginSyncMediaKind mediaKind =
      HutatsuPluginSyncMediaKind.anime,
  HutatsuPluginSyncTrackerStatus status =
      HutatsuPluginSyncTrackerStatus.current,
  int progress = 7,
  int? progressTotal = 12,
  int? scorePercent = 80,
  int? updatedAtEpochSeconds = 1766000000,
}) {
  return HutatsuPluginSyncTrackerItem(
    externalId: externalId,
    mediaKind: mediaKind,
    status: status,
    progress: progress,
    progressTotal: progressTotal,
    scorePercent: scorePercent,
    updatedAtEpochSeconds: updatedAtEpochSeconds,
  );
}

HutatsuPluginSyncTrackerRef ref({
  String externalId = 'mal-12345',
  HutatsuPluginSyncMediaKind mediaKind =
      HutatsuPluginSyncMediaKind.anime,
}) {
  return HutatsuPluginSyncTrackerRef(
    externalId: externalId,
    mediaKind: mediaKind,
  );
}

HutatsuPluginSyncRequest requestFor(
  HutatsuPluginSyncOperation operation, {
  bool dataApproved = true,
  String? expectedBackupSha256,
}) {
  return HutatsuPluginSyncRequest(
    schemaVersion: 1,
    operation: operation,
    dataApproved: dataApproved,
    items: operation == HutatsuPluginSyncOperation.trackerPush
        ? [item()]
        : const [],
    refs: operation == HutatsuPluginSyncOperation.trackerPull
        ? [ref()]
        : const [],
    backupFormat: operation == HutatsuPluginSyncOperation.backupExport
        ? HutatsuPluginSyncBackupFormat.hutatsuEncryptedV1
        : null,
    backupBlobBase64:
        operation == HutatsuPluginSyncOperation.backupExport
            ? blobBase64
            : null,
    backupSha256: operation == HutatsuPluginSyncOperation.backupExport
        ? blobHash
        : null,
    backupByteLength:
        operation == HutatsuPluginSyncOperation.backupExport
            ? blobBytes.length
            : null,
    expectedBackupSha256: expectedBackupSha256,
  );
}

Map<String, dynamic> itemJson({
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'externalId': 'mal-12345',
    'mediaKind': 'anime',
    'status': 'current',
    'progress': 7,
    'progressTotal': 12,
    'scorePercent': 80,
    'updatedAtEpochSeconds': 1766000000,
    ...extra,
  };
  for (final key in remove) {
    map.remove(key);
  }
  return map;
}

Map<String, dynamic> requestJson({
  String operation = 'trackerPush',
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'schemaVersion': 1,
    'operation': operation,
    'dataApproved': true,
    if (operation == 'trackerPush') 'items': [itemJson()],
    if (operation == 'trackerPull')
      'refs': [
        {'externalId': 'mal-12345', 'mediaKind': 'anime'},
      ],
    if (operation == 'backupExport') ...{
      'backupFormat': 'hutatsuEncryptedV1',
      'backupBlobBase64': blobBase64,
      'backupSha256': blobHash,
      'backupByteLength': blobBytes.length,
    },
    ...extra,
  };
  for (final key in remove) {
    map.remove(key);
  }
  return map;
}

HutatsuPluginSyncResponse responseFor(
  HutatsuPluginSyncOperation operation, {
  String? remoteUrl,
}) {
  return HutatsuPluginSyncResponse(
    schemaVersion: 1,
    operation: operation,
    acceptedRefs: operation == HutatsuPluginSyncOperation.trackerPush
        ? [ref()]
        : const [],
    items: operation == HutatsuPluginSyncOperation.trackerPull
        ? [item()]
        : const [],
    storedSha256: operation == HutatsuPluginSyncOperation.backupExport
        ? blobHash
        : null,
    storedByteLength:
        operation == HutatsuPluginSyncOperation.backupExport
            ? blobBytes.length
            : null,
    backupFormat: operation == HutatsuPluginSyncOperation.backupImport
        ? HutatsuPluginSyncBackupFormat.hutatsuEncryptedV1
        : null,
    backupBlobBase64:
        operation == HutatsuPluginSyncOperation.backupImport
            ? blobBase64
            : null,
    backupSha256: operation == HutatsuPluginSyncOperation.backupImport
        ? blobHash
        : null,
    backupByteLength:
        operation == HutatsuPluginSyncOperation.backupImport
            ? blobBytes.length
            : null,
    remoteUrl: remoteUrl,
  );
}

HutatsuPluginSyncGateResult gate({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? plugin,
  HutatsuPluginSyncOperation operation =
      HutatsuPluginSyncOperation.trackerPush,
  HutatsuPluginSyncRequest? request,
  HutatsuPluginConsentBinding? binding,
  bool useBinding = true,
}) {
  final pluginManifest = plugin ?? manifest();
  return hutatsuPluginSyncGate(
    context: ctx ?? context(),
    manifest: pluginManifest,
    operation: operation,
    request: request ?? requestFor(operation),
    consentBinding: useBinding
        ? (binding ??
            HutatsuPluginConsentBinding.fromManifest(pluginManifest))
        : null,
  );
}

HutatsuPluginSyncResponseForRequestResult validateForRequest(
  HutatsuPluginSyncRequest request,
  HutatsuPluginSyncResponse response, {
  HutatsuPluginManifest? plugin,
  HutatsuPluginGateContext? ctx,
  HutatsuPluginConsentBinding? binding,
  bool useBinding = true,
}) {
  final pluginManifest = plugin ?? manifest();
  return hutatsuPluginSyncValidateResponseForRequest(
    context: ctx ?? context(),
    manifest: pluginManifest,
    consentBinding: useBinding
        ? (binding ??
            HutatsuPluginConsentBinding.fromManifest(pluginManifest))
        : null,
    request: request,
    response: response,
  );
}

void main() {
  group('manifest plugin sync', () {
    test('manifest sync sah: 2 kemampuan sensitif sync-only', () {
      final result = hutatsuPluginParseSyncManifest(
        jsonEncode(manifestJson()),
      );
      expect(result.isOk, isTrue, reason: '${result.reject}');
      final parsed = result.manifest!;
      expect(parsed.kind, HutatsuPluginKind.sync);
      expect(parsed.capabilities.toSet(), allSyncCapabilities);
      expect(parsed.sensitiveCapabilities, allSyncCapabilities);
      for (final capability in allSyncCapabilities) {
        expect(capability.isSensitive, isTrue);
        expect(capability.allowedKinds, {HutatsuPluginKind.sync});
        expect(capability.labelId, isNotEmpty);
      }
      expect(HutatsuPluginCapability.values, hasLength(23));
      expect(hutatsuPluginMaxCapabilities, 23);
      for (final operation in HutatsuPluginSyncOperation.values) {
        expect(
          hutatsuPluginSyncOperationFromWire(operation.wireName),
          operation,
        );
        expect(
          allSyncCapabilities.contains(operation.capability),
          isTrue,
        );
        expect(operation.labelId, isNotEmpty);
      }
    });

    test('kind bukan sync dan syncRead saja ditolak', () {
      final reader = hutatsuPluginParseSyncManifest(
        jsonEncode(manifestJson(
          kind: 'reader',
          capabilities: const ['ttsProvide'],
        )),
      );
      expect(
        reader.reject,
        HutatsuPluginSyncManifestReject.notSyncKind,
      );
      // Kemampuan generik lama tidak mengizinkan operasi
      // tracker/backup: manifest sync tanpa kemampuan
      // baru ditolak walau fondasi menerimanya.
      final generic = hutatsuPluginParseSyncManifest(
        jsonEncode(manifestJson(
          capabilities: const ['syncRead', 'syncWrite'],
        )),
      );
      expect(
        generic.reject,
        HutatsuPluginSyncManifestReject.noSyncCapability,
      );
      final noCap = hutatsuPluginValidateSyncManifest(
        manifest(capabilities: const [
          HutatsuPluginCapability.networkFetch,
        ]),
      );
      expect(
        noCap.reject,
        HutatsuPluginSyncManifestReject.noSyncCapability,
      );
    });

    test('kemampuan sync di kind lain dan kredensial ditolak '
        'fondasi', () {
      final mismatch = hutatsuPluginParseSyncManifest(
        jsonEncode(manifestJson(
          kind: 'reader',
          capabilities: const ['trackerSyncProvide'],
        )),
      );
      expect(
        mismatch.reject,
        HutatsuPluginSyncManifestReject.foundation,
      );
      expect(
        mismatch.foundationReject,
        HutatsuPluginManifestReject.capabilityKindMismatch,
      );
      final credential = hutatsuPluginParseSyncManifest(
        jsonEncode(manifestJson(extra: {'apiKey': 'rahasia'})),
      );
      expect(
        credential.foundationReject,
        HutatsuPluginManifestReject.credentialField,
      );
      final blacklisted = hutatsuPluginParseSyncManifest(
        jsonEncode(manifestJson(
          entry: 'https://animeindo.cloud/sync/entry.json',
        )),
      );
      expect(blacklisted.isOk, isFalse);
    });
  });

  group('request tracker', () {
    test('push dan pull sah dari map dan JSON', () {
      final push = hutatsuPluginSyncRequestFromMap(requestJson());
      expect(push.isOk, isTrue, reason: '${push.reject}');
      expect(push.request!.items.single.progress, 7);
      final pull = hutatsuPluginParseSyncRequest(
        jsonEncode(requestJson(operation: 'trackerPull')),
      );
      expect(pull.isOk, isTrue, reason: '${pull.reject}');
      expect(pull.request!.refs.single.externalId, 'mal-12345');
      for (final operation in HutatsuPluginSyncOperation.values) {
        expect(
          hutatsuPluginSyncValidateRequest(requestFor(operation)),
          isNull,
          reason: '$operation',
        );
      }
    });

    test('persetujuan data wajib eksplisit, sebelum isi', () {
      final refused = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {'dataApproved': false}),
      );
      expect(
        refused.reject,
        HutatsuPluginSyncRequestReject.dataNotApproved,
      );
      final missing = hutatsuPluginSyncRequestFromMap(
        requestJson(remove: ['dataApproved']),
      );
      expect(
        missing.reject,
        HutatsuPluginSyncRequestReject.missingField,
      );
      // Isi rusak pun tidak diperiksa bila belum disetujui.
      final unapprovedBadItem = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {
          'dataApproved': false,
          'items': [itemJson(extra: {'progress': -5})],
        }),
      );
      expect(
        unapprovedBadItem.reject,
        HutatsuPluginSyncRequestReject.dataNotApproved,
      );
      expect(
        hutatsuPluginSyncValidateRequest(
          requestFor(
            HutatsuPluginSyncOperation.trackerPush,
            dataApproved: false,
          ),
        ),
        HutatsuPluginSyncRequestReject.dataNotApproved,
      );
    });

    test('bengkak dan duplikat item/ref ditolak', () {
      final many = List.generate(
        hutatsuPluginSyncMaxItems + 1,
        (i) => itemJson(extra: {'externalId': 'id-$i'}),
      );
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {'items': many}),
        ).reject,
        HutatsuPluginSyncRequestReject.badItems,
      );
      final duplicate = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {
          'items': [itemJson(), itemJson()],
        }),
      );
      expect(
        duplicate.reject,
        HutatsuPluginSyncRequestReject.badItems,
      );
      final empty = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {'items': const []}),
      );
      expect(empty.reject, HutatsuPluginSyncRequestReject.badItems);
      final manyRefs = List.generate(
        hutatsuPluginSyncMaxItems + 1,
        (i) => {'externalId': 'id-$i', 'mediaKind': 'manga'},
      );
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(
            operation: 'trackerPull',
            extra: {'refs': manyRefs},
          ),
        ).reject,
        HutatsuPluginSyncRequestReject.badRefs,
      );
    });

    test('externalId opaque ketat: URL/spasi/bidi ditolak', () {
      for (final badId in [
        '',
        'https://tracker.example/item/1',
        'ada spasi',
        'abc\u202Edef',
        'abc\u200Bdef',
        '..',
        'a..b',
        'berakhir.',
        '-awalan',
        'a' * 65,
        'id@host',
        'id?query=1',
        'id#fragmen',
      ]) {
        final result = hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {
            'items': [itemJson(extra: {'externalId': badId})],
          }),
        );
        expect(
          result.reject,
          HutatsuPluginSyncRequestReject.badItems,
          reason: badId,
        );
      }
      for (final goodId in ['12345', 'mal-12345', 'a.b_c~d:e', 'X9']) {
        final result = hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {
            'items': [itemJson(extra: {'externalId': goodId})],
          }),
        );
        expect(result.isOk, isTrue, reason: goodId);
      }
    });

    test('angka dan enum item terbatas tertutup', () {
      for (final bad in <Map<String, dynamic>>[
        {'progress': -1},
        {'progress': hutatsuPluginSyncMaxProgress + 1},
        {'progress': 13, 'progressTotal': 12},
        {'progressTotal': 0},
        {'scorePercent': 101},
        {'scorePercent': -1},
        {'updatedAtEpochSeconds': -1},
        {
          'updatedAtEpochSeconds':
              hutatsuPluginSyncMaxUpdatedAtEpochSeconds + 1,
        },
        {'status': 'sedang nonton'},
        {'status': 'watching'},
        {'mediaKind': 'game'},
        {'progress': 7.5},
        {'progress': '7'},
      ]) {
        final result = hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {
            'items': [itemJson(extra: bad)],
          }),
        );
        expect(
          result.reject,
          HutatsuPluginSyncRequestReject.badItems,
          reason: '$bad',
        );
      }
      // Batas persis sah.
      final edge = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {
          'items': [
            itemJson(extra: {
              'progress': hutatsuPluginSyncMaxProgress,
              'progressTotal': hutatsuPluginSyncMaxProgress,
              'scorePercent': 100,
              'updatedAtEpochSeconds':
                  hutatsuPluginSyncMaxUpdatedAtEpochSeconds,
            }),
          ],
        }),
      );
      expect(edge.isOk, isTrue, reason: '${edge.reject}');
    });

    test('field operasi lain dan tak dikenal ditolak', () {
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {
            'refs': [
              {'externalId': 'x1', 'mediaKind': 'anime'},
            ],
          }),
        ).reject,
        HutatsuPluginSyncRequestReject.fieldNotForOperation,
      );
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(
            operation: 'trackerPull',
            extra: {'items': [itemJson()]},
          ),
        ).reject,
        HutatsuPluginSyncRequestReject.fieldNotForOperation,
      );
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {'catatanBebas': 'halo'}),
        ).reject,
        HutatsuPluginSyncRequestReject.unknownField,
      );
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {
            'items': [itemJson(extra: {'extraField': 1})],
          }),
        ).reject,
        HutatsuPluginSyncRequestReject.unknownField,
      );
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(operation: 'trackerDelete'),
        ).reject,
        HutatsuPluginSyncRequestReject.badOperation,
      );
    });

    test('judul/riwayat/library terlarang termasuk senyawa '
        'dan bersarang', () {
      for (final forbidden in [
        'title',
        'judul',
        'fullTitle',
        'libraryItems',
        'progressHistory',
        'watchHistory',
        'userProfile',
        'accountEmail',
        'bookmarks',
        'notes',
        'plaintextBackup',
      ]) {
        final result = hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {forbidden: 'x'}),
        );
        expect(
          result.reject,
          HutatsuPluginSyncRequestReject.forbiddenDataField,
          reason: forbidden,
        );
      }
      final nestedTitle = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {
          'items': [itemJson(extra: {'title': 'Judul Bebas'})],
        }),
      );
      expect(
        nestedTitle.reject,
        HutatsuPluginSyncRequestReject.forbiddenDataField,
      );
      final deepHistory = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {
          'items': [
            itemJson(extra: {
              'meta': {
                'riwayat': [
                  {'watchHistory': []},
                ],
              },
            }),
          ],
        }),
      );
      expect(
        deepHistory.reject,
        HutatsuPluginSyncRequestReject.forbiddenDataField,
      );
    });

    test('kredensial senyawa tidak pernah lolos', () {
      for (final credential in [
        'accessToken',
        'refresh_token',
        'userPassword',
        'myApiKey',
        'sessionToken',
        'xOtpCode',
        'authHeader',
        'trackerSecret',
      ]) {
        final result = hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {credential: 'rahasia'}),
        );
        expect(
          result.reject,
          HutatsuPluginSyncRequestReject.credentialField,
          reason: credential,
        );
      }
      final nested = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {
          'items': [
            itemJson(extra: {
              'meta': {'nested': {'passwordValue': 'x'}},
            }),
          ],
        }),
      );
      expect(
        nested.reject,
        HutatsuPluginSyncRequestReject.credentialField,
      );
      // Kredensial didahulukan atas data terlarang.
      final both = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {'title': 'x', 'accessToken': 'y'}),
      );
      expect(
        both.reject,
        HutatsuPluginSyncRequestReject.credentialField,
      );
    });

    test('FromMap anti-crash: siklus, dalam, node raksasa', () {
      final cyclic = requestJson();
      cyclic['loop'] = cyclic;
      expect(
        hutatsuPluginSyncRequestFromMap(cyclic).reject,
        HutatsuPluginSyncRequestReject.cyclicOrTooDeep,
      );
      Object deep = 'ujung';
      for (var i = 0; i < 24; i++) {
        deep = [deep];
      }
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(extra: {'dalam': deep}),
        ).reject,
        HutatsuPluginSyncRequestReject.cyclicOrTooDeep,
      );
      final nodeBomb = hutatsuPluginSyncRequestFromMap(
        requestJson(
          operation: 'trackerPull',
          extra: {
            'refs': List.generate(
              2000,
              (i) => {'externalId': 'id-$i', 'mediaKind': 'anime'},
            ),
          },
        ),
      );
      expect(
        nodeBomb.reject,
        HutatsuPluginSyncRequestReject.cyclicOrTooDeep,
      );
      // DAG (sub-struktur bersama, bukan siklus) tidak
      // crash dan ditolak karena duplikat, bukan siklus.
      final shared = itemJson();
      final dag = hutatsuPluginSyncRequestFromMap(
        requestJson(extra: {
          'items': [shared, shared],
        }),
      );
      expect(dag.reject, HutatsuPluginSyncRequestReject.badItems);
    });

    test('JSON duplikat kunci, terlalu besar, bukan objek', () {
      const duplicate =
          '{"schemaVersion":1,"schemaVersion":1,'
          '"operation":"trackerPull","dataApproved":true,'
          '"refs":[{"externalId":"x1","mediaKind":"anime"}]}';
      expect(
        hutatsuPluginParseSyncRequest(duplicate).reject,
        HutatsuPluginSyncRequestReject.duplicateKey,
      );
      expect(
        hutatsuPluginParseSyncRequest(
          'x' * (hutatsuPluginSyncRequestMaxBytes + 1),
        ).reject,
        HutatsuPluginSyncRequestReject.tooLarge,
      );
      expect(
        hutatsuPluginParseSyncRequest('[1,2]').reject,
        HutatsuPluginSyncRequestReject.notJsonObject,
      );
      expect(
        hutatsuPluginParseSyncRequest('{rusak').reject,
        HutatsuPluginSyncRequestReject.notJsonObject,
      );
    });
  });

  group('request backup', () {
    test('export blob terenkripsi sah, import + pin sah', () {
      final export = hutatsuPluginSyncRequestFromMap(
        requestJson(operation: 'backupExport'),
      );
      expect(export.isOk, isTrue, reason: '${export.reject}');
      final import = hutatsuPluginSyncRequestFromMap(
        requestJson(
          operation: 'backupImport',
          extra: {'expectedBackupSha256': blobHash},
        ),
      );
      expect(import.isOk, isTrue, reason: '${import.reject}');
      final importNoPin = hutatsuPluginSyncRequestFromMap(
        requestJson(operation: 'backupImport'),
      );
      expect(importNoPin.isOk, isTrue);
    });

    test('plaintext dan format lain ditolak', () {
      for (final format in ['plaintext', 'json', 'hutatsuPlainV1', '']) {
        final result = hutatsuPluginSyncRequestFromMap(
          requestJson(
            operation: 'backupExport',
            extra: {'backupFormat': format},
          ),
        );
        expect(
          result.reject,
          HutatsuPluginSyncRequestReject.badBackupFormat,
          reason: format,
        );
      }
      // Library plaintext sebagai blob bukan base64
      // kanonik berisi JSON: ditolak blob/hash.
      final plainBlob = hutatsuPluginSyncRequestFromMap(
        requestJson(
          operation: 'backupExport',
          extra: {
            'backupBlobBase64': '{"library":[]}',
            'backupByteLength': 14,
          },
        ),
      );
      expect(plainBlob.isOk, isFalse);
    });

    test('hash wajib cocok, ukuran wajib cocok dan ter-cap', () {
      final wrongHash = hutatsuPluginSyncRequestFromMap(
        requestJson(
          operation: 'backupExport',
          extra: {'backupSha256': fixtureHash},
        ),
      );
      expect(
        wrongHash.reject,
        HutatsuPluginSyncRequestReject.backupHashMismatch,
      );
      final badHashFormat = hutatsuPluginSyncRequestFromMap(
        requestJson(
          operation: 'backupExport',
          extra: {'backupSha256': 'BUKANHEX'},
        ),
      );
      expect(
        badHashFormat.reject,
        HutatsuPluginSyncRequestReject.badBackupHash,
      );
      final wrongSize = hutatsuPluginSyncRequestFromMap(
        requestJson(
          operation: 'backupExport',
          extra: {'backupByteLength': blobBytes.length + 1},
        ),
      );
      expect(
        wrongSize.reject,
        HutatsuPluginSyncRequestReject.badBackupSize,
      );
      final tinyBytes = List<int>.filled(8, 3);
      final tiny = hutatsuPluginSyncRequestFromMap(
        requestJson(
          operation: 'backupExport',
          extra: {
            'backupBlobBase64': base64Encode(tinyBytes),
            'backupSha256': hutatsuPluginSha256Hex(tinyBytes),
            'backupByteLength': tinyBytes.length,
          },
        ),
      );
      expect(
        tiny.reject,
        HutatsuPluginSyncRequestReject.badBackupSize,
      );
      final oversize = hutatsuPluginSyncRequestFromMap(
        requestJson(
          operation: 'backupExport',
          extra: {
            'backupBlobBase64':
                'A' * (hutatsuPluginSyncBackupMaxBase64Length + 4),
          },
        ),
      );
      expect(
        oversize.reject,
        HutatsuPluginSyncRequestReject.badBackupBlob,
      );
    });

    test('base64 wajib kanonik', () {
      for (final badBlob in [
        blobBase64.substring(0, blobBase64.length - 1),
        '${blobBase64.substring(0, 8)} ${blobBase64.substring(8)}',
        blobBase64.replaceAll('+', '-').replaceAll('/', '_'),
        '',
      ]) {
        final result = hutatsuPluginSyncRequestFromMap(
          requestJson(
            operation: 'backupExport',
            extra: {'backupBlobBase64': badBlob},
          ),
        );
        expect(result.isOk, isFalse, reason: badBlob);
        expect(
          result.reject,
          HutatsuPluginSyncRequestReject.badBackupBlob,
          reason: badBlob,
        );
      }
    });

    test('import tidak membawa blob, pin rusak ditolak', () {
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(
            operation: 'backupImport',
            extra: {'backupBlobBase64': blobBase64},
          ),
        ).reject,
        HutatsuPluginSyncRequestReject.fieldNotForOperation,
      );
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(
            operation: 'backupImport',
            extra: {'expectedBackupSha256': 'pendek'},
          ),
        ).reject,
        HutatsuPluginSyncRequestReject.badBackupHash,
      );
      expect(
        hutatsuPluginSyncRequestFromMap(
          requestJson(
            operation: 'backupExport',
            extra: {'items': [itemJson()]},
          ),
        ).reject,
        HutatsuPluginSyncRequestReject.fieldNotForOperation,
      );
    });
  });

  group('response sync', () {
    test('keempat bentuk respons sah', () {
      for (final operation in HutatsuPluginSyncOperation.values) {
        expect(
          hutatsuPluginSyncValidateResponse(responseFor(operation)),
          isNull,
          reason: '$operation',
        );
      }
      final pullEmpty = HutatsuPluginSyncResponse(
        schemaVersion: 1,
        operation: HutatsuPluginSyncOperation.trackerPull,
      );
      expect(hutatsuPluginSyncValidateResponse(pullEmpty), isNull);
      final parsed = hutatsuPluginParseSyncResponse(
        jsonEncode({
          'schemaVersion': 1,
          'operation': 'trackerPull',
          'items': [itemJson()],
        }),
      );
      expect(parsed.isOk, isTrue, reason: '${parsed.reject}');
    });

    test('field operasi lain, kredensial, judul ditolak', () {
      final cross = hutatsuPluginSyncResponseFromMap({
        'schemaVersion': 1,
        'operation': 'trackerPush',
        'acceptedRefs': const [],
        'items': [itemJson()],
      });
      expect(
        cross.reject,
        HutatsuPluginSyncResponseReject.fieldNotForOperation,
      );
      final credential = hutatsuPluginSyncResponseFromMap({
        'schemaVersion': 1,
        'operation': 'trackerPull',
        'items': const [],
        'accessToken': 'x',
      });
      expect(
        credential.reject,
        HutatsuPluginSyncResponseReject.credentialField,
      );
      final title = hutatsuPluginSyncResponseFromMap({
        'schemaVersion': 1,
        'operation': 'trackerPull',
        'items': [itemJson(extra: {'title': 'Judul'})],
      });
      expect(
        title.reject,
        HutatsuPluginSyncResponseReject.forbiddenDataField,
      );
      final cyclic = <String, dynamic>{
        'schemaVersion': 1,
        'operation': 'trackerPull',
        'items': const [],
      };
      cyclic['loop'] = cyclic;
      expect(
        hutatsuPluginSyncResponseFromMap(cyclic).reject,
        HutatsuPluginSyncResponseReject.cyclicOrTooDeep,
      );
    });

    test('bengkak respons dan duplikat ditolak', () {
      final manyItems = HutatsuPluginSyncResponse(
        schemaVersion: 1,
        operation: HutatsuPluginSyncOperation.trackerPull,
        items: List.generate(
          hutatsuPluginSyncMaxItems + 1,
          (i) => item(externalId: 'id-$i'),
        ),
      );
      expect(
        hutatsuPluginSyncValidateResponse(manyItems),
        HutatsuPluginSyncResponseReject.badItems,
      );
      final duplicateRefs = HutatsuPluginSyncResponse(
        schemaVersion: 1,
        operation: HutatsuPluginSyncOperation.trackerPush,
        acceptedRefs: [ref(), ref()],
      );
      expect(
        hutatsuPluginSyncValidateResponse(duplicateRefs),
        HutatsuPluginSyncResponseReject.badAcceptedRefs,
      );
    });

    test('remoteUrl sintaksis ketat', () {
      HutatsuPluginSyncResponse withUrl(String url) =>
          responseFor(
            HutatsuPluginSyncOperation.trackerPush,
            remoteUrl: url,
          );
      expect(
        hutatsuPluginSyncValidateResponse(
          withUrl('https://plugins.example.com/sync/status'),
        ),
        isNull,
      );
      for (final bad in [
        'http://plugins.example.com/sync',
        'https://user:pass@plugins.example.com/sync',
        'https://plugins.example.com:8443/sync',
        'https://plugins.example.com/${'a' * 300}',
        'https://plugins.example.com/sync?${'q' * 200}',
        'https://plugins.example.com/sync#fragmen',
        'HTTPS://PLUGINS.EXAMPLE.COM/sync',
      ]) {
        expect(
          hutatsuPluginSyncValidateResponse(withUrl(bad)),
          HutatsuPluginSyncResponseReject.badRemoteUrl,
          reason: bad,
        );
      }
      expect(
        hutatsuPluginSyncValidateResponse(
          withUrl('https://127.0.0.1/sync'),
        ),
        HutatsuPluginSyncResponseReject.privateHost,
      );
      expect(
        hutatsuPluginSyncValidateResponse(
          withUrl('https://animeindo.cloud/sync'),
        ),
        HutatsuPluginSyncResponseReject.blacklistedHost,
      );
      expect(
        hutatsuPluginSyncValidateResponse(
          withUrl(
            'https://plugins.example.com/sync?accessToken=x',
          ),
        ),
        HutatsuPluginSyncResponseReject.badRemoteUrl,
      );
    });

    test('blob import respons hash/ukuran/format ketat', () {
      final wrongHash = HutatsuPluginSyncResponse(
        schemaVersion: 1,
        operation: HutatsuPluginSyncOperation.backupImport,
        backupFormat: HutatsuPluginSyncBackupFormat.hutatsuEncryptedV1,
        backupBlobBase64: blobBase64,
        backupSha256: fixtureHash,
        backupByteLength: blobBytes.length,
      );
      expect(
        hutatsuPluginSyncValidateResponse(wrongHash),
        HutatsuPluginSyncResponseReject.backupHashMismatch,
      );
      final parsedPlain = hutatsuPluginSyncResponseFromMap({
        'schemaVersion': 1,
        'operation': 'backupImport',
        'backupFormat': 'plaintext',
        'backupBlobBase64': blobBase64,
        'backupSha256': blobHash,
        'backupByteLength': blobBytes.length,
      });
      expect(
        parsedPlain.reject,
        HutatsuPluginSyncResponseReject.badBackupFormat,
      );
    });
  });

  group('gate pemanggilan sync', () {
    test('keempat operasi lolos gate sah', () {
      for (final operation in HutatsuPluginSyncOperation.values) {
        final result = gate(operation: operation);
        expect(result.isAllowed, isTrue, reason: '$operation');
        expect(result.message, isNotEmpty);
      }
    });

    test('urutan identitas, incognito; isKids jalan', () {
      expect(
        gate(
          ctx: context(
            identityLoaded: false,
            isKids: true,
            isIncognito: true,
          ),
        ).decision,
        HutatsuPluginSyncGateDecision.identityNotLoaded,
      );
      expect(
        gate(ctx: context(isKids: true, isIncognito: true)).decision,
        HutatsuPluginSyncGateDecision.incognito,
      );
      expect(gate(ctx: context(isKids: true)).isAllowed, isTrue);
      expect(
        gate(ctx: context(isIncognito: true)).decision,
        HutatsuPluginSyncGateDecision.incognito,
      );
      // isKids tidak mendahului manifest rusak.
      expect(
        gate(
          ctx: context(isKids: true),
          plugin: manifest(kind: HutatsuPluginKind.reader),
        ).decision,
        HutatsuPluginSyncGateDecision.manifestInvalid,
      );
    });

    test('manifest, versi, URL, blacklist, kanonik, NSFW', () {
      expect(
        gate(plugin: manifest(kind: HutatsuPluginKind.reader))
            .decision,
        HutatsuPluginSyncGateDecision.manifestInvalid,
      );
      expect(
        gate(ctx: context(currentAppVersion: '2.2.0')).decision,
        HutatsuPluginSyncGateDecision.appVersionTooOld,
      );
      expect(
        gate(
          plugin: manifest(
            entryUrl: 'http://plugins.example.com/sync/entry.json',
          ),
        ).decision,
        HutatsuPluginSyncGateDecision.nonHttpsUrl,
      );
      expect(
        gate(
          plugin: manifest(
            entryUrl: 'https://127.0.0.1/sync/entry.json',
          ),
        ).decision,
        HutatsuPluginSyncGateDecision.privateHost,
      );
      expect(
        gate(
          plugin: manifest(
            entryUrl: 'https://sub.animeindo.cloud/sync/entry.json',
          ),
        ).decision,
        HutatsuPluginSyncGateDecision.blacklistedHost,
      );
      expect(
        gate(
          plugin: manifest(
            entryUrl: 'https://PLUGINS.example.com/sync/entry.json',
          ),
        ).decision,
        HutatsuPluginSyncGateDecision.nonCanonicalUrl,
      );
      expect(
        gate(plugin: manifest(nsfw: true)).decision,
        HutatsuPluginSyncGateDecision.nsfwNeedsAdultToggle,
      );
      expect(
        gate(
          plugin: manifest(nsfw: true),
          ctx: context(adultToggle18: true),
        ).isAllowed,
        isTrue,
      );
    });

    test('kemampuan operasi wajib dinyatakan', () {
      final trackerOnly = manifest(capabilities: const [
        HutatsuPluginCapability.trackerSyncProvide,
      ]);
      expect(
        gate(
          plugin: trackerOnly,
          operation: HutatsuPluginSyncOperation.backupExport,
          ctx: context(approved: const {
            HutatsuPluginCapability.trackerSyncProvide,
            HutatsuPluginCapability.backupProvide,
          }),
        ).decision,
        HutatsuPluginSyncGateDecision.capabilityNotDeclared,
      );
    });

    test('binding wajib dan persis manifest', () {
      expect(
        gate(useBinding: false).decision,
        HutatsuPluginSyncGateDecision.consentBindingMissing,
      );
      final otherBinding =
          HutatsuPluginConsentBinding.fromManifest(
        manifest(name: 'Sync Lain'),
      );
      expect(
        gate(binding: otherBinding).decision,
        HutatsuPluginSyncGateDecision.consentBindingMismatch,
      );
      final otherCaps =
          HutatsuPluginConsentBinding.fromManifest(
        manifest(capabilities: const [
          HutatsuPluginCapability.trackerSyncProvide,
          HutatsuPluginCapability.backupProvide,
          HutatsuPluginCapability.networkFetch,
        ]),
      );
      expect(
        gate(binding: otherCaps).decision,
        HutatsuPluginSyncGateDecision.consentBindingMismatch,
      );
      final otherVersion =
          HutatsuPluginConsentBinding.fromManifest(
        manifest(version: '1.0.1'),
      );
      expect(
        gate(binding: otherVersion).decision,
        HutatsuPluginSyncGateDecision.consentBindingMismatch,
      );
    });

    test('sensitif disetujui satu per satu termasuk '
        'ownStorage', () {
      final plugin = manifest(capabilities: const [
        HutatsuPluginCapability.trackerSyncProvide,
        HutatsuPluginCapability.backupProvide,
        HutatsuPluginCapability.networkFetch,
        HutatsuPluginCapability.ownStorage,
        HutatsuPluginCapability.syncRead,
      ]);
      final result = gate(
        plugin: plugin,
        ctx: context(approved: const {
          HutatsuPluginCapability.trackerSyncProvide,
        }),
      );
      expect(
        result.decision,
        HutatsuPluginSyncGateDecision.sensitiveCapabilityNotApproved,
      );
      expect(result.missingCapabilities, {
        HutatsuPluginCapability.backupProvide,
        HutatsuPluginCapability.networkFetch,
        HutatsuPluginCapability.ownStorage,
        HutatsuPluginCapability.syncRead,
      });
      final allApproved = gate(
        plugin: plugin,
        ctx: context(approved: const {
          HutatsuPluginCapability.trackerSyncProvide,
          HutatsuPluginCapability.backupProvide,
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.ownStorage,
          HutatsuPluginCapability.syncRead,
        }),
      );
      expect(allApproved.isAllowed, isTrue);
    });

    test('request sah diperiksa terakhir', () {
      final badRequest = requestFor(
        HutatsuPluginSyncOperation.trackerPush,
        dataApproved: false,
      );
      // Sensitif belum disetujui mendahului request rusak.
      expect(
        gate(
          request: badRequest,
          ctx: context(approved: const {}),
        ).decision,
        HutatsuPluginSyncGateDecision.sensitiveCapabilityNotApproved,
      );
      final result = gate(request: badRequest);
      expect(
        result.decision,
        HutatsuPluginSyncGateDecision.requestInvalid,
      );
      expect(
        result.requestReject,
        HutatsuPluginSyncRequestReject.dataNotApproved,
      );
      // Operasi request beda dari operasi gate.
      expect(
        gate(
          operation: HutatsuPluginSyncOperation.trackerPull,
          request: requestFor(
            HutatsuPluginSyncOperation.trackerPush,
          ),
        ).decision,
        HutatsuPluginSyncGateDecision.requestInvalid,
      );
    });
  });

  group('validasi respons per-request', () {
    test('subset push/pull dan ack/pin backup persis', () {
      for (final operation in HutatsuPluginSyncOperation.values) {
        final result = validateForRequest(
          requestFor(
            operation,
            expectedBackupSha256:
                operation == HutatsuPluginSyncOperation.backupImport
                    ? blobHash
                    : null,
          ),
          responseFor(operation),
        );
        expect(result.isAllowed, isTrue, reason: '$operation');
      }
      final pullEmpty = validateForRequest(
        requestFor(HutatsuPluginSyncOperation.trackerPull),
        HutatsuPluginSyncResponse(
          schemaVersion: 1,
          operation: HutatsuPluginSyncOperation.trackerPull,
        ),
      );
      expect(pullEmpty.isAllowed, isTrue);
    });

    test('data tak diminta ditolak: library tidak bocor', () {
      final pushExtra = validateForRequest(
        requestFor(HutatsuPluginSyncOperation.trackerPush),
        HutatsuPluginSyncResponse(
          schemaVersion: 1,
          operation: HutatsuPluginSyncOperation.trackerPush,
          acceptedRefs: [ref(externalId: 'lain-999')],
        ),
      );
      expect(
        pushExtra.reject,
        HutatsuPluginSyncResponseReject.unrequestedData,
      );
      final pullExtra = validateForRequest(
        requestFor(HutatsuPluginSyncOperation.trackerPull),
        HutatsuPluginSyncResponse(
          schemaVersion: 1,
          operation: HutatsuPluginSyncOperation.trackerPull,
          items: [item(), item(externalId: 'lain-999')],
        ),
      );
      expect(
        pullExtra.reject,
        HutatsuPluginSyncResponseReject.unrequestedData,
      );
      // Ref sama id tetapi jenis media beda tetap tak diminta.
      final pullWrongKind = validateForRequest(
        requestFor(HutatsuPluginSyncOperation.trackerPull),
        HutatsuPluginSyncResponse(
          schemaVersion: 1,
          operation: HutatsuPluginSyncOperation.trackerPull,
          items: [
            item(mediaKind: HutatsuPluginSyncMediaKind.manga),
          ],
        ),
      );
      expect(
        pullWrongKind.reject,
        HutatsuPluginSyncResponseReject.unrequestedData,
      );
    });

    test('ack export dan pin import wajib persis', () {
      final ackHash = validateForRequest(
        requestFor(HutatsuPluginSyncOperation.backupExport),
        HutatsuPluginSyncResponse(
          schemaVersion: 1,
          operation: HutatsuPluginSyncOperation.backupExport,
          storedSha256: fixtureHash,
          storedByteLength: blobBytes.length,
        ),
      );
      expect(
        ackHash.reject,
        HutatsuPluginSyncResponseReject.backupAckMismatch,
      );
      final ackSize = validateForRequest(
        requestFor(HutatsuPluginSyncOperation.backupExport),
        HutatsuPluginSyncResponse(
          schemaVersion: 1,
          operation: HutatsuPluginSyncOperation.backupExport,
          storedSha256: blobHash,
          storedByteLength: blobBytes.length + 1,
        ),
      );
      expect(
        ackSize.reject,
        HutatsuPluginSyncResponseReject.backupAckMismatch,
      );
      final pinMismatch = validateForRequest(
        requestFor(
          HutatsuPluginSyncOperation.backupImport,
          expectedBackupSha256: fixtureHash,
        ),
        responseFor(HutatsuPluginSyncOperation.backupImport),
      );
      expect(
        pinMismatch.reject,
        HutatsuPluginSyncResponseReject.backupAckMismatch,
      );
    });

    test('egress URL: host entry/artifact + networkFetch', () {
      final plugin = manifest(
        capabilities: const [
          HutatsuPluginCapability.trackerSyncProvide,
          HutatsuPluginCapability.backupProvide,
          HutatsuPluginCapability.networkFetch,
        ],
        homepageUrl: 'https://www.example.com/sync',
      );
      final approved = context(approved: const {
        HutatsuPluginCapability.trackerSyncProvide,
        HutatsuPluginCapability.backupProvide,
        HutatsuPluginCapability.networkFetch,
      });
      final request =
          requestFor(HutatsuPluginSyncOperation.trackerPush);
      for (final goodUrl in [
        'https://plugins.example.com/sync/status',
        'https://cdn.example.com/sync/status',
      ]) {
        final result = validateForRequest(
          request,
          responseFor(
            HutatsuPluginSyncOperation.trackerPush,
            remoteUrl: goodUrl,
          ),
          plugin: plugin,
          ctx: approved,
        );
        expect(result.isAllowed, isTrue, reason: goodUrl);
      }
      for (final badUrl in [
        'https://sub.plugins.example.com/sync/status',
        'https://www.example.com/sync/status',
        'https://tracker.example.net/item/1',
      ]) {
        final result = validateForRequest(
          request,
          responseFor(
            HutatsuPluginSyncOperation.trackerPush,
            remoteUrl: badUrl,
          ),
          plugin: plugin,
          ctx: approved,
        );
        expect(
          result.reject,
          HutatsuPluginSyncResponseReject.egressHostNotApproved,
          reason: badUrl,
        );
      }
      // Tanpa networkFetch dinyatakan: URL ditolak walau
      // host-nya host entry sendiri.
      final noFetch = validateForRequest(
        request,
        responseFor(
          HutatsuPluginSyncOperation.trackerPush,
          remoteUrl: 'https://plugins.example.com/sync/status',
        ),
      );
      expect(
        noFetch.reject,
        HutatsuPluginSyncResponseReject.networkFetchNotApproved,
      );
      // networkFetch dinyatakan tetapi belum disetujui:
      // gate ulang yang menahan.
      final notApproved = validateForRequest(
        request,
        responseFor(
          HutatsuPluginSyncOperation.trackerPush,
          remoteUrl: 'https://plugins.example.com/sync/status',
        ),
        plugin: plugin,
        ctx: context(),
      );
      expect(
        notApproved.reject,
        HutatsuPluginSyncResponseReject.gateNotAllowed,
      );
      expect(
        notApproved.gateResult!.decision,
        HutatsuPluginSyncGateDecision.sensitiveCapabilityNotApproved,
      );
    });

    test('konteks berubah sesudah request menahan respons', () {
      final request =
          requestFor(HutatsuPluginSyncOperation.trackerPull);
      final response =
          responseFor(HutatsuPluginSyncOperation.trackerPull);
      // isKids saja tidak menahan respons.
      expect(
        validateForRequest(
          request,
          response,
          ctx: context(isKids: true),
        ).isAllowed,
        isTrue,
      );
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
        context(approved: const {}),
      ]) {
        final result =
            validateForRequest(request, response, ctx: ctx);
        expect(
          result.reject,
          HutatsuPluginSyncResponseReject.gateNotAllowed,
        );
        expect(result.gateResult, isNotNull);
      }
      final bindingChanged = validateForRequest(
        request,
        response,
        binding: HutatsuPluginConsentBinding.fromManifest(
          manifest(version: '2.0.0'),
        ),
      );
      expect(
        bindingChanged.reject,
        HutatsuPluginSyncResponseReject.gateNotAllowed,
      );
      expect(
        bindingChanged.gateResult!.decision,
        HutatsuPluginSyncGateDecision.consentBindingMismatch,
      );
    });

    test('operasi beda dan request rusak ditolak', () {
      final mismatch = validateForRequest(
        requestFor(HutatsuPluginSyncOperation.trackerPush),
        responseFor(HutatsuPluginSyncOperation.trackerPull),
      );
      expect(
        mismatch.reject,
        HutatsuPluginSyncResponseReject.operationMismatch,
      );
      final invalidRequest = validateForRequest(
        requestFor(
          HutatsuPluginSyncOperation.trackerPush,
          dataApproved: false,
        ),
        responseFor(HutatsuPluginSyncOperation.trackerPush),
      );
      expect(
        invalidRequest.reject,
        HutatsuPluginSyncResponseReject.invalidRequest,
      );
    });

    test('semua pesan penolakan terisi', () {
      for (final reject in HutatsuPluginSyncRequestReject.values) {
        expect(
          hutatsuPluginSyncRequestRejectMessage(reject),
          isNotEmpty,
        );
      }
      for (final reject in HutatsuPluginSyncResponseReject.values) {
        expect(
          hutatsuPluginSyncResponseRejectMessage(reject),
          isNotEmpty,
        );
      }
      for (final decision in HutatsuPluginSyncGateDecision.values) {
        expect(hutatsuPluginSyncGateMessage(decision), isNotEmpty);
      }
    });
  });
}
