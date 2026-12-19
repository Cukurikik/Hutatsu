import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

String _manifestJson({
  String id = 'contoh.resmi',
  bool nsfw = false,
  String minAppVersion = '2.3.0',
  String? entrySha256,
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'id': id,
    'name': 'Contoh Resmi',
    'version': '1.0.0',
    'kind': 'extension',
    'capabilities': [
      'catalogProvide',
      'searchProvide',
      'networkFetch',
    ],
    'entry': 'https://plugins.example.com/entry.json',
    'artifact': 'https://cdn.example.com/plugin.zip',
    'sha256':
        hutatsuPluginSha256Hex(utf8.encode('artefak-$id')),
    'entrySha256': entrySha256 ??
        hutatsuPluginSha256Hex(utf8.encode(_entryJson())),
    'nsfw': nsfw,
    'minAppVersion': minAppVersion,
  });
}

String _entryJson({
  String runtime = 'declarative',
  Map<String, Object?>? hooks,
  Map<String, Object?> extra = const {},
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'runtime': runtime,
    'hooks': hooks ??
        {
          'catalogProvide': {
            'endpoint':
                'https://plugins.example.com/catalog'
                    '?page={page}',
          },
          'searchProvide': {
            'endpoint':
                'https://plugins.example.com/search'
                    '?q={query}&page={page}',
          },
        },
    ...extra,
  });
}

HutatsuInstalledExtensionRecord _installed({
  String id = 'contoh.resmi',
  bool nsfw = false,
  String minAppVersion = '2.3.0',
  String? manifestRaw,
  String? entryRaw,
  String? pin,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  bool enabled = true,
  bool communityExplicit = false,
  int? quarantineUntil,
  HutatsuPluginConsentBinding? binding,
  bool withBinding = true,
}) {
  final entryBytes = utf8.encode(entryRaw ?? _entryJson());
  final manifestBytes =
      utf8.encode(manifestRaw ?? _manifestJson(
        id: id,
        nsfw: nsfw,
        minAppVersion: minAppVersion,
        entrySha256: hutatsuPluginSha256Hex(entryBytes),
      ));
  final manifest =
      hutatsuPluginParseManifest(utf8.decode(manifestBytes))
          .manifest;
  return HutatsuInstalledExtensionRecord(
    manifestBytes: manifestBytes,
    entryBytes: entryBytes,
    entrySha256Pin:
        pin ?? hutatsuPluginSha256Hex(entryBytes),
    provenance: provenance,
    enabledForProfile: enabled,
    consentBinding: binding ??
        (withBinding && manifest != null
            ? HutatsuPluginConsentBinding.fromManifest(
                manifest,
              )
            : null),
    communityExplicitlySelected: communityExplicit,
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

HutatsuDeclarativeRecordLoader _loader(
  List<HutatsuInstalledExtensionRecord> records, {
  HutatsuPluginGateContext Function()? context,
}) {
  return HutatsuDeclarativeRecordLoader(
    source: () async => records,
    contextProvider: context ?? _context,
  );
}

void main() {
  group('loader record produksi deklaratif', () {
    test('record resmi sah menjadi record UI '
        'terverifikasi', () async {
      final result = await _loader([_installed()]).load();
      expect(
        result.phase,
        HutatsuDeclarativeRecordLoadPhase.ready,
      );
      expect(result.droppedCount, 0);
      final record = result.records.single;
      expect(record.manifest.id, 'contoh.resmi');
      expect(record.entrySha256Actual,
          record.entrySha256Pin);
      expect(record.isCommunityUnverified, isFalse);
      expect(
        record.callableHooks,
        [
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.searchProvide,
        ],
      );
      expect(
        record.endpointTemplates[
            HutatsuPluginCapability.searchProvide],
        contains('{query}'),
      );
    });

    test('gate tertutup: sumber nol dipanggil',
        () async {
      var calls = 0;
      for (final context in [
        _context(identityLoaded: false),
        _context(isKids: true),
        _context(isIncognito: true),
      ]) {
        final loader = HutatsuDeclarativeRecordLoader(
          source: () async {
            calls++;
            return [_installed()];
          },
          contextProvider: () => context,
        );
        final result = await loader.load();
        expect(
          result.phase,
          HutatsuDeclarativeRecordLoadPhase.blocked,
        );
        expect(result.records, isEmpty);
      }
      expect(calls, 0);
    });

    test('flip gate sesudah sumber membuang hasil',
        () async {
      var context = _context();
      final loader = HutatsuDeclarativeRecordLoader(
        source: () async {
          context = _context(isIncognito: true);
          return [_installed()];
        },
        contextProvider: () => context,
      );
      final result = await loader.load();
      expect(
        result.phase,
        HutatsuDeclarativeRecordLoadPhase.blocked,
      );
      expect(result.records, isEmpty);
    });

    test('pin tidak cocok dibuang sebelum parse: '
        'manifest rusak pun alasan pin', () async {
      final result = await _loader([
        _installed(
          manifestRaw: 'bukan json',
          pin: hutatsuPluginSha256Hex(
            utf8.encode('entry-lain'),
          ),
        ),
        _installed(id: 'contoh.kedua', pin: 'bukan-hex'),
      ]).load();
      expect(result.records, isEmpty);
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.pinMismatch],
        2,
      );
    });

    test('runtime arbitrer dan field kode ditolak '
        'utuh', () async {
      final result = await _loader([
        _installed(
          id: 'contoh.js',
          entryRaw: _entryJson(runtime: 'javascript'),
        ),
        _installed(
          id: 'contoh.dex',
          entryRaw: _entryJson(runtime: 'dex'),
        ),
        _installed(
          id: 'contoh.kode',
          entryRaw: _entryJson(extra: {'script': 'x()'}),
        ),
        _installed(
          id: 'contoh.kredensial',
          entryRaw: _entryJson(extra: {'apiKey': 'x'}),
        ),
      ]).load();
      expect(result.records, isEmpty);
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.entryRejected],
        4,
      );
    });

    test('hook tak terdeklarasi manifest dan '
        'template host lain ditolak', () async {
      final result = await _loader([
        _installed(
          id: 'contoh.hook',
          entryRaw: _entryJson(hooks: {
            'metadataProvide': {
              'endpoint':
                  'https://plugins.example.com/m/{id}',
            },
          }),
        ),
        _installed(
          id: 'contoh.host',
          entryRaw: _entryJson(hooks: {
            'catalogProvide': {
              'endpoint':
                  'https://evil.example.com/catalog'
                      '?page={page}',
            },
          }),
        ),
        _installed(
          id: 'contoh.placeholder',
          entryRaw: _entryJson(hooks: {
            'searchProvide': {
              'endpoint':
                  'https://plugins.example.com/search',
            },
          }),
        ),
      ]).load();
      expect(result.records, isEmpty);
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.entryRejected],
        3,
      );
    });

    test('komunitas hanya eksplisit + label + '
        'karantina diteruskan', () async {
      final result = await _loader([
        _installed(
          id: 'contoh.komunitas',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
        ),
        _installed(
          id: 'contoh.komunitas2',
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          communityExplicit: true,
          quarantineUntil: 1893456000000,
        ),
      ]).load();
      expect(result.records, hasLength(1));
      final record = result.records.single;
      expect(record.isCommunityUnverified, isTrue);
      expect(record.communityExplicitlySelected, isTrue);
      expect(record.quarantineUntilWallClockMs,
          1893456000000);
      expect(
        result.dropped[HutatsuDeclarativeRecordDrop
            .communityNotExplicit],
        1,
      );
    });

    test('NSFW tanpa toggle, versi aplikasi lama, '
        'binding tak cocok dibuang', () async {
      final other = hutatsuPluginParseManifest(
        _manifestJson(id: 'contoh.lain'),
      ).manifest!;
      final result = await _loader([
        _installed(id: 'contoh.dewasa', nsfw: true),
        _installed(
          id: 'contoh.baru',
          minAppVersion: '9.9.9',
        ),
        _installed(
          id: 'contoh.binding',
          binding:
              HutatsuPluginConsentBinding.fromManifest(
            other,
          ),
        ),
      ]).load();
      expect(result.records, isEmpty);
      expect(
        result.dropped[HutatsuDeclarativeRecordDrop
            .nsfwNeedsAdultToggle],
        1,
      );
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.appVersionTooOld],
        1,
      );
      expect(
        result.dropped[HutatsuDeclarativeRecordDrop
            .consentBindingMismatch],
        1,
      );
    });

    test('NSFW lolos hanya dengan toggle 18+ '
        'eksplisit', () async {
      final result = await _loader(
        [_installed(nsfw: true)],
        context: () => _context(adultToggle18: true),
      ).load();
      expect(result.records, hasLength(1));
    });

    test('duplikat id dan manifest rusak dibuang, '
        'sisa tetap lolos', () async {
      final result = await _loader([
        _installed(),
        _installed(),
        _installed(
          id: 'contoh.rusak',
          manifestRaw: '{"schemaVersion":1}',
        ),
      ]).load();
      expect(result.records, hasLength(1));
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.duplicateId],
        1,
      );
      expect(
        result.dropped[HutatsuDeclarativeRecordDrop
            .manifestRejected],
        1,
      );
    });

    test('kunci JSON duplikat entry ditolak',
        () async {
      const raw = '{"schemaVersion":1,'
          '"runtime":"declarative",'
          '"runtime":"declarative",'
          '"hooks":{"catalogProvide":{"endpoint":'
          '"https://plugins.example.com/c?page={page}"}}}';
      final result = await _loader([
        _installed(entryRaw: raw),
      ]).load();
      expect(result.records, isEmpty);
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.entryRejected],
        1,
      );
    });

    test('sumber melempar = gagal utuh; hubLoader '
        'melempar generik', () async {
      final loader = HutatsuDeclarativeRecordLoader(
        source: () async =>
            throw StateError('path rahasia'),
        contextProvider: _context,
      );
      final result = await loader.load();
      expect(
        result.phase,
        HutatsuDeclarativeRecordLoadPhase.failed,
      );
      expect(result.records, isEmpty);
      await expectLater(
        loader.hubLoader(),
        throwsA(isA<StateError>()),
      );
    });

    test('hubLoader siap rute hub; gate tertutup '
        'daftar kosong', () async {
      final records =
          await _loader([_installed()]).hubLoader();
      expect(records, hasLength(1));
      final blocked = await _loader(
        [_installed()],
        context: () => _context(isKids: true),
      ).hubLoader();
      expect(blocked, isEmpty);
    });

    test('konteks melempar fail-closed, template '
        'backslash dan schema double ditolak', () async {
      var calls = 0;
      final loader = HutatsuDeclarativeRecordLoader(
        source: () async {
          calls++;
          return [_installed()];
        },
        contextProvider: () => throw StateError('x'),
      );
      expect(
        (await loader.load()).phase,
        HutatsuDeclarativeRecordLoadPhase.blocked,
      );
      expect(calls, 0);
      final result = await _loader([
        _installed(
          id: 'contoh.backslash',
          entryRaw: _entryJson(hooks: {
            'catalogProvide': {
              'endpoint': 'https://plugins.example.com'
                  r'\catalog?page={page}',
            },
          }),
        ),
        _installed(
          id: 'contoh.double',
          entryRaw: _entryJson().replaceFirst(
            '"schemaVersion":1',
            '"schemaVersion":1.0',
          ),
        ),
      ]).load();
      expect(result.records, isEmpty);
      expect(
        result.dropped[
            HutatsuDeclarativeRecordDrop.entryRejected],
        2,
      );
    });

    test('byte asal dimutasi tidak mengubah record '
        'terpasang', () async {
      final entryBytes = utf8.encode(_entryJson());
      final pin = hutatsuPluginSha256Hex(entryBytes);
      final installed = HutatsuInstalledExtensionRecord(
        manifestBytes: utf8.encode(_manifestJson()),
        entryBytes: entryBytes,
        entrySha256Pin: pin,
        provenance: HutatsuExtensionProvenance.official,
        enabledForProfile: true,
      );
      entryBytes[0] = 0x21;
      final result = await _loader([installed]).load();
      expect(result.records, hasLength(1));
    });
  });
}
