import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/dexgate/dex_install.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/mihon/mihon_repo.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Fixture bytes are our own deterministic zip-magic payloads. Hashes below
// are known answers computed outside the production code.
const apkV1 = <int>[
  0x50, 0x4B, 0x03, 0x04,
  72, 85, 84, 65, 84, 83, 85, 45, 70, 73, 88, 84, 85, 82, 69, 45,
  65, 80, 75, 45, 86, 49,
];
const apkV1Hash =
    '54a9f25349deaad5a66ac3bb0b596a699b421216146f1881e6747fa002ce0c57';
const apkV2 = <int>[
  0x50, 0x4B, 0x03, 0x04,
  72, 85, 84, 65, 84, 83, 85, 45, 70, 73, 88, 84, 85, 82, 69, 45,
  65, 80, 75, 45, 86, 50,
];
const apkV2Hash =
    '5aabc311e5915f8151ffa31e0e4266d11c591c612e89efe72904026903feeb48';
final signerA = 'aa' * 32;
final signerB = 'bb' * 32;
final signerC = 'cc' * 32;

DexTrustPin pin({
  String hash = apkV1Hash,
  List<String>? signers,
  int code = 1,
  DexTrustOrigin origin = DexTrustOrigin.tofu,
}) => DexTrustPin(
  identity: 'aniyomi:com.example.ext',
  hash: hash,
  signers: signers ?? [signerA],
  code: code,
  origin: origin,
  pinnedAtMs: 1000,
);

void main() {
  group('fingerprint normalization', () {
    test('uppercase colon and space separators normalize', () {
      final raw = List.filled(32, 'AA').join(':');
      expect(normalizeFingerprint(raw), signerA);
      expect(normalizeFingerprint(' ${'AA ' * 32}'), signerA);
    });
    test('malformed values never normalize', () {
      expect(normalizeFingerprint(''), isNull);
      expect(normalizeFingerprint('xyz'), isNull);
      expect(normalizeFingerprint('aa' * 31), isNull);
      expect(normalizeFingerprint('gg' * 32), isNull);
    });
    test('IntegrityField distinguishes absent empty malformed valid', () {
      expect(IntegrityField.parse(null).malformed, isFalse);
      expect(IntegrityField.parse(null).value, isNull);
      expect(IntegrityField.parse('').value, isNull);
      // R52 review MEDIUM-2: present-but-empty is malformed, not absent.
      expect(IntegrityField.parse('').malformed, isTrue);
      expect(IntegrityField.parse('nope').malformed, isTrue);
      expect(IntegrityField.parse(42).malformed, isTrue);
      expect(IntegrityField.parse(signerA.toUpperCase()).value, signerA);
    });
  });

  group('evaluateDexInstall', () {
    test('H3 index signer match allows first install as indexVerified', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: apkV1Hash,
        signers: [signerA],
        code: 1,
        indexSigner: IntegrityField.valid(signerA),
      );
      expect(d.allowed, isTrue);
      expect(d.origin, DexTrustOrigin.indexVerified);
    });
    test('H1 index hash match allows first install', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: apkV1Hash,
        signers: const [],
        code: 1,
        indexHash: const IntegrityField.valid(apkV1Hash),
      );
      expect(d.allowed, isTrue);
      expect(d.origin, DexTrustOrigin.indexVerified);
    });
    test('H2 index hash mismatch hard rejects', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: apkV2Hash,
        signers: [signerA],
        code: 1,
        indexHash: const IntegrityField.valid(apkV1Hash),
      );
      expect(d.rejected, isTrue);
      expect(d.reason, DexTrustReason.hashMismatchIndex);
    });
    test('H4 index signer mismatch or unreadable signer hard rejects', () {
      for (final signers in [
        [signerB],
        <String>[],
      ]) {
        final d = evaluateDexInstall(
          pin: null,
          hash: apkV1Hash,
          signers: signers,
          code: 1,
          indexSigner: IntegrityField.valid(signerA),
        );
        expect(d.rejected, isTrue);
        expect(d.reason, DexTrustReason.indexSignerMismatch);
      }
    });
    test('T1 first install without index proof needs TOFU confirm', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: apkV1Hash,
        signers: [signerA],
        code: 1,
      );
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.firstInstall);
      expect(d.origin, DexTrustOrigin.tofu);
    });
    test('code zero first install still needs confirm', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: apkV1Hash,
        signers: [signerA],
        code: 0,
        indexSigner: IntegrityField.valid(signerA),
      );
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.firstInstall);
    });
    test('H5 update same signer allows silently', () {
      final d = evaluateDexInstall(
        pin: pin(),
        hash: apkV2Hash,
        signers: [signerA],
        code: 2,
      );
      expect(d.allowed, isTrue);
    });
    test('H6 signer changed needs confirm', () {
      final d = evaluateDexInstall(
        pin: pin(),
        hash: apkV2Hash,
        signers: [signerB],
        code: 2,
      );
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.signerChanged);
    });
    test('H11 multi-signer partial set change is signerChanged', () {
      final d = evaluateDexInstall(
        pin: pin(signers: [signerA, signerB]),
        hash: apkV2Hash,
        signers: [signerA, signerC],
        code: 2,
      );
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.signerChanged);
      final same = evaluateDexInstall(
        pin: pin(signers: [signerA, signerB]),
        hash: apkV2Hash,
        signers: [signerB, signerA],
        code: 2,
      );
      expect(same.allowed, isTrue);
    });
    test('H7 signer missing on update needs confirm', () {
      final d = evaluateDexInstall(
        pin: pin(),
        hash: apkV2Hash,
        signers: const [],
        code: 2,
      );
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.signerMissing);
    });
    test('signer appearing from unsigned pin needs index proof', () {
      final unsigned = pin(signers: const []);
      final noProof = evaluateDexInstall(
        pin: unsigned,
        hash: apkV2Hash,
        signers: [signerA],
        code: 2,
      );
      expect(noProof.needsConfirm, isTrue);
      expect(noProof.reason, DexTrustReason.signerChanged);
      final proof = evaluateDexInstall(
        pin: unsigned,
        hash: apkV2Hash,
        signers: [signerA],
        code: 2,
        indexSigner: IntegrityField.valid(signerA),
      );
      expect(proof.allowed, isTrue);
      expect(proof.origin, DexTrustOrigin.indexVerified);
    });
    test('unsigned update hash change needs confirm unless index hash', () {
      final unsigned = pin(signers: const []);
      final d = evaluateDexInstall(
        pin: unsigned,
        hash: apkV2Hash,
        signers: const [],
        code: 2,
      );
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.hashChangedUnsignedUpdate);
      final proof = evaluateDexInstall(
        pin: unsigned,
        hash: apkV2Hash,
        signers: const [],
        code: 2,
        indexHash: const IntegrityField.valid(apkV2Hash),
      );
      expect(proof.allowed, isTrue);
    });
    test('H8 same version different bytes hard rejects even same signer', () {
      final d = evaluateDexInstall(
        pin: pin(),
        hash: apkV2Hash,
        signers: [signerA],
        code: 1,
      );
      expect(d.rejected, isTrue);
      expect(d.reason, DexTrustReason.hashChangedSameVersion);
    });
    test('same version same bytes reinstall allows', () {
      final d = evaluateDexInstall(
        pin: pin(),
        hash: apkV1Hash,
        signers: [signerA],
        code: 1,
      );
      expect(d.allowed, isTrue);
    });
    test('identical bytes claiming newer version rejects', () {
      final d = evaluateDexInstall(
        pin: pin(),
        hash: apkV1Hash,
        signers: [signerA],
        code: 2,
      );
      expect(d.rejected, isTrue);
      expect(d.reason, DexTrustReason.versionMismatch);
    });
    test('T6 downgrade rejects even to previously pinned hash', () {
      final d = evaluateDexInstall(
        pin: pin(hash: apkV2Hash, code: 2),
        hash: apkV1Hash,
        signers: [signerA],
        code: 1,
      );
      expect(d.rejected, isTrue);
      expect(d.reason, DexTrustReason.downgrade);
    });
    test('update with unknown code rejects', () {
      final d = evaluateDexInstall(
        pin: pin(),
        hash: apkV2Hash,
        signers: [signerA],
        code: 0,
      );
      expect(d.rejected, isTrue);
      expect(d.reason, DexTrustReason.versionUnknown);
    });
    test('malformed integrity field rejects, never absent', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: apkV1Hash,
        signers: [signerA],
        code: 1,
        indexSigner: const IntegrityField.malformed(),
      );
      expect(d.rejected, isTrue);
      expect(d.reason, DexTrustReason.malformedIntegrityField);
    });
    test('unreadable and corrupt store fail closed', () {
      expect(
        evaluateDexInstall(
          pin: null,
          hash: null,
          signers: const [],
          code: 1,
          unreadable: true,
        ).rejected,
        isTrue,
      );
      final corrupt = evaluateDexInstall(
        pin: null,
        hash: apkV1Hash,
        signers: [signerA],
        code: 1,
        pinStoreCorrupt: true,
      );
      expect(corrupt.rejected, isTrue);
      expect(corrupt.reason, DexTrustReason.pinStoreCorrupt);
    });
    test('X6 index signer changed from pin does not overwrite pin', () {
      final d = evaluateDexInstall(
        pin: pin(),
        hash: apkV2Hash,
        signers: [signerB],
        code: 2,
        indexSigner: IntegrityField.valid(signerB),
      );
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.signerChanged);
    });
  });

  group('evaluateDexBoot', () {
    test('L1 legacy unpinned quarantines as needConfirm legacy', () {
      final d = evaluateDexBoot(pin: null, hash: apkV1Hash, signers: [signerA]);
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.legacyUnpinned);
      expect(d.origin, DexTrustOrigin.legacy);
    });
    test('exact pin match allows', () {
      final d = evaluateDexBoot(pin: pin(), hash: apkV1Hash, signers: [signerA]);
      expect(d.allowed, isTrue);
    });
    test('H9 swapped file hash mismatch quarantines', () {
      final d = evaluateDexBoot(pin: pin(), hash: apkV2Hash, signers: [signerA]);
      expect(d.needsConfirm, isTrue);
      expect(d.reason, DexTrustReason.hashMismatchPin);
    });
    test('boot signer missing or changed quarantines', () {
      expect(
        evaluateDexBoot(pin: pin(), hash: apkV1Hash, signers: const []).reason,
        DexTrustReason.signerMissing,
      );
      expect(
        evaluateDexBoot(pin: pin(), hash: apkV1Hash, signers: [signerB]).reason,
        DexTrustReason.signerChanged,
      );
    });
    test('boot unreadable rejects and corrupt quarantines all', () {
      expect(
        evaluateDexBoot(pin: pin(), hash: null, signers: const [], unreadable: true)
            .rejected,
        isTrue,
      );
      final corrupt = evaluateDexBoot(
        pin: pin(),
        hash: apkV1Hash,
        signers: [signerA],
        pinStoreCorrupt: true,
      );
      expect(corrupt.needsConfirm, isTrue);
      expect(corrupt.reason, DexTrustReason.pinStoreCorrupt);
    });
  });

  group('identity safety', () {
    test('traversal and separators are unsafe', () {
      expect(isSafeDexIdentityPart('com.example.ext'), isTrue);
      expect(isSafeDexIdentityPart('../evil'), isFalse);
      expect(isSafeDexIdentityPart('a/b'), isFalse);
      expect(isSafeDexIdentityPart('a..b'), isFalse);
      expect(isSafeDexIdentityPart(''), isFalse);
    });
    test('cloudstream identity includes repo tag, legacy untagged', () {
      expect(
        cloudStreamIdentity('Plugin@3@repoTag.cs3'),
        'cloudstream:repoTag:Plugin',
      );
      expect(cloudStreamIdentity('Plugin.cs3'), 'cloudstream:legacy:Plugin');
      expect(
        cloudStreamIdentity('Plugin@3.cs3'),
        'cloudstream:legacy:Plugin',
      );
    });
  });

  group('index parsing carries integrity fields', () {
    test('X1 modern index.json signingKey carried normalized', () {
      final entries = MihonRepo.parseIndex(
        jsonEncode({
          'name': 'Repo',
          'signingKey': signerA.toUpperCase(),
          'extensionList': {
            'extensions': [
              {
                'name': 'Ext',
                'packageName': 'com.example.ext',
                'versionCode': 1,
                'versionName': '1.0',
                'resources': {'apkUrl': 'https://example.com/ext.apk'},
                'sources': [],
              },
            ],
          },
        }),
        repoBaseUrl: const RepoUrl('https://example.com'),
      );
      expect(entries, hasLength(1));
      expect(entries.single.signingKey.value, signerA);
      expect(entries.single.signingKey.malformed, isFalse);
    });
    test('X4 malformed signingKey stays malformed on entry', () {
      final entries = MihonRepo.parseIndex(
        jsonEncode({
          'name': 'Repo',
          'signingKey': 'not-a-fingerprint',
          'extensionList': {
            'extensions': [
              {
                'name': 'Ext',
                'packageName': 'com.example.ext',
                'versionCode': 1,
                'resources': {'apkUrl': 'https://example.com/ext.apk'},
                'sources': [],
              },
            ],
          },
        }),
        repoBaseUrl: const RepoUrl('https://example.com'),
      );
      expect(entries.single.signingKey.malformed, isTrue);
      expect(entries.single.signingKey.value, isNull);
    });
    test('X3 legacy index has absent integrity, not empty match', () {
      final entries = MihonRepo.parseIndex(
        jsonEncode([
          {
            'name': 'Ext',
            'pkg': 'com.example.ext',
            'apk': 'ext.apk',
            'lang': 'en',
            'code': 1,
            'version': '1.0',
            'nsfw': 0,
            'sources': [],
          },
        ]),
        repoBaseUrl: const RepoUrl('https://example.com'),
      );
      expect(entries.single.signingKey.value, isNull);
      expect(entries.single.signingKey.malformed, isFalse);
      expect(entries.single.apkHash.value, isNull);
    });
    test('X5 cloudstream meta integrity hash retained or malformed', () {
      final withHash = CsPluginMeta.fromMap({
        'internalName': 'Plugin',
        'name': 'Plugin',
        'version': 1,
        'url': 'https://example.com/plugin.cs3',
        'integrityHash': apkV1Hash,
      });
      expect(withHash.integrityHash.value, apkV1Hash);
      final malformed = CsPluginMeta.fromMap({
        'internalName': 'Plugin',
        'name': 'Plugin',
        'version': 1,
        'url': 'https://example.com/plugin.cs3',
        'integrityHash': 'bogus',
      });
      expect(malformed.integrityHash.malformed, isTrue);
      final absent = CsPluginMeta.fromMap({
        'internalName': 'Plugin',
        'name': 'Plugin',
        'version': 1,
        'url': 'https://example.com/plugin.cs3',
      });
      expect(absent.integrityHash.value, isNull);
      expect(absent.integrityHash.malformed, isFalse);
    });
  });

  group('staged verification and boot dirs', () {
    late Directory dir;
    late DexTrustPinStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('dex_gate_test_');
      Hive.init(dir.path);
      final box = await Hive.openBox<dynamic>(
        'dex_gate_test_${DateTime.now().microsecondsSinceEpoch}',
      );
      store = DexTrustPinStore(
        box: box,
        mirrorFile: File('${dir.path}/dex_trust_pins.json'),
        clock: FakeClock(DateTime.fromMillisecondsSinceEpoch(4242)),
      );
      DexQuarantine.debugReset();
    });
    tearDown(() async {
      DexQuarantine.debugReset();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Future<File> write(String name, List<int> bytes) async {
      final f = File('${dir.path}/$name');
      await f.writeAsBytes(bytes, flush: true);
      return f;
    }

    ApkTrustInfo info(String pkg, int code, List<String> signers) =>
        ApkTrustInfo(
          packageName: pkg,
          code: code,
          signers: signers,
          permissions: const ['android.permission.INTERNET'],
        );

    test('T2 TOFU accepted pins tofu with fake clock', () async {
      final staging = await write('staging.apk.part', apkV1);
      DexTrustChallenge? seen;
      final result = await verifyStagedApk(
        ecosystem: DexEcosystem.aniyomi,
        pkg: 'com.example.ext',
        displayName: 'Ext',
        entryCode: 1,
        signingKey: const IntegrityField.absent(),
        apkHash: const IntegrityField.absent(),
        staging: staging,
        store: store,
        confirm: (c) async {
          seen = c;
          return true;
        },
        trustInfoFetcher: (_) async => info('com.example.ext', 1, [signerA]),
      );
      expect(seen?.reason, DexTrustReason.firstInstall);
      expect(result.hash, apkV1Hash);
      expect(result.origin, DexTrustOrigin.tofu);
      expect(result.pinnedAtMs, 4242);
    });

    test('T3 TOFU declined or no callback refuses, no pin written', () async {
      final staging = await write('staging.apk.part', apkV1);
      await expectLater(
        verifyStagedApk(
          ecosystem: DexEcosystem.aniyomi,
          pkg: 'com.example.ext',
          displayName: 'Ext',
          entryCode: 1,
          signingKey: const IntegrityField.absent(),
          apkHash: const IntegrityField.absent(),
          staging: staging,
          store: store,
          confirm: (_) async => false,
          trustInfoFetcher: (_) async => info('com.example.ext', 1, [signerA]),
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      await expectLater(
        verifyStagedApk(
          ecosystem: DexEcosystem.aniyomi,
          pkg: 'com.example.ext',
          displayName: 'Ext',
          entryCode: 1,
          signingKey: const IntegrityField.absent(),
          apkHash: const IntegrityField.absent(),
          staging: staging,
          store: store,
          trustInfoFetcher: (_) async => info('com.example.ext', 1, [signerA]),
        ),
        throwsA(isA<DexTrustRefused>()),
      );
      expect(await store.pinFor('aniyomi:com.example.ext'), isNull);
    });

    test('index signer match needs no dialog', () async {
      final staging = await write('staging.apk.part', apkV1);
      var dialogs = 0;
      final result = await verifyStagedApk(
        ecosystem: DexEcosystem.mihon,
        pkg: 'com.example.ext',
        displayName: 'Ext',
        entryCode: 1,
        signingKey: IntegrityField.valid(signerA),
        apkHash: const IntegrityField.absent(),
        staging: staging,
        store: store,
        confirm: (_) async {
          dialogs++;
          return false;
        },
        trustInfoFetcher: (_) async => info('com.example.ext', 1, [signerA]),
      );
      expect(dialogs, 0);
      expect(result.origin, DexTrustOrigin.indexVerified);
    });

    test('F1 non-zip truncated and empty staged files refuse', () async {
      for (final bytes in [
        <int>[1, 2, 3, 4, 5],
        <int>[0x50, 0x4B],
        <int>[],
      ]) {
        final staging = await write('staging.apk.part', bytes);
        await expectLater(
          verifyStagedApk(
            ecosystem: DexEcosystem.aniyomi,
            pkg: 'com.example.ext',
            displayName: 'Ext',
            entryCode: 1,
            signingKey: const IntegrityField.absent(),
            apkHash: const IntegrityField.absent(),
            staging: staging,
            store: store,
            confirm: (_) async => true,
            trustInfoFetcher: (_) async =>
                info('com.example.ext', 1, [signerA]),
          ),
          throwsA(isA<DexTrustRefused>()),
        );
      }
    });

    test('package mismatch and version mismatch refuse', () async {
      final staging = await write('staging.apk.part', apkV1);
      await expectLater(
        verifyStagedApk(
          ecosystem: DexEcosystem.aniyomi,
          pkg: 'com.example.ext',
          displayName: 'Ext',
          entryCode: 1,
          signingKey: const IntegrityField.absent(),
          apkHash: const IntegrityField.absent(),
          staging: staging,
          store: store,
          confirm: (_) async => true,
          trustInfoFetcher: (_) async => info('com.other.ext', 1, [signerA]),
        ),
        throwsA(
          predicate<DexTrustRefused>(
            (e) => e.reason == DexTrustReason.packageMismatch,
          ),
        ),
      );
      await expectLater(
        verifyStagedApk(
          ecosystem: DexEcosystem.aniyomi,
          pkg: 'com.example.ext',
          displayName: 'Ext',
          entryCode: 1,
          signingKey: const IntegrityField.absent(),
          apkHash: const IntegrityField.absent(),
          staging: staging,
          store: store,
          confirm: (_) async => true,
          trustInfoFetcher: (_) async => info('com.example.ext', 9, [signerA]),
        ),
        throwsA(
          predicate<DexTrustRefused>(
            (e) => e.reason == DexTrustReason.versionMismatch,
          ),
        ),
      );
    });

    test('trust info fetcher throwing fails closed when required', () async {
      final staging = await write('staging.apk.part', apkV1);
      await expectLater(
        verifyStagedApk(
          ecosystem: DexEcosystem.aniyomi,
          pkg: 'com.example.ext',
          displayName: 'Ext',
          entryCode: 1,
          signingKey: const IntegrityField.absent(),
          apkHash: const IntegrityField.absent(),
          staging: staging,
          store: store,
          confirm: (_) async => true,
          trustInfoFetcher: (_) async => throw StateError('boom'),
          requireTrustInfo: true,
        ),
        throwsA(isA<DexTrustRefused>()),
      );
    });

    test('cs3 update hash change needs confirm, index hash allows', () async {
      await store.putPin(
        const DexTrustPin(
          identity: 'cloudstream:legacy:Plugin',
          hash: apkV1Hash,
          signers: [],
          code: 1,
          origin: DexTrustOrigin.tofu,
          pinnedAtMs: 1,
        ),
      );
      final staging = await write('plugin.cs3.part', apkV2);
      await expectLater(
        verifyStagedCs3(
          identity: 'cloudstream:legacy:Plugin',
          displayName: 'Plugin',
          version: 2,
          indexHash: const IntegrityField.absent(),
          staging: staging,
          store: store,
        ),
        throwsA(
          predicate<DexTrustRefused>(
            (e) => e.reason == DexTrustReason.hashChangedUnsignedUpdate,
          ),
        ),
      );
      final ok = await verifyStagedCs3(
        identity: 'cloudstream:legacy:Plugin',
        displayName: 'Plugin',
        version: 2,
        indexHash: const IntegrityField.valid(apkV2Hash),
        staging: staging,
        store: store,
      );
      expect(ok.origin, DexTrustOrigin.indexVerified);
    });

    test('swap keeps backup and restore brings old bytes back', () async {
      final finalFile = await write('com.example.ext.apk', apkV1);
      final staging = await write('com.example.ext.apk.part', apkV2);
      final backup = await swapStagedIntoPlace(staging, finalFile);
      expect(await finalFile.readAsBytes(), apkV2);
      expect(backup, isNotNull);
      await restoreAfterFailedLoad(finalFile, backup);
      expect(await finalFile.readAsBytes(), apkV1);
    });

    test('L1/L4 boot: pinned loads, legacy quarantines, no silent pin',
        () async {
      final extDir = Directory('${dir.path}/aniyomi')..createSync();
      await File('${extDir.path}/com.example.ext.apk').writeAsBytes(apkV1);
      await File('${extDir.path}/com.legacy.ext.apk').writeAsBytes(apkV2);
      await store.putPin(pin());
      final verified = await verifyInstalledApkDir(
        ecosystem: DexEcosystem.aniyomi,
        dir: extDir,
        store: store,
        trustInfoFetcher: (path) async => info(
          path.contains('legacy') ? 'com.legacy.ext' : 'com.example.ext',
          1,
          [signerA],
        ),
      );
      expect(verified.map((f) => f.path.split('/').last), [
        'com.example.ext.apk',
      ]);
      final quarantine = DexQuarantine.entriesFor(DexEcosystem.aniyomi);
      expect(quarantine, hasLength(1));
      expect(quarantine.single.reason, DexTrustReason.legacyUnpinned);
      expect(await store.pinFor('aniyomi:com.legacy.ext'), isNull);
      // L5: second boot still quarantines.
      DexQuarantine.debugReset();
      final again = await verifyInstalledApkDir(
        ecosystem: DexEcosystem.aniyomi,
        dir: extDir,
        store: store,
        trustInfoFetcher: (path) async => info(
          path.contains('legacy') ? 'com.legacy.ext' : 'com.example.ext',
          1,
          [signerA],
        ),
      );
      expect(again, hasLength(1));
      expect(DexQuarantine.entriesFor(DexEcosystem.aniyomi), hasLength(1));
    });

    test('C1 swapped same-size file with restored mtime detected', () async {
      final extDir = Directory('${dir.path}/aniyomi')..createSync();
      final file = File('${extDir.path}/com.example.ext.apk');
      await file.writeAsBytes(apkV1);
      await store.putPin(pin());
      final mtime = file.lastModifiedSync();
      // Same length, different bytes, mtime restored: only rehashing sees it.
      await file.writeAsBytes(apkV2);
      file.setLastModifiedSync(mtime);
      final verified = await verifyInstalledApkDir(
        ecosystem: DexEcosystem.aniyomi,
        dir: extDir,
        store: store,
        trustInfoFetcher: (_) async => info('com.example.ext', 1, [signerA]),
      );
      expect(verified, isEmpty);
      expect(
        DexQuarantine.entriesFor(DexEcosystem.aniyomi).single.reason,
        DexTrustReason.hashMismatchPin,
      );
    });

    test('crash recovery restores pinned .bak when final is wrong', () async {
      final extDir = Directory('${dir.path}/aniyomi')..createSync();
      await File('${extDir.path}/com.example.ext.apk').writeAsBytes(apkV2);
      await File('${extDir.path}/com.example.ext.apk.bak').writeAsBytes(apkV1);
      await store.putPin(pin());
      final verified = await verifyInstalledApkDir(
        ecosystem: DexEcosystem.aniyomi,
        dir: extDir,
        store: store,
        trustInfoFetcher: (_) async => info('com.example.ext', 1, [signerA]),
      );
      expect(verified, hasLength(1));
      expect(
        await File('${extDir.path}/com.example.ext.apk').readAsBytes(),
        apkV1,
      );
    });

    test('cs3 boot legacy quarantines, pinned loads', () async {
      final csDir = Directory('${dir.path}/cs3')..createSync();
      await File('${csDir.path}/Plugin@1@tag.cs3').writeAsBytes(apkV1);
      await File('${csDir.path}/Other@1@tag.cs3').writeAsBytes(apkV2);
      await store.putPin(
        const DexTrustPin(
          identity: 'cloudstream:tag:Plugin',
          hash: apkV1Hash,
          signers: [],
          code: 1,
          origin: DexTrustOrigin.tofu,
          pinnedAtMs: 1,
        ),
      );
      final verified = await verifyInstalledCs3Dir(dir: csDir, store: store);
      expect(verified.map((f) => f.path.split('/').last), ['Plugin@1@tag.cs3']);
      expect(
        DexQuarantine.entriesFor(DexEcosystem.cloudstream).single.reason,
        DexTrustReason.legacyUnpinned,
      );
    });

    test('pin mirror written atomically with identity hash signers', () async {
      await store.putPin(pin());
      final mirror = File('${dir.path}/dex_trust_pins.json');
      final decoded = jsonDecode(await mirror.readAsString()) as Map;
      final pins = decoded['pins'] as Map;
      final entry = pins['aniyomi:com.example.ext'] as Map;
      expect(entry['hash'], apkV1Hash);
      expect(entry['signers'], [signerA]);
      expect(File('${mirror.path}.tmp').existsSync(), isFalse);
    });

    test('F3 corrupt pin record quarantines all, explicit pin recovers one',
        () async {
      final box = await Hive.openBox<dynamic>(
        'dex_gate_corrupt_${DateTime.now().microsecondsSinceEpoch}',
      );
      await box.put('aniyomi:com.example.ext', {'hash': 'bogus'});
      final corruptStore = DexTrustPinStore(
        box: box,
        mirrorFile: File('${dir.path}/corrupt_mirror.json'),
      );
      await corruptStore.ensureLoaded();
      expect(corruptStore.corrupt, isTrue);
      final extDir = Directory('${dir.path}/aniyomi')..createSync();
      await File('${extDir.path}/com.example.ext.apk').writeAsBytes(apkV1);
      final verified = await verifyInstalledApkDir(
        ecosystem: DexEcosystem.aniyomi,
        dir: extDir,
        store: corruptStore,
        trustInfoFetcher: (_) async => info('com.example.ext', 1, [signerA]),
      );
      expect(verified, isEmpty);
      expect(
        DexQuarantine.entriesFor(DexEcosystem.aniyomi).single.reason,
        DexTrustReason.pinStoreCorrupt,
      );
      // Explicit confirmation starts a fresh store with only that pin.
      await corruptStore.putPin(pin(origin: DexTrustOrigin.legacy));
      expect(corruptStore.corrupt, isFalse);
      expect(await corruptStore.allPins(), hasLength(1));
    });

    test('observability verdict log carries only ecosystem and reason', () {
      final source = File('lib/core/dexgate/dex_trust.dart').readAsStringSync();
      final start = source.indexOf('void logDexTrustVerdict');
      final body = source.substring(start);
      expect(body, contains('ecosystem.name'));
      expect(body, contains('reason.name'));
      expect(body, isNot(contains('http')));
      expect(body, isNot(contains('identity')));
      expect(body, isNot(contains('hash')));
    });

    test('per-identity lock serializes same identity only', () async {
      final order = <String>[];
      final first = DexTrustLocks.run('id', () async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        order.add('first');
      });
      final second = DexTrustLocks.run('id', () async {
        order.add('second');
      });
      await Future.wait([first, second]);
      expect(order, ['first', 'second']);
    });
  });
}
