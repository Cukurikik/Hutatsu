import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Pin siklus103 RB6: seam community bytes fetcher
// tidak lagi memblokir konteks Kids (gate umur
// dihapus total owner), sedangkan incognito,
// identitas belum termuat, purge, dan NSFW tanpa
// toggle 18+ tetap fail-closed nol jaringan.
void main() {
  final entryBytes = utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': 'komunitas.satu',
      'version': '1.0.0',
      'kind': 'extension',
      'runtime': 'declarative',
      'hooks': const ['catalogProvide'],
    }),
  );
  final artifactBytes = utf8.encode(
    'artefak-komunitas-fixture',
  );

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

  HutatsuPluginCatalogCandidate candidate({
    bool nsfw = false,
  }) {
    return HutatsuPluginCatalogCandidate(
      manifest: HutatsuPluginManifest(
        schemaVersion: 1,
        id: 'komunitas.satu',
        name: 'Komunitas Satu',
        version: '1.0.0',
        kind: HutatsuPluginKind.extension,
        capabilities: const [
          HutatsuPluginCapability.catalogProvide,
        ],
        entryUrl:
            'https://example.com/komunitas.satu/entry.json',
        artifactUrl:
            'https://example.com/komunitas.satu/artifact.zip',
        sha256: hutatsuPluginSha256Hex(artifactBytes),
        entrySha256: hutatsuPluginSha256Hex(entryBytes),
        nsfw: nsfw,
        minAppVersion: '2.0.0',
      ),
      source: HutatsuPluginSource.communityVerified,
      entrySha256Pin: hutatsuPluginSha256Hex(entryBytes),
    );
  }

  test(
    'pin103: konteks Kids mengambil byte, '
    'incognito/identitas/purge/NSFW tetap tertutup',
    () async {
      final calls = <Uri>[];
      Future<HutatsuPluginIndexHttpResponse> transport(
        Uri url,
        Map<String, String> headers,
      ) async {
        calls.add(url);
        return HutatsuPluginIndexHttpResponse(
          statusCode: 200,
          headers: const {},
          body: Stream<List<int>>.value(
            url.path.endsWith('entry.json')
                ? entryBytes
                : artifactBytes,
          ),
        );
      }

      HutatsuCommunityBytesFetcher fetcher(
        HutatsuPluginGateContext ctx, {
        bool purge = false,
      }) {
        return HutatsuCommunityBytesFetcher(
          contextProvider: () => ctx,
          explicitTapGate: () => true,
          transport: transport,
          purgeBlocked: () => purge,
        );
      }

      final bytes = await fetcher(
        context(isKids: true),
      )(candidate());
      expect(bytes.entryBytes, entryBytes);
      expect(bytes.artifactBytes, artifactBytes);
      expect(calls, hasLength(2));

      for (final blocked in <HutatsuCommunityBytesFetcher>[
        fetcher(context(isKids: true, isIncognito: true)),
        fetcher(
          context(isKids: true, identityLoaded: false),
        ),
        fetcher(context(isKids: true), purge: true),
      ]) {
        await expectLater(
          blocked(candidate()),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
      }
      await expectLater(
        fetcher(context(isKids: true))(
          candidate(nsfw: true),
        ),
        throwsA(
          isA<HutatsuPluginInstallFetchException>(),
        ),
      );
      expect(calls, hasLength(2));
    },
  );
}
