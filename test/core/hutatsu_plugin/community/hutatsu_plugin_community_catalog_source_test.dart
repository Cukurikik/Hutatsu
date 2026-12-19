import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_boot_registration.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_index_hub.dart';

final _now = DateTime.utc(2026, 12, 19, 10);
const _pin =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _sha =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

HutatsuPluginGateContext _ctx({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: false,
    currentAppVersion: '2.3.7',
  );
}

Map<String, Object?> _entryMap({
  String id = 'komunitas.satu',
  String signerStatus = 'consistent',
  String scanStatus = 'passed',
  String nsfwDeclaration = 'declaredSafe',
  bool nsfw = false,
  String pin = _pin,
  String? quarantineUntil,
}) {
  return <String, Object?>{
    'manifest': <String, Object?>{
      'schemaVersion': 1,
      'id': id,
      'name': 'Komunitas $id',
      'version': '1.0.0',
      'kind': 'extension',
      'capabilities': const ['catalogProvide'],
      'entry': 'https://example.com/$id/entry.json',
      'artifact': 'https://example.com/$id/artifact.zip',
      'sha256': _sha,
      'entrySha256': pin,
      'nsfw': nsfw,
      'minAppVersion': '2.0.0',
    },
    'entrySha256Pin': pin,
    'signerStatus': signerStatus,
    'signerFingerprint': 'AA:BB:CC',
    'scanStatus': scanStatus,
    'nsfwDeclaration': nsfwDeclaration,
    'quarantineUntil': ?quarantineUntil,
  };
}

List<int> _catalogBytes({
  String ecosystem = 'cloudStream',
  List<Object?>? entries,
  String generatedAt = '2026-12-19T09:00:00Z',
  int schemaVersion = 1,
}) {
  return utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': schemaVersion,
      'ecosystem': ecosystem,
      'generatedAt': generatedAt,
      'entries': entries ?? [_entryMap()],
    }),
  );
}

HutatsuPluginIndexHttpResponse _ok(List<int> bytes) {
  return HutatsuPluginIndexHttpResponse(
    statusCode: 200,
    headers: {'content-length': '${bytes.length}'},
    body: Stream.value(bytes),
  );
}

void main() {
  group('sumber katalog komunitas produksi', () {
    test(
      'muat sah: entri belum terverifikasi per ekosistem, '
      'nol header kredensial, duplikat pertama menang',
      () async {
        var calls = 0;
        Map<String, String>? seenHeaders;
        final source = HutatsuCommunityCatalogSource(
          ecosystem: HutatsuCommunityEcosystem.cloudStream,
          endpoint: Uri.parse(
            'https://assets.example.com/ext-index/community/cloudstream.json',
          ),
          contextProvider: _ctx,
          now: () => _now,
          transport: (url, headers) async {
            calls++;
            seenHeaders = headers;
            return _ok(
              _catalogBytes(
                entries: [
                  _entryMap(),
                  _entryMap(),
                  _entryMap(
                    id: 'komunitas.dua',
                    signerStatus: 'changed',
                    scanStatus: 'pending',
                    nsfwDeclaration: 'undeclared',
                    quarantineUntil: '2026-12-20T09:00:00Z',
                  ),
                ],
              ),
            );
          },
        );
        final entries = await source.load();
        expect(calls, 1);
        expect(seenHeaders, isNot(contains('authorization')));
        expect(seenHeaders, isNot(contains('cookie')));
        expect(entries, hasLength(2));
        expect(entries.first.unverified, isTrue);
        expect(entries.first.candidate.unverified, isTrue);
        expect(
          entries.first.ecosystem,
          HutatsuCommunityEcosystem.cloudStream,
        );
        // Status semantik diteruskan untuk ditahan seam.
        expect(
          entries.last.signerStatus,
          HutatsuCommunitySignerStatus.changed,
        );
        expect(
          entries.last.scanStatus,
          HutatsuCommunityScanStatus.pending,
        );
        expect(entries.last.effectiveNsfw, isTrue);
        expect(entries.last.quarantineUntil, isNotNull);
      },
    );

    test(
      'gate tertutup nol jaringan: Kids/incognito/'
      'identitas/purge + pembaca melempar',
      () async {
        var calls = 0;
        Future<HutatsuPluginIndexHttpResponse> transport(
          Uri url,
          Map<String, String> headers,
        ) async {
          calls++;
          return _ok(_catalogBytes());
        }

        HutatsuCommunityCatalogSource make({
          HutatsuPluginGateContext Function()? ctx,
          bool Function()? purge,
        }) {
          return HutatsuCommunityCatalogSource(
            ecosystem: HutatsuCommunityEcosystem.hayase,
            endpoint: Uri.parse(
              'https://assets.example.com/hayase.json',
            ),
            contextProvider: ctx ?? _ctx,
            purgeBlocked: purge,
            now: () => _now,
            transport: transport,
          );
        }

        await expectLater(
          make(ctx: () => _ctx(isKids: true)).load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
        await expectLater(
          make(ctx: () => _ctx(isIncognito: true)).load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
        await expectLater(
          make(ctx: () => _ctx(identityLoaded: false)).load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
        await expectLater(
          make(purge: () => true).load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
        await expectLater(
          make(ctx: () => throw StateError('x')).load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
        expect(calls, 0);
      },
    );

    test(
      'gate flip di tengah muat membuang hasil utuh',
      () async {
        var kids = false;
        final source = HutatsuCommunityCatalogSource(
          ecosystem: HutatsuCommunityEcosystem.shiru,
          endpoint: Uri.parse(
            'https://assets.example.com/shiru.json',
          ),
          contextProvider: () => _ctx(isKids: kids),
          now: () => _now,
          transport: (url, headers) async {
            kids = true;
            return _ok(_catalogBytes(ecosystem: 'shiru'));
          },
        );
        await expectLater(
          source.load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
      },
    );

    test(
      'endpoint rusak/blacklist/http/query nol jaringan',
      () async {
        var calls = 0;
        for (final endpoint in [
          'http://assets.example.com/c.json',
          'https://animeindo.cloud/c.json',
          'https://assets.example.com/c.json?sig=1',
          'https://127.0.0.1/c.json',
        ]) {
          final source = HutatsuCommunityCatalogSource(
            ecosystem: HutatsuCommunityEcosystem.other,
            endpoint: Uri.parse(endpoint),
            contextProvider: _ctx,
            now: () => _now,
            transport: (url, headers) async {
              calls++;
              return _ok(_catalogBytes(ecosystem: 'other'));
            },
          );
          await expectLater(
            source.load(),
            throwsA(isA<HutatsuCommunityCatalogException>()),
          );
        }
        expect(calls, 0);
      },
    );

    test(
      'parser ketat: ekosistem asing, basi, masa depan, '
      'pin rusak, field asing, kunci duplikat gagal utuh',
      () async {
        Future<void> expectBad(List<int> bytes) async {
          final source = HutatsuCommunityCatalogSource(
            ecosystem: HutatsuCommunityEcosystem.cloudStream,
            endpoint: Uri.parse(
              'https://assets.example.com/c.json',
            ),
            contextProvider: _ctx,
            now: () => _now,
            transport: (url, headers) async => _ok(bytes),
          );
          await expectLater(
            source.load(),
            throwsA(isA<HutatsuCommunityCatalogException>()),
          );
        }

        await expectBad(_catalogBytes(ecosystem: 'hayase'));
        await expectBad(
          _catalogBytes(generatedAt: '2026-10-01T09:00:00Z'),
        );
        await expectBad(
          _catalogBytes(generatedAt: '2026-12-25T09:00:00Z'),
        );
        await expectBad(
          _catalogBytes(entries: [_entryMap(pin: 'xyz')]),
        );
        await expectBad(_catalogBytes(schemaVersion: 2));
        await expectBad(
          utf8.encode(
            '{"schemaVersion":1,"schemaVersion":1,'
            '"ecosystem":"cloudStream",'
            '"generatedAt":"2026-12-19T09:00:00Z","entries":[]}',
          ),
        );
        final withExtra = jsonDecode(
          utf8.decode(_catalogBytes()),
        ) as Map<String, dynamic>;
        withExtra['token'] = 'x';
        await expectBad(utf8.encode(jsonEncode(withExtra)));
        // Katalog kosong sah = kosong jujur, bukan karangan.
        final empty = HutatsuCommunityCatalogSource(
          ecosystem: HutatsuCommunityEcosystem.cloudStream,
          endpoint: Uri.parse('https://assets.example.com/c.json'),
          contextProvider: _ctx,
          now: () => _now,
          transport: (url, headers) async =>
              _ok(_catalogBytes(entries: const [])),
        );
        expect(await empty.load(), isEmpty);
      },
    );

    test(
      '429 cooldown nol jaringan berikutnya; 404/3xx gagal '
      'jujur; cap body ditegakkan',
      () async {
        var calls = 0;
        var now = _now;
        final source = HutatsuCommunityCatalogSource(
          ecosystem: HutatsuCommunityEcosystem.aniyomiMihon,
          endpoint: Uri.parse(
            'https://assets.example.com/a.json',
          ),
          contextProvider: _ctx,
          now: () => now,
          transport: (url, headers) async {
            calls++;
            return HutatsuPluginIndexHttpResponse(
              statusCode: 429,
              headers: const {'retry-after': '120'},
              body: const Stream.empty(),
            );
          },
        );
        await expectLater(
          source.load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
        await expectLater(
          source.load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
        expect(calls, 1);
        expect(source.cooldownUntil, isNotNull);
        now = now.add(const Duration(minutes: 3));
        await expectLater(
          source.load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
        expect(calls, 2);

        for (final status in [404, 302, 500]) {
          final s = HutatsuCommunityCatalogSource(
            ecosystem: HutatsuCommunityEcosystem.hayase,
            endpoint: Uri.parse(
              'https://assets.example.com/h.json',
            ),
            contextProvider: _ctx,
            now: () => _now,
            transport: (url, headers) async =>
                HutatsuPluginIndexHttpResponse(
                  statusCode: status,
                  body: const Stream.empty(),
                ),
          );
          await expectLater(
            s.load(),
            throwsA(isA<HutatsuCommunityCatalogException>()),
          );
        }

        final big = HutatsuCommunityCatalogSource(
          ecosystem: HutatsuCommunityEcosystem.hayase,
          endpoint: Uri.parse('https://assets.example.com/h.json'),
          contextProvider: _ctx,
          now: () => _now,
          transport: (url, headers) async =>
              HutatsuPluginIndexHttpResponse(
                statusCode: 200,
                body: Stream.value(
                  List.filled(
                    hutatsuCommunityCatalogMaxBytes + 1,
                    0x20,
                  ),
                ),
              ),
        );
        await expectLater(
          big.load(),
          throwsA(isA<HutatsuCommunityCatalogException>()),
        );
      },
    );

    test(
      'registrasi boot hub: pertama menang per ekosistem, '
      'nol jaringan saat registrasi, muat lewat hub',
      () async {
        var calls = 0;
        final hub = HutatsuPluginIndexHub(
          fetcher: HutatsuPluginIndexFetcher(
            config: const HutatsuPluginIndexFetchConfig(),
            transport: (url, headers) async =>
                throw StateError('index resmi tidak disentuh'),
          ),
          contextProvider: _ctx,
          now: () => _now,
        );
        addTearDown(hub.dispose);
        final endpoints = {
          for (final e in HutatsuCommunityEcosystem.values)
            e: Uri.parse(
              'https://assets.example.com/${e.name}.json',
            ),
        };
        Future<HutatsuPluginIndexHttpResponse> transport(
          Uri url,
          Map<String, String> headers,
        ) async {
          calls++;
          final name = url.pathSegments.last.split('.').first;
          return _ok(_catalogBytes(ecosystem: name));
        }

        final registered =
            registerHutatsuPluginProductionCatalogAtBoot(
              hub,
              transport: transport,
              endpoints: endpoints,
            );
        expect(
          registered,
          HutatsuCommunityEcosystem.values,
        );
        expect(calls, 0);
        // Boot ulang pertama menang: nol ekosistem baru.
        expect(
          registerHutatsuPluginProductionCatalogAtBoot(
            hub,
            transport: transport,
            endpoints: endpoints,
          ),
          isEmpty,
        );
        final loader = hub.communityLoader;
        expect(loader, isNotNull);
        final entries = await loader!();
        expect(calls, HutatsuCommunityEcosystem.values.length);
        expect(
          entries.map((e) => e.ecosystem).toSet(),
          HutatsuCommunityEcosystem.values.toSet(),
        );
        expect(entries.every((e) => e.unverified), isTrue);
      },
    );
  });
}
