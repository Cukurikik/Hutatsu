import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-katalog-s97');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

Map<String, dynamic> sourceBlock([Map<String, Object?>? overrides]) {
  return {
    'id': 'resmi-situs-a',
    'siteId': 'situs-a',
    'label': 'Situs A',
    'declaredTrust': 'officialManaged',
    'indexUrl': 'https://index.example.com/situs-a/catalog.json',
    'categories': ['anime', 'manga'],
    'languages': ['id', 'en'],
    'refreshIntervalHours': 24,
    ...?overrides,
  };
}

Map<String, dynamic> communityBlock([Map<String, Object?>? overrides]) {
  return sourceBlock({
    'id': 'komunitas-situs-b',
    'siteId': 'situs-b',
    'label': 'Situs B Komunitas',
    'declaredTrust': 'community',
    'indexUrl': 'https://index.example.org/situs-b/catalog.json',
    'categories': ['manga'],
    'languages': ['id'],
  })
    ..remove('refreshIntervalHours')
    ..addAll(overrides ?? const {});
}

List<int> entryBytesOf() => utf8.encode(jsonEncode({
      'schemaVersion': 1,
      'id': 'contoh.katalog',
      'version': '1.0.0',
      'kind': 'extension',
      'runtime': 'declarative',
      'hooks': ['catalogProvide'],
      'extensionCatalog': {
        'sources': [
          sourceBlock(),
          communityBlock(),
          communityBlock({
            'id': 'komunitas-dewasa',
            'siteId': 'situs-dewasa',
            'label': 'Situs Dewasa',
            'indexUrl': 'https://index.example.net/dewasa/catalog.json',
            'nsfw': true,
          }),
        ],
      },
    }));

HutatsuPluginManifest manifest({bool nsfw = false}) {
  final entry = entryBytesOf();
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.katalog',
    name: 'Contoh Katalog',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [HutatsuPluginCapability.catalogProvide],
    entryUrl: 'https://plugins.example.com/katalog/entry.json',
    artifactUrl: 'https://cdn.example.com/katalog.zip',
    sha256: artifactHash,
    entrySha256: hutatsuPluginSha256Hex(entry),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext ctx({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.catalogProvide,
  },
}) =>
    HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: isIncognito,
      adultToggle18: adultToggle18,
      currentAppVersion: '2.3.7',
      approvedCapabilities: approved,
    );

HutatsuPluginExecutionResult prepare(
  HutatsuPluginGateContext context, {
  bool nsfw = false,
}) {
  final plugin = manifest(nsfw: nsfw);
  return hutatsuPluginPrepareExecution(
    context,
    HutatsuPluginExecutionRequest(
      manifest: plugin,
      artifactBytes: artifactBytes,
      entryBytes: entryBytesOf(),
      consentBinding: HutatsuPluginConsentBinding.fromManifest(plugin),
      enabledForProfile: true,
    ),
    phase: HutatsuPluginExecutionPhase.load,
  );
}

HutatsuPluginExtCatalogResult planCatalog(
  HutatsuPluginGateContext context, {
  HutatsuPluginDeclarativePlan? plan,
}) {
  return hutatsuPluginPlanExtCatalog(
    context: context,
    plan: plan ?? prepare(ctx()).plan!,
    hostVerifiedOfficialSources: {
      const HutatsuPluginExtCatalogOfficialBinding(
        pluginId: 'contoh.katalog',
        sourceId: 'resmi-situs-a',
        indexUrl: 'https://index.example.com/situs-a/catalog.json',
      ),
    },
  );
}

void main() {
  test('siklus97 seam catalog plan nol gate Kids, sisa utuh', () {
    final src = File(
      'lib/core/hutatsu_plugin/extension/'
      'hutatsu_plugin_extension_catalog_plan.dart',
    ).readAsStringSync();
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(
      HutatsuPluginExtCatalogDecision.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );

    // Konteks umur tidak memblokir rencana katalog sah;
    // sumber NSFW tetap tersaring toggle 18+ mati.
    final planned = planCatalog(ctx(isKids: true));
    expect(planned.isAllowed, isTrue, reason: planned.message);
    expect(planned.plan!.sources, hasLength(2));
    expect(
      planned.dropped[HutatsuPluginExtCatalogDrop.nsfwFiltered],
      1,
    );
    final adult = planCatalog(ctx(isKids: true, adultToggle18: true));
    expect(adult.isAllowed, isTrue, reason: adult.message);
    expect(adult.plan!.sources, hasLength(3));

    // Incognito/identitas/capability tetap fail-closed
    // pada konteks itu.
    expect(
      planCatalog(ctx(isKids: true, isIncognito: true)).decision,
      HutatsuPluginExtCatalogDecision.incognito,
    );
    expect(
      planCatalog(ctx(isKids: true, identityLoaded: false)).decision,
      HutatsuPluginExtCatalogDecision.identityNotLoaded,
    );
    expect(
      planCatalog(ctx(isKids: true, approved: const {})).decision,
      HutatsuPluginExtCatalogDecision.capabilityNotApproved,
    );

    // Plugin NSFW tetap butuh toggle 18+ di seam ini.
    final nsfwPlan = prepare(ctx(adultToggle18: true), nsfw: true).plan!;
    expect(
      planCatalog(ctx(isKids: true), plan: nsfwPlan).decision,
      HutatsuPluginExtCatalogDecision.pluginNsfwBlocked,
    );

    // Residual stack: prepare konteks itu masih
    // gateRejected/kidsProfile via gate fondasi bersama
    // (tidak disentuh siklus ini).
    final prepared = prepare(ctx(isKids: true));
    expect(
      prepared.decision,
      HutatsuPluginExecutionDecision.gateRejected,
    );
    expect(
      prepared.gateResult!.decision,
      HutatsuPluginGateDecision.kidsProfile,
    );
    expect(prepared.plan, isNull);
  });
}
