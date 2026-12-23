import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final now = DateTime.utc(2026, 12, 23, 8);

Map<String, dynamic> manifestJson({
  String id = 'contoh.player',
  bool nsfw = false,
}) {
  return {
    'schemaVersion': 1,
    'id': id,
    'name': 'Contoh Player',
    'version': '1.2.3',
    'kind': 'player',
    'capabilities': ['playbackProvide'],
    'entry': 'https://plugins.example.com/$id/entry.json',
    'artifact': 'https://cdn.example.com/$id.zip',
    'sha256': hutatsuPluginSha256Hex(utf8.encode('artefak-$id')),
    'entrySha256': 'b' * 64,
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
  };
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
  );
}

void main() {
  test('siklus104: isKids tidak memblokir index fetch, '
      'identity/incognito/nsfw fail-closed utuh', () async {
    var calls = 0;
    final fetcher = HutatsuPluginIndexFetcher(
      config: HutatsuPluginIndexFetchConfig(
        primaryUrl: Uri.parse('https://index.example.com/index.json'),
      ),
      transport: (url, headers) async {
        calls++;
        return HutatsuPluginIndexHttpResponse(
          statusCode: 200,
          headers: const {},
          body: Stream.value(utf8.encode(jsonEncode({
            'schemaVersion': 1,
            'generatedAt': now.toUtc().toIso8601String(),
            'plugins': [
              manifestJson(),
              manifestJson(id: 'contoh.dewasa', nsfw: true),
            ],
          }))),
        );
      },
      now: () => now,
    );

    final kids = await fetcher.fetch(context(isKids: true));
    expect(kids.status, HutatsuPluginIndexFetchStatus.ok);
    expect(calls, 1);
    // nsfw tetap tersaring tanpa toggle, tampil dengan toggle.
    expect(
      kids.visiblePlugins(context(isKids: true)).map((p) => p.id),
      ['contoh.player'],
    );
    expect(
      kids
          .visiblePlugins(context(isKids: true, adultToggle18: true))
          .map((p) => p.id),
      ['contoh.player', 'contoh.dewasa'],
    );
    // identity/incognito tetap fail-closed, nol jaringan tambahan.
    for (final blocked in [
      context(identityLoaded: false),
      context(isIncognito: true),
    ]) {
      final result = await fetcher.fetch(blocked);
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.gateBlocked,
      );
      expect(result.index, isNull);
      expect(kids.visiblePlugins(blocked), isEmpty);
    }
    expect(calls, 1);
  });
}
