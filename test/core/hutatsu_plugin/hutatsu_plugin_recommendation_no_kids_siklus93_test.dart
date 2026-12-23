import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-rekomendasi-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

final manifest = HutatsuPluginManifest(
  schemaVersion: 1,
  id: 'contoh.rekomendasi',
  name: 'Contoh Rekomendasi',
  version: '1.2.3',
  kind: HutatsuPluginKind.metadata,
  capabilities: const [HutatsuPluginCapability.metadataProvide],
  entryUrl: 'https://plugins.example.com/rekomendasi/entry.json',
  artifactUrl: 'https://cdn.example.com/rekomendasi.zip',
  sha256: fixtureHash,
  entrySha256: fixtureHash,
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
      approvedCapabilities: const {},
    );

HutatsuRecommendationProfile profile() {
  final result = hutatsuRecommendationParseProfile(
    utf8.encode(jsonEncode({
      'schemaVersion': 1,
      'pluginId': 'contoh.rekomendasi',
      'pluginVersion': '1.2.3',
      'profileId': 'mirip-benih',
      'name': 'Mirip Benih',
      'mediaKinds': ['anime', 'manga'],
      'adult': false,
      'weights': {
        'genreAffinity': 50,
        'rating': 30,
        'popularity': 10,
        'recency': 10,
      },
      'genreBoosts': [
        {'genre': 'Action', 'weight': 20},
      ],
      'genreExcludes': ['Horror'],
      'minRatingPercent': 50,
      'limit': 10,
    })),
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return result.profile!;
}

HutatsuRecommendationCandidate candidate(String id, String title,
        {bool nsfw = false}) =>
    HutatsuRecommendationCandidate(
      id: id,
      title: title,
      kind: HutatsuMetadataMediaKind.anime,
      year: 2024,
      genres: const ['Action'],
      ratingScore: 8.5,
      popularityPercent: 90,
      nsfw: nsfw,
    );

void main() {
  test('siklus93 seam rekomendasi nol gate Kids, sisa utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/metadata/'
      'hutatsu_plugin_recommendation.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuRecommendationBlock.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    final registry = HutatsuRecommendationPluginRegistry();
    final registered = registry.register(
      context: ctx(),
      gateRequest: HutatsuPluginGateRequest(
        manifest: manifest,
        action: HutatsuPluginGateAction.activate,
        source: HutatsuPluginSource.officialIndex,
        artifactBytes: fixtureBytes,
      ),
      profiles: [profile()],
    );
    expect(registered.isOk, isTrue, reason: '${registered.reject}');

    HutatsuRecommendationRankResult rank(
      HutatsuPluginGateContext context, {
      List<HutatsuRecommendationCandidate>? candidates,
    }) =>
        registry.rank(
          context: context,
          pluginId: 'contoh.rekomendasi',
          profileId: 'mirip-benih',
          request: HutatsuRecommendationRankRequest(
            seedTitle: 'Benih Contoh',
            seedYear: 2023,
            seedGenres: const ['Action', 'Drama'],
            candidates: candidates ?? [candidate('a', 'Alpha')],
          ),
        );

    // Konteks umur tidak memblokir ranking/list profil.
    final ranked = rank(ctx(isKids: true));
    expect(ranked.isBlocked, isFalse, reason: '${ranked.block}');
    expect(ranked.items.map((i) => i.candidate.id), ['a']);
    expect(
      registry.listProfiles(ctx(isKids: true)).map((p) => p.profileId),
      ['mirip-benih'],
    );

    // Incognito/identitas tetap fail-closed pada konteks itu.
    final incognito = rank(ctx(isKids: true, isIncognito: true));
    expect(incognito.block, HutatsuRecommendationBlock.incognito);
    expect(incognito.items, isEmpty);
    expect(registry.listProfiles(ctx(isKids: true, isIncognito: true)),
        isEmpty);
    expect(
      rank(ctx(isKids: true, identityLoaded: false)).block,
      HutatsuRecommendationBlock.identityNotLoaded,
    );

    // NSFW tetap disaring toggle 18+ mati pada konteks itu.
    final filtered = rank(ctx(isKids: true), candidates: [
      candidate('x', 'Dewasa', nsfw: true),
      candidate('a', 'Alpha'),
    ]);
    expect(filtered.items.map((i) => i.candidate.id), ['a']);

    // Registrasi konteks itu masih gateDenied via gate fondasi
    // bersama (residual stack, tidak disentuh).
    final kidsRegister = HutatsuRecommendationPluginRegistry().register(
      context: ctx(isKids: true),
      gateRequest: HutatsuPluginGateRequest(
        manifest: manifest,
        action: HutatsuPluginGateAction.activate,
        source: HutatsuPluginSource.officialIndex,
        artifactBytes: fixtureBytes,
      ),
      profiles: [profile()],
    );
    expect(
      kidsRegister.reject,
      HutatsuRecommendationRegisterReject.gateDenied,
    );
    expect(
      kidsRegister.gateDecision,
      HutatsuPluginGateDecision.kidsProfile,
    );
  });
}
