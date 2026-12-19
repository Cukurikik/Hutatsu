import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/'
    'declarative_extension_hub_wiring.dart';

String _manifestJson({
  String id = 'contoh.resmi',
  String name = 'Contoh Resmi',
  bool nsfw = false,
  String? entrySha256,
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'id': id,
    'name': name,
    'version': '1.0.0',
    'kind': 'extension',
    'capabilities': ['catalogProvide', 'networkFetch'],
    'entry': 'https://plugins.example.com/entry.json',
    'artifact': 'https://cdn.example.com/plugin.zip',
    'sha256':
        hutatsuPluginSha256Hex(utf8.encode('artefak-$id')),
    'entrySha256': entrySha256 ??
        hutatsuPluginSha256Hex(utf8.encode(_entryJson())),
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

HutatsuInstalledExtensionRecord _installed({
  String id = 'contoh.resmi',
  String name = 'Contoh Resmi',
  bool nsfw = false,
  String runtime = 'declarative',
  String? pin,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  bool communityExplicit = false,
  int? quarantineUntil,
}) {
  final entryBytes =
      utf8.encode(_entryJson(runtime: runtime));
  final manifestBytes = utf8.encode(
    _manifestJson(
      id: id,
      name: name,
      nsfw: nsfw,
      entrySha256: hutatsuPluginSha256Hex(entryBytes),
    ),
  );
  final manifest =
      hutatsuPluginParseManifest(utf8.decode(manifestBytes))
          .manifest;
  return HutatsuInstalledExtensionRecord(
    manifestBytes: manifestBytes,
    entryBytes: entryBytes,
    entrySha256Pin:
        pin ?? hutatsuPluginSha256Hex(entryBytes),
    provenance: provenance,
    enabledForProfile: true,
    consentBinding: manifest == null
        ? null
        : HutatsuPluginConsentBinding.fromManifest(
            manifest,
          ),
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

HutatsuDeclarativeHubRoute _route(
  HutatsuDeclarativeHubRecordsLoader loader, {
  HutatsuPluginGateContext Function()? context,
}) {
  return HutatsuDeclarativeHubRoute(
    recordsLoader: loader,
    contextProvider: context ?? _context,
    wallClockMs: () => 1000,
  );
}

void main() {
  group('wiring loader hub ekstensi terkelola', () {
    test(
        'record resmi install manager tampil di hub '
        'lewat loader produksi', () async {
      final loader = declarativeHubRecordsLoader(
        installedSource: () async => [_installed()],
        contextProvider: _context,
      );
      final state = await _route(loader).loadEntries();
      expect(
        state.phase,
        HutatsuDeclarativeHubPhase.ready,
      );
      final entry = state.entries.single;
      expect(entry.name, 'Contoh Resmi');
      expect(
        entry.provenanceLabel,
        'Resmi · dikelola otomatis',
      );
      expect(entry.tappable, isTrue);
      expect(
        entry.record.entrySha256Actual,
        entry.record.entrySha256Pin,
      );
    });

    test('record kosong: hub kosong jujur', () async {
      final loader = declarativeHubRecordsLoader(
        installedSource: () async => const [],
        contextProvider: _context,
      );
      expect(await loader(), isEmpty);
      final state = await _route(loader).loadEntries();
      expect(
        state.phase,
        HutatsuDeclarativeHubPhase.ready,
      );
      expect(state.entries, isEmpty);
    });

    test(
        'gate Kids/incognito/identitas: sumber nol '
        'dipanggil', () async {
      var calls = 0;
      for (final context in [
        _context(identityLoaded: false),
        _context(isKids: true),
        _context(isIncognito: true),
      ]) {
        final loader = declarativeHubRecordsLoader(
          installedSource: () async {
            calls++;
            return [_installed()];
          },
          contextProvider: () => context,
        );
        expect(await loader(), isEmpty);
        final state = await _route(
          loader,
          context: () => context,
        ).loadEntries();
        expect(
          state.phase,
          HutatsuDeclarativeHubPhase.blocked,
        );
        expect(state.entries, isEmpty);
      }
      expect(calls, 0);
    });

    test(
        'flip gate sesudah sumber: hasil dibuang '
        'utuh', () async {
      var kids = false;
      final loader = declarativeHubRecordsLoader(
        installedSource: () async {
          kids = true;
          return [_installed()];
        },
        contextProvider: () => _context(isKids: kids),
      );
      expect(await loader(), isEmpty);
    });

    test(
        'pin rusak, NSFW tanpa toggle, komunitas '
        'non-eksplisit, runtime arbitrer dibuang; '
        'komunitas eksplisit berlabel + karantina',
        () async {
      final loader = declarativeHubRecordsLoader(
        installedSource: () async => [
          _installed(
            id: 'contoh.pin',
            name: 'Pin Rusak',
            pin: hutatsuPluginSha256Hex(
              utf8.encode('bukan-entry'),
            ),
          ),
          _installed(
            id: 'contoh.nsfw',
            name: 'NSFW Contoh',
            nsfw: true,
          ),
          _installed(
            id: 'contoh.komunitas-diam',
            name: 'Komunitas Diam',
            provenance: HutatsuExtensionProvenance
                .communityUnverified,
          ),
          _installed(
            id: 'contoh.js',
            name: 'JS Contoh',
            runtime: 'javascript',
          ),
          _installed(
            id: 'contoh.komunitas',
            name: 'Komunitas Contoh',
            provenance: HutatsuExtensionProvenance
                .communityUnverified,
            communityExplicit: true,
            quarantineUntil: 999999,
          ),
        ],
        contextProvider: _context,
      );
      final state = await _route(loader).loadEntries();
      final entry = state.entries.single;
      expect(entry.name, 'Komunitas Contoh');
      expect(entry.provenanceLabel, 'Belum terverifikasi');
      expect(entry.isCommunityUnverified, isTrue);
      expect(entry.quarantineActive, isTrue);
      expect(
        entry.record.quarantineUntilWallClockMs,
        999999,
      );
    });

    test(
        'sumber melempar: hub gagal jujur, bukan '
        'kosong karangan', () async {
      final loader = declarativeHubRecordsLoader(
        installedSource: () async =>
            throw StateError('detail sumber rahasia'),
        contextProvider: _context,
      );
      await expectLater(
        loader(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            isNot(contains('rahasia')),
          ),
        ),
      );
      final state = await _route(loader).loadEntries();
      expect(
        state.phase,
        HutatsuDeclarativeHubPhase.failed,
      );
      expect(state.entries, isEmpty);
    });

    test(
        'sumber DI: belum terdaftar kosong jujur, '
        'terdaftar terbaca segar', () async {
      expect(
        sl.isRegistered<HutatsuInstalledRecordsSource>(),
        isFalse,
      );
      expect(
        await declarativeHubInstalledSource()(),
        isEmpty,
      );
      var calls = 0;
      sl.registerSingleton<HutatsuInstalledRecordsSource>(
        () async {
          calls++;
          return [_installed()];
        },
      );
      addTearDown(
        () => sl.unregister<
            HutatsuInstalledRecordsSource>(),
      );
      final loader = declarativeHubRecordsLoader(
        contextProvider: _context,
      );
      final records = await loader();
      expect(calls, 1);
      expect(records.single.manifest.id, 'contoh.resmi');
    });

    testWidgets(
        'layar hub produksi tanpa profil termuat: '
        'blocked generik, sumber nol dipanggil, nol '
        'nama', (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: declarativeExtensionHubScreen(
            installedSource: () async {
              calls++;
              return [_installed()];
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.text('Contoh Resmi'), findsNothing);
      expect(
        find.textContaining('tidak tersedia untuk profil'),
        findsOneWidget,
      );
    });
  });
}
