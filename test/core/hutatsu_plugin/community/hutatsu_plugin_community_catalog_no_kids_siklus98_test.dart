import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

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

List<int> _catalogBytes() {
  return utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'ecosystem': 'cloudStream',
      'generatedAt': '2026-12-19T09:00:00Z',
      'entries': [
        <String, Object?>{
          'manifest': <String, Object?>{
            'schemaVersion': 1,
            'id': 'komunitas.satu',
            'name': 'Komunitas komunitas.satu',
            'version': '1.0.0',
            'kind': 'extension',
            'capabilities': const ['catalogProvide'],
            'entry': 'https://example.com/komunitas.satu/entry.json',
            'artifact': 'https://example.com/komunitas.satu/artifact.zip',
            'sha256': _sha,
            'entrySha256': _pin,
            'nsfw': false,
            'minAppVersion': '2.0.0',
          },
          'entrySha256Pin': _pin,
          'signerStatus': 'consistent',
          'signerFingerprint': 'AA:BB:CC',
          'scanStatus': 'passed',
          'nsfwDeclaration': 'declaredSafe',
        },
      ],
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
  test('siklus98 seam catalog source nol gate Kids, sisa utuh', () async {
    final src = File(
      'lib/core/hutatsu_plugin/community/'
      'hutatsu_plugin_community_catalog_source.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);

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
        ecosystem: HutatsuCommunityEcosystem.cloudStream,
        endpoint: Uri.parse(
          'https://assets.example.com/ext-index/community/cloudstream.json',
        ),
        contextProvider: ctx ?? _ctx,
        purgeBlocked: purge,
        now: () => _now,
        transport: transport,
      );
    }

    // Konteks umur tidak memblokir muat katalog sah.
    final entries = await make(ctx: () => _ctx(isKids: true)).load();
    expect(entries, hasLength(1));
    expect(calls, 1);

    // Incognito/identitas/purge tetap fail-closed nol
    // jaringan pada konteks itu.
    await expectLater(
      make(ctx: () => _ctx(isKids: true, isIncognito: true)).load(),
      throwsA(isA<HutatsuCommunityCatalogException>()),
    );
    await expectLater(
      make(ctx: () => _ctx(isKids: true, identityLoaded: false)).load(),
      throwsA(isA<HutatsuCommunityCatalogException>()),
    );
    await expectLater(
      make(ctx: () => _ctx(isKids: true), purge: () => true).load(),
      throwsA(isA<HutatsuCommunityCatalogException>()),
    );
    expect(calls, 1);

    // Flip incognito di tengah muat membuang hasil utuh.
    var incognito = false;
    final flipping = HutatsuCommunityCatalogSource(
      ecosystem: HutatsuCommunityEcosystem.cloudStream,
      endpoint: Uri.parse(
        'https://assets.example.com/ext-index/community/cloudstream.json',
      ),
      contextProvider: () =>
          _ctx(isKids: true, isIncognito: incognito),
      now: () => _now,
      transport: (url, headers) async {
        incognito = true;
        return _ok(_catalogBytes());
      },
    );
    await expectLater(
      flipping.load(),
      throwsA(isA<HutatsuCommunityCatalogException>()),
    );
  });
}
