import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-poster-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

Map<String, dynamic> sourceBlock(String id, String host,
        {bool nsfw = false}) =>
    {
      'id': id,
      'label': id,
      'kinds': ['poster', 'backdrop', 'logo'],
      'mediaKinds': ['movie', 'anime'],
      'hosts': [host],
      if (nsfw) 'nsfw': true,
    };

final entryBytes = utf8.encode(jsonEncode({
  'schemaVersion': 1,
  'id': 'contoh.poster',
  'version': '1.0.0',
  'kind': 'metadata',
  'runtime': 'declarative',
  'hooks': ['metadataProvide'],
  'poster': {
    'sources': [
      sourceBlock('sumber-utama', 'image.example.com'),
      sourceBlock('sumber-dewasa', 'adult.example.com', nsfw: true),
    ],
    'defaultSourceId': 'sumber-utama',
    'formats': ['jpg', 'png', 'webp'],
    'preferredLanguages': ['id', 'en'],
    'maxDecodeWidth': 1000,
    'maxDecodeHeight': 1500,
    'maxCacheBytes': 64 * 1024 * 1024,
    'maxCacheAgeDays': 30,
  },
}));

final manifest = HutatsuPluginManifest(
  schemaVersion: 1,
  id: 'contoh.poster',
  name: 'Contoh Poster',
  version: '1.0.0',
  kind: HutatsuPluginKind.metadata,
  capabilities: const [HutatsuPluginCapability.metadataProvide],
  entryUrl: 'https://plugins.example.com/poster/entry.json',
  artifactUrl: 'https://cdn.example.com/poster.zip',
  sha256: artifactHash,
  entrySha256: hutatsuPluginSha256Hex(entryBytes),
  nsfw: false,
  minAppVersion: '2.3.0',
);

HutatsuPluginGateContext ctx({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
}) =>
    HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: isIncognito,
      adultToggle18: false,
      currentAppVersion: '2.3.7',
      approvedCapabilities: const {
        HutatsuPluginCapability.metadataProvide,
      },
    );

HutatsuPluginExecutionResult prepare(HutatsuPluginGateContext context) =>
    hutatsuPluginPrepareExecution(
      context,
      HutatsuPluginExecutionRequest(
        manifest: manifest,
        artifactBytes: artifactBytes,
        entryBytes: entryBytes,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(manifest),
        enabledForProfile: true,
      ),
      phase: HutatsuPluginExecutionPhase.load,
    );

HutatsuPluginPosterCandidate candidate({
  String sourceId = 'sumber-utama',
  String url = 'https://image.example.com/poster/abc.jpg',
  bool nsfw = false,
}) =>
    HutatsuPluginPosterCandidate(
      sourceId: sourceId,
      kind: HutatsuPluginArtworkKind.poster,
      url: url,
      width: 1000,
      height: 1500,
      nsfw: nsfw,
    );

void main() {
  test('siklus92 seam poster nol gate Kids, sisa utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/metadata/'
      'hutatsu_plugin_poster_plan.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuPluginPosterDecision.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    final loaded = prepare(ctx());
    expect(loaded.isAllowed, isTrue, reason: loaded.message);
    final plan = loaded.plan!;

    HutatsuPluginPosterResult planPoster(
      HutatsuPluginGateContext context, {
      List<HutatsuPluginPosterCandidate>? candidates,
    }) =>
        hutatsuPluginPlanPoster(
          context: context,
          plan: plan,
          mediaKind: HutatsuMetadataMediaKind.movie,
          candidates: candidates ?? [candidate()],
        );

    // Konteks umur tidak memblokir planner poster.
    final planned = planPoster(ctx(isKids: true));
    expect(planned.isAllowed, isTrue, reason: planned.message);
    expect(
      planned.plan!
          .selectionFor(HutatsuPluginArtworkKind.poster)!
          .url,
      contains('abc'),
    );

    // Incognito/identitas tetap fail-closed pada
    // konteks itu, nol rencana bocor.
    final incognito = planPoster(ctx(isKids: true, isIncognito: true));
    expect(incognito.decision, HutatsuPluginPosterDecision.incognito);
    expect(incognito.plan, isNull);
    expect(
      planPoster(ctx(isKids: true, identityLoaded: false)).decision,
      HutatsuPluginPosterDecision.identityNotLoaded,
    );

    // NSFW tetap disaring toggle 18+ mati pada konteks
    // itu: flag kandidat maupun sumber dewasa.
    final flagged = planPoster(ctx(isKids: true), candidates: [
      candidate(nsfw: true),
      candidate(url: 'https://image.example.com/poster/aman.jpg'),
    ]);
    expect(flagged.isAllowed, isTrue);
    expect(
      flagged.plan!.selectionFor(HutatsuPluginArtworkKind.poster)!.url,
      contains('aman'),
    );
    expect(flagged.dropped[HutatsuPluginPosterDrop.nsfwFiltered], 1);
    final adultSource = planPoster(ctx(isKids: true), candidates: [
      candidate(
        sourceId: 'sumber-dewasa',
        url: 'https://adult.example.com/poster/abc.jpg',
      ),
    ]);
    expect(adultSource.decision, HutatsuPluginPosterDecision.noArtwork);
    expect(adultSource.dropped[HutatsuPluginPosterDrop.nsfwFiltered], 1);

    // Prepare konteks itu masih gateRejected via gate
    // fondasi bersama (residual stack, tidak disentuh).
    final prepared = prepare(ctx(isKids: true));
    expect(
      prepared.decision,
      HutatsuPluginExecutionDecision.gateRejected,
    );
    expect(
      prepared.gateResult!.decision,
      HutatsuPluginGateDecision.kidsProfile,
    );
  });
}
