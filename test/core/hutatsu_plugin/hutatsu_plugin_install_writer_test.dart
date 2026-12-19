import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hutatsu_plugin/'
    'hutatsu_plugin.dart';

const _profileA = 'owner-a:default';
const _profileB = 'owner-b:default';

String _manifestJson({
  required String entrySha256,
  String id = 'contoh.resmi',
  bool nsfw = false,
  String version = '1.0.0',
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'id': id,
    'name': 'Contoh $id',
    'version': version,
    'kind': 'extension',
    'capabilities': ['catalogProvide', 'networkFetch'],
    'entry': 'https://plugins.example.com/entry.json',
    'artifact': 'https://cdn.example.com/plugin.zip',
    'sha256': hutatsuPluginSha256Hex(
      utf8.encode('artefak-$id-$version'),
    ),
    'entrySha256': entrySha256,
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
  });
}

String _entryJson({String runtime = 'declarative'}) {
  return jsonEncode({
    'schemaVersion': 1,
    'runtime': runtime,
    'hooks': {
      'catalogProvide': {
        'endpoint':
            'https://plugins.example.com/catalog'
                '?page={page}',
      },
    },
  });
}

HutatsuInstallWriteRequest _request({
  String id = 'contoh.resmi',
  bool nsfw = false,
  String version = '1.0.0',
  String runtime = 'declarative',
  String? pin,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  bool enabled = true,
  bool consent = true,
  bool selected = false,
  int? quarantineUntil,
}) {
  final entryBytes = utf8.encode(
    _entryJson(runtime: runtime),
  );
  final manifestBytes = utf8.encode(
    _manifestJson(
      entrySha256: hutatsuPluginSha256Hex(entryBytes),
      id: id,
      nsfw: nsfw,
      version: version,
    ),
  );
  final manifest = hutatsuPluginParseManifest(
    utf8.decode(manifestBytes),
  ).manifest!;
  return HutatsuInstallWriteRequest(
    manifestBytes: manifestBytes,
    entryBytes: entryBytes,
    entrySha256Pin:
        pin ?? hutatsuPluginSha256Hex(entryBytes),
    provenance: provenance,
    enabledForProfile: enabled,
    consentBinding: consent
        ? HutatsuPluginConsentBinding.fromManifest(
            manifest,
          )
        : null,
    communityExplicitlySelected: selected,
    quarantineUntilWallClockMs: quarantineUntil,
  );
}

class _FailingStore extends HutatsuInstalledRecordStore {
  _FailingStore(
    super.box, {
    required super.profileKeyProvider,
  });

  @override
  Future<bool> putAtomically(
    String pluginId,
    HutatsuManagedInstalledEntry entry, {
    bool Function()? commitGuard,
  }) async {
    throw StateError('disk penuh');
  }
}

void main() {
  late Directory tempDir;
  late Box<String> box;
  String? profileKey = _profileA;
  var isKids = false;
  var isIncognito = false;
  var identityLoaded = true;
  var adultToggle = false;
  var contextCalls = 0;
  var flipAfterCalls = -1;

  HutatsuPluginGateContext context() {
    contextCalls++;
    final flipped =
        flipAfterCalls >= 0 && contextCalls > flipAfterCalls;
    return HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids || flipped,
      isIncognito: isIncognito,
      adultToggle18: adultToggle,
      currentAppVersion: '2.3.7',
      approvedCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
    );
  }

  HutatsuInstalledRecordStore store() {
    return HutatsuInstalledRecordStore(
      box,
      profileKeyProvider: () => profileKey,
    );
  }

  HutatsuInstallStoreWriter writer([
    HutatsuInstalledRecordStore? s,
  ]) {
    return HutatsuInstallStoreWriter(
      store: s ?? store(),
      contextProvider: context,
      profileKeyProvider: () => profileKey,
    );
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'hutatsu_install_writer_',
    );
    Hive.init(tempDir.path);
    box = await Hive.openBox<String>(
      'test_install_writer',
    );
    profileKey = _profileA;
    isKids = false;
    isIncognito = false;
    identityLoaded = true;
    adultToggle = false;
    contextCalls = 0;
    flipAfterCalls = -1;
  });

  tearDown(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  group('penulis store install produksi', () {
    test(
        'resmi terpasang atomik tampil lewat loader, '
        'tanpa kunci staging tersisa', () async {
      final s = store();
      final result = await writer(s).install(_request());
      expect(result.isInstalled, isTrue);
      expect(result.pluginId, 'contoh.resmi');
      expect(box.keys, ['contoh.resmi']);
      final load = await HutatsuDeclarativeRecordLoader(
        source: s.source,
        contextProvider: context,
      ).load();
      expect(load.records, hasLength(1));
      expect(
        load.records.single.enabledForProfile,
        isTrue,
      );
      expect(
        load.records.single.consentBinding,
        isNotNull,
      );
    });

    test(
        'pin tidak cocok ditolak sebelum parse dan '
        'record lama yang bagus utuh', () async {
      final s = store();
      await writer(s).install(_request());
      final bad = await writer(s).install(
        _request(
          version: '2.0.0',
          pin: hutatsuPluginSha256Hex(
            utf8.encode('lain'),
          ),
        ),
      );
      expect(
        bad.decision,
        HutatsuInstallWriteDecision.rejectedPin,
      );
      expect(bad.isInstalled, isFalse);
      final raw = await s.loadRecords();
      expect(raw, hasLength(1));
      expect(
        hutatsuPluginParseManifest(
          utf8.decode(raw.single.manifestBytes),
        ).manifest!.version,
        '1.0.0',
      );
    });

    test(
        'runtime arbitrer ditolak utuh, tidak '
        'tersimpan', () async {
      for (final runtime in [
        'javascript',
        'dart',
        'native',
        'dex',
      ]) {
        final result = await writer().install(
          _request(runtime: runtime),
        );
        expect(
          result.decision,
          HutatsuInstallWriteDecision.rejectedEntry,
          reason: runtime,
        );
      }
      expect(box.isEmpty, isTrue);
    });

    test(
        'gate Kids/incognito/identitas/kunci profil '
        'fail-closed', () async {
      isKids = true;
      expect(
        (await writer().install(_request())).decision,
        HutatsuInstallWriteDecision.blockedGate,
      );
      isKids = false;
      isIncognito = true;
      expect(
        (await writer().install(_request())).decision,
        HutatsuInstallWriteDecision.blockedGate,
      );
      isIncognito = false;
      identityLoaded = false;
      expect(
        (await writer().install(_request())).decision,
        HutatsuInstallWriteDecision.blockedGate,
      );
      identityLoaded = true;
      profileKey = null;
      expect(
        (await writer().install(_request())).decision,
        HutatsuInstallWriteDecision.blockedGate,
      );
      expect(box.isEmpty, isTrue);
    });

    test('NSFW butuh toggle 18+ eksplisit', () async {
      expect(
        (await writer().install(_request(nsfw: true)))
            .decision,
        HutatsuInstallWriteDecision.rejectedNsfw,
      );
      expect(box.isEmpty, isTrue);
      adultToggle = true;
      expect(
        (await writer().install(_request(nsfw: true)))
            .isInstalled,
        isTrue,
      );
    });

    test(
        'komunitas wajib eksplisit + karantina, '
        'berlabel belum terverifikasi', () async {
      const community =
          HutatsuExtensionProvenance.communityUnverified;
      expect(
        (await writer().install(
          _request(provenance: community),
        ))
            .decision,
        HutatsuInstallWriteDecision.rejectedCommunity,
      );
      expect(
        (await writer().install(
          _request(
            provenance: community,
            selected: true,
          ),
        ))
            .decision,
        HutatsuInstallWriteDecision.rejectedCommunity,
      );
      final ok = await writer().install(
        _request(
          provenance: community,
          selected: true,
          quarantineUntil: 9999999999999,
        ),
      );
      expect(ok.isInstalled, isTrue);
      final raw = await store().loadRecords();
      expect(raw.single.provenance, community);
      expect(
        raw.single.communityExplicitlySelected,
        isTrue,
      );
      expect(
        raw.single.quarantineUntilWallClockMs,
        9999999999999,
      );
    });

    test(
        'kemampuan sensitif tanpa consent ditolak',
        () async {
      final result = await writer().install(
        _request(consent: false),
      );
      expect(
        result.decision,
        HutatsuInstallWriteDecision.rejectedManifest,
      );
      expect(box.isEmpty, isTrue);
    });

    test(
        'scope profil: update profil lain tidak '
        'menimpa persetujuan, uninstall per profil',
        () async {
      final s = store();
      final w = writer(s);
      await w.install(_request());
      profileKey = _profileB;
      var raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
      expect(raw.single.consentBinding, isNull);
      await w.install(_request(version: '2.0.0'));
      profileKey = _profileA;
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isTrue);
      profileKey = _profileB;
      expect(await w.uninstall('contoh.resmi'), isTrue);
      expect(box.keys, ['contoh.resmi']);
      profileKey = _profileA;
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isTrue);
      expect(await w.uninstall('contoh.resmi'), isTrue);
      expect(box.isEmpty, isTrue);
    });

    test(
        'kegagalan tulis tidak mengklaim terpasang '
        'dan record lama utuh', () async {
      final s = store();
      await writer(s).install(_request());
      final failing = _FailingStore(
        box,
        profileKeyProvider: () => profileKey,
      );
      final result = await writer(failing).install(
        _request(version: '2.0.0'),
      );
      expect(
        result.decision,
        HutatsuInstallWriteDecision.writeFailed,
      );
      expect(result.isInstalled, isFalse);
      final raw = await s.loadRecords();
      expect(
        hutatsuPluginParseManifest(
          utf8.decode(raw.single.manifestBytes),
        ).manifest!.version,
        '1.0.0',
      );
    });

    test(
        'flip Kids tepat sebelum commit membatalkan '
        'tanpa merusak record lama/staging',
        () async {
      final s = store();
      await writer(s).install(_request());
      contextCalls = 0;
      flipAfterCalls = 1;
      final result = await writer(s).install(
        _request(version: '2.0.0'),
      );
      expect(
        result.decision,
        HutatsuInstallWriteDecision.blockedGate,
      );
      expect(box.keys, ['contoh.resmi']);
      flipAfterCalls = -1;
      final raw = await s.loadRecords();
      expect(
        hutatsuPluginParseManifest(
          utf8.decode(raw.single.manifestBytes),
        ).manifest!.version,
        '1.0.0',
      );
      expect(raw.single.enabledForProfile, isTrue);
    });

    test(
        'purge ganti profil/logout/flip/hapus profil',
        () async {
      final s = store();
      final w = writer(s);
      await w.install(_request());
      profileKey = _profileB;
      await w.install(_request());
      await w.purgeForProfileSwitch(_profileA);
      profileKey = _profileA;
      var raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
      expect(raw.single.consentBinding, isNull);
      profileKey = _profileB;
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isTrue);
      await w.purgeForGateFlip();
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
      await w.install(_request());
      await w.purgeForLogout();
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
      expect(raw.single.consentBinding, isNull);
      await w.install(_request());
      await s.forgetProfile(_profileB);
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
    });

    test(
        'karantina lampau ditolak; provenance flip '
        'tidak menghidupkan pilihan lama', () async {
      const community =
          HutatsuExtensionProvenance.communityUnverified;
      expect(
        (await writer().install(
          _request(
            provenance: community,
            selected: true,
            quarantineUntil: 1000,
          ),
        ))
            .decision,
        HutatsuInstallWriteDecision.rejectedCommunity,
      );
      final s = store();
      final w = writer(s);
      await w.install(
        _request(
          provenance: community,
          selected: true,
          quarantineUntil: 9999999999999,
        ),
      );
      profileKey = _profileB;
      await w.install(_request());
      profileKey = _profileA;
      var raw = await s.loadRecords();
      expect(
        raw.single.communityExplicitlySelected,
        isFalse,
      );
      expect(raw.single.consentBinding, isNull);
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isTrue);
    });
  });
}
