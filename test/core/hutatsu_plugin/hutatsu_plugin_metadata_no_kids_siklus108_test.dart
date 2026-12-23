import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Siklus108 RB6: seam dispatch metadata plugin tidak
// lagi memblokir hook hanya karena konteks isKids
// (lanjutan seam capability siklus107: hook metadata
// kini benar-benar bisa jalan). Identity/incognito/
// adultToggle18 fail-closed tetap utuh. Residual
// jujur: gate fondasi register + seam sync/install/
// executor/reader masih residual stack.
void main() {
  final bytes = utf8.encode('artefak-plugin-metadata-fixture');
  final hash = hutatsuPluginSha256Hex(bytes);

  HutatsuPluginGateContext ctx({
    bool identityLoaded = true,
    bool isKids = false,
    bool isIncognito = false,
    bool adultToggle18 = false,
  }) =>
      HutatsuPluginGateContext(
        identityLoaded: identityLoaded,
        isKids: isKids,
        isIncognito: isIncognito,
        adultToggle18: adultToggle18,
        currentAppVersion: '2.3.7',
        approvedCapabilities: const {},
      );

  test('dispatch metadata isKids jalan, fondasi utuh',
      () async {
    var calls = 0;
    final registry = HutatsuMetadataPluginRegistry();
    final manifest = HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'contoh.metadata',
      name: 'Contoh Metadata',
      version: '1.2.3',
      kind: HutatsuPluginKind.metadata,
      capabilities: const [
        HutatsuPluginCapability.metadataProvide,
      ],
      entryUrl:
          'https://plugins.example.com/metadata/entry.json',
      artifactUrl: 'https://cdn.example.com/metadata.zip',
      sha256: hash,
      entrySha256: hash,
      nsfw: false,
      minAppVersion: '2.3.0',
    );
    final registered = registry.register(
      context: ctx(),
      gateRequest: HutatsuPluginGateRequest(
        manifest: manifest,
        action: HutatsuPluginGateAction.activate,
        source: HutatsuPluginSource.officialIndex,
        artifactBytes: bytes,
      ),
      hooks: HutatsuMetadataPluginHooks(
        poster: (_) {
          calls++;
          return const HutatsuMetadataPosterResult(
            posterUrl:
                'https://cdn.example.com/poster/film.jpg?w=500',
            width: 500,
            height: 750,
          );
        },
      ),
    );
    expect(registered.isOk, isTrue,
        reason: '${registered.reject}');
    const lookup = HutatsuMetadataLookupRequest(
      kind: HutatsuMetadataMediaKind.movie,
      title: 'Film Contoh',
      year: 2024,
    );
    final kids = await registry.dispatchPoster(
      ctx(isKids: true),
      lookup,
    );
    expect(kids.block, isNull);
    expect(kids.value?.posterUrl, isNotNull);
    expect(calls, 1);
    expect(
      (await registry.dispatchPoster(
        ctx(isKids: true, isIncognito: true),
        lookup,
      ))
          .block,
      HutatsuMetadataDispatchBlock.incognito,
    );
    expect(
      (await registry.dispatchPoster(
        ctx(isKids: true, identityLoaded: false),
        lookup,
      ))
          .block,
      HutatsuMetadataDispatchBlock.identityNotLoaded,
    );
    expect(calls, 1);
  });
}
