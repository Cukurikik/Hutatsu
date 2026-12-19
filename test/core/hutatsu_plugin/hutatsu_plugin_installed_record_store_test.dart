import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/hutatsu_plugin/'
    'hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/'
    'declarative_extension_hub_wiring.dart';

const _profileA = 'owner-a:default';
const _profileB = 'owner-b:default';

String _manifestJson({
  required String entrySha256,
  String id = 'contoh.resmi',
  bool nsfw = false,
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'id': id,
    'name': 'Contoh $id',
    'version': '1.0.0',
    'kind': 'extension',
    'capabilities': ['catalogProvide', 'networkFetch'],
    'entry': 'https://plugins.example.com/entry.json',
    'artifact': 'https://cdn.example.com/plugin.zip',
    'sha256': hutatsuPluginSha256Hex(
      utf8.encode('artefak-$id'),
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

HutatsuManagedInstalledEntry _entry({
  String id = 'contoh.resmi',
  bool nsfw = false,
  String runtime = 'declarative',
  String? pin,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  Set<String> enabled = const {_profileA},
  Set<String> selected = const {},
  bool consentForA = true,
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
    ),
  );
  final manifest = hutatsuPluginParseManifest(
    utf8.decode(manifestBytes),
  ).manifest!;
  return HutatsuManagedInstalledEntry(
    manifestBytes: manifestBytes,
    entryBytes: entryBytes,
    entrySha256Pin:
        pin ?? hutatsuPluginSha256Hex(entryBytes),
    provenance: provenance,
    enabledProfileKeys: enabled,
    communitySelectedProfileKeys: selected,
    consentBindingsByProfile: consentForA
        ? {
            _profileA:
                HutatsuPluginConsentBinding.fromManifest(
              manifest,
            ),
          }
        : const {},
    quarantineUntilWallClockMs: quarantineUntil,
  );
}

HutatsuPluginGateContext _context({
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
  );
}

void main() {
  late Directory tempDir;
  late Box<String> box;
  String? profileKey = _profileA;
  var profileKeyThrows = false;

  HutatsuInstalledRecordStore store() {
    return HutatsuInstalledRecordStore(
      box,
      profileKeyProvider: () {
        if (profileKeyThrows) {
          throw StateError('profil tidak terbaca');
        }
        return profileKey;
      },
    );
  }

  Future<HutatsuDeclarativeRecordLoadResult> loadVia(
    HutatsuInstalledRecordStore s, {
    HutatsuPluginGateContext? context,
  }) {
    return HutatsuDeclarativeRecordLoader(
      source: s.source,
      contextProvider: () => context ?? _context(),
    ).load();
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'hutatsu_managed_records_',
    );
    Hive.init(tempDir.path);
    box = await Hive.openBox<String>(
      'test_managed_extensions',
    );
    profileKey = _profileA;
    profileKeyThrows = false;
  });

  tearDown(() async {
    await sl.reset();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  group('store record terpasang ekstensi terkelola', () {
    test(
        'record resmi tersimpan tampil lewat loader '
        'produksi, tidak lagi kosong', () async {
      final s = store();
      await s.put('contoh.resmi', _entry());
      final result = await loadVia(s);
      expect(
        result.phase,
        HutatsuDeclarativeRecordLoadPhase.ready,
      );
      expect(result.records, hasLength(1));
      final record = result.records.single;
      expect(record.manifest.id, 'contoh.resmi');
      expect(
        record.provenance,
        HutatsuExtensionProvenance.official,
      );
      expect(record.enabledForProfile, isTrue);
      expect(record.consentBinding, isNotNull);
      expect(result.dropped, isEmpty);
    });

    test(
        'persetujuan per kunci profil: profil lain '
        'dan kunci tak diketahui tidak mewarisi',
        () async {
      final s = store();
      await s.put('contoh.resmi', _entry());

      profileKey = _profileB;
      var raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
      expect(raw.single.consentBinding, isNull);
      expect(
        raw.single.communityExplicitlySelected,
        isFalse,
      );

      profileKey = null;
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
      expect(raw.single.consentBinding, isNull);

      profileKeyThrows = true;
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
      expect(raw.single.consentBinding, isNull);
    });

    test(
        'sumber DI hub membaca store terdaftar '
        'sampai entri hub', () async {
      final s = store();
      await s.put('contoh.resmi', _entry());
      sl.registerSingleton<HutatsuInstalledRecordStore>(
        s,
      );
      sl.registerSingleton<HutatsuInstalledRecordsSource>(
        s.source,
      );
      final route = HutatsuDeclarativeHubRoute(
        recordsLoader: declarativeHubRecordsLoader(
          contextProvider: _context,
        ),
        contextProvider: _context,
        wallClockMs: () => 1000,
      );
      final state = await route.loadEntries();
      expect(
        state.phase,
        HutatsuDeclarativeHubPhase.ready,
      );
      expect(state.entries, hasLength(1));
      expect(
        state.entries.single.record.manifest.id,
        'contoh.resmi',
      );
    });

    test(
        'komunitas eksplisit berlabel belum '
        'terverifikasi + karantina diteruskan; '
        'non-eksplisit dibuang loader', () async {
      final s = store();
      await s.put(
        'contoh.komunitas',
        _entry(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          selected: const {_profileA},
          quarantineUntil: 9999999999999,
        ),
      );
      await s.put(
        'contoh.diam',
        _entry(
          id: 'contoh.diam',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
        ),
      );
      final result = await loadVia(s);
      expect(result.records, hasLength(1));
      final record = result.records.single;
      expect(record.manifest.id, 'contoh.komunitas');
      expect(
        record.provenance,
        HutatsuExtensionProvenance.communityUnverified,
      );
      expect(
        record.communityExplicitlySelected,
        isTrue,
      );
      expect(
        record.quarantineUntilWallClockMs,
        9999999999999,
      );
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop
                .communityNotExplicit],
        1,
      );
    });

    test(
        'gate Kids/incognito/identitas memblokir '
        'sebelum record tampil; NSFW butuh toggle',
        () async {
      final s = store();
      await s.put('contoh.resmi', _entry());
      await s.put(
        'contoh.dewasa',
        _entry(id: 'contoh.dewasa', nsfw: true),
      );
      for (final context in [
        _context(isKids: true),
        _context(isIncognito: true),
        _context(identityLoaded: false),
      ]) {
        final blocked = await loadVia(
          s,
          context: context,
        );
        expect(
          blocked.phase,
          HutatsuDeclarativeRecordLoadPhase.blocked,
        );
        expect(blocked.records, isEmpty);
      }
      final noToggle = await loadVia(s);
      expect(
        noToggle.records.map((r) => r.manifest.id),
        ['contoh.resmi'],
      );
      expect(
        noToggle.dropped[
            HutatsuDeclarativeRecordDrop
                .nsfwNeedsAdultToggle],
        1,
      );
      final withToggle = await loadVia(
        s,
        context: _context(adultToggle18: true),
      );
      expect(withToggle.records, hasLength(2));
    });

    test(
        'pin rusak dan runtime arbitrer dibuang '
        'loader, kode tidak dijalankan', () async {
      final s = store();
      await s.put(
        'contoh.pin',
        _entry(
          id: 'contoh.pin',
          pin: hutatsuPluginSha256Hex(
            utf8.encode('bukan entry ini'),
          ),
        ),
      );
      await s.put(
        'contoh.js',
        _entry(id: 'contoh.js', runtime: 'javascript'),
      );
      final result = await loadVia(s);
      expect(result.records, isEmpty);
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.pinMismatch],
        1,
      );
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.entryRejected],
        1,
      );
    });

    test(
        'entri kotak rusak dilewati fail-closed, '
        'entri sah tetap tampil', () async {
      final s = store();
      await s.put(
        'contoh.resmi',
        _entry(consentForA: false),
      );
      final validRaw = box.get('contoh.resmi')!;
      final valid =
          jsonDecode(validRaw) as Map<String, dynamic>;

      Future<void> putRaw(
        String key,
        Object? value,
      ) async {
        await box.put(
          key,
          value is String ? value : jsonEncode(value),
        );
      }

      await putRaw(
        'rusak.duplikat',
        '{"schemaVersion":1,"schemaVersion":1}',
      );
      await putRaw('rusak.field', {
        ...valid,
        'fieldAsing': true,
      });
      await putRaw('rusak.kredensial', {
        ...valid,
        'apiKey': 'rahasia',
      });
      await putRaw('rusak.base64', {
        ...valid,
        'entryBase64': ' ${valid['entryBase64']} ',
      });
      await putRaw('rusak.provenance', {
        ...valid,
        'provenance': 'officialVerified',
      });
      await putRaw('rusak.schema', {
        ...valid,
        'schemaVersion': 1.0,
      });
      await putRaw('rusak.pin', {
        ...valid,
        'entrySha256': 'BUKAN-HEX',
      });
      final manifest = hutatsuPluginParseManifest(
        _manifestJson(
          entrySha256: hutatsuPluginSha256Hex(
            utf8.encode(_entryJson()),
          ),
        ),
      ).manifest!;
      final binding =
          HutatsuPluginConsentBinding.fromManifest(
        manifest,
      );
      final consent = {
        _profileA: {
          'pluginId': 'plugin.lain',
          'name': binding.name,
          'author': binding.author,
          'version': binding.version,
          'minAppVersion': binding.minAppVersion,
          'sha256': binding.sha256,
          'entrySha256': binding.entrySha256,
          'kind': binding.kind.name,
          'capabilities': [
            for (final c in binding.capabilities)
              c.wireName,
          ],
          'entryUrl': binding.entryUrl,
          'artifactUrl': binding.artifactUrl,
          'homepageUrl': binding.homepageUrl,
          'nsfw': binding.nsfw,
        },
      };
      await putRaw('rusak.consent', {
        ...valid,
        'consentBindingsByProfile': consent,
      });
      await putRaw('rusak.bukanjson', 'bukan json');
      await box.put('id tidak sah!', validRaw);

      final raw = await s.loadRecords();
      expect(raw, hasLength(1));
      final result = await loadVia(s);
      expect(result.records, hasLength(1));
      expect(
        result.records.single.manifest.id,
        'contoh.resmi',
      );
    });

    test(
        'put menolak bentuk tidak sah dan tidak '
        'menyimpan apa pun', () async {
      final s = store();
      await expectLater(
        s.put('id tidak sah!', _entry()),
        throwsArgumentError,
      );
      await expectLater(
        s.put(
          'contoh.resmi',
          _entry(pin: 'bukan-hex'),
        ),
        throwsArgumentError,
      );
      await expectLater(
        s.put(
          'contoh.lain',
          _entry(id: 'contoh.resmi'),
        ),
        throwsArgumentError,
      );
      await expectLater(
        s.put(
          'contoh.resmi',
          _entry(enabled: const {'kunci profil'}),
        ),
        throwsArgumentError,
      );
      await expectLater(
        s.put(
          'contoh.resmi',
          _entry(quarantineUntil: -1),
        ),
        throwsArgumentError,
      );
      await expectLater(
        s.put(
          'contoh.resmi',
          HutatsuManagedInstalledEntry(
            manifestBytes: List.filled(
              hutatsuPluginManifestMaxBytes + 1,
              0x61,
            ),
            entryBytes: utf8.encode(_entryJson()),
            entrySha256Pin: hutatsuPluginSha256Hex(
              utf8.encode(_entryJson()),
            ),
            provenance:
                HutatsuExtensionProvenance.official,
          ),
        ),
        throwsArgumentError,
      );
      expect(s.storedCount, 0);
      expect(await s.loadRecords(), isEmpty);
    });

    test(
        'forgetProfile mencabut persetujuan profil '
        'itu saja; remove menghapus record', () async {
      final s = store();
      await s.put(
        'contoh.komunitas',
        _entry(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          enabled: const {_profileA, _profileB},
          selected: const {_profileA, _profileB},
          quarantineUntil: 9999999999999,
        ),
      );
      await s.forgetProfile(_profileA);
      var raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isFalse);
      expect(
        raw.single.communityExplicitlySelected,
        isFalse,
      );
      expect(raw.single.consentBinding, isNull);

      profileKey = _profileB;
      raw = await s.loadRecords();
      expect(raw.single.enabledForProfile, isTrue);
      expect(
        raw.single.communityExplicitlySelected,
        isTrue,
      );

      await s.remove('contoh.komunitas');
      expect(s.storedCount, 0);
      expect(await s.loadRecords(), isEmpty);
    });
  });
}
