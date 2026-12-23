import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-katalog-fixture');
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

Map<String, dynamic> catalogBlock([Map<String, Object?>? overrides]) {
  return {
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
    ...?overrides,
  };
}

Map<String, dynamic> entryJson({
  String kind = 'extension',
  List<Object?> hooks = const ['catalogProvide'],
  Map<String, dynamic>? catalog,
  bool includeCatalog = true,
  Map<String, bool>? provides,
}) {
  return {
    'schemaVersion': 1,
    'id': 'contoh.katalog',
    'version': '1.0.0',
    'kind': kind,
    'runtime': 'declarative',
    'hooks': hooks,
    'provides': ?provides,
    if (includeCatalog) 'extensionCatalog': catalog ?? catalogBlock(),
  };
}

List<int> entryBytesOf([Map<String, dynamic>? map]) =>
    utf8.encode(jsonEncode(map ?? entryJson()));

HutatsuPluginManifest manifest({
  List<int>? entry,
  bool nsfw = false,
}) {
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
    entrySha256: hutatsuPluginSha256Hex(entry ?? entryBytesOf()),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.catalogProvide,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuPluginDeclarativePlan loadPlan({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? plugin,
  List<int>? entry,
}) {
  final effective = plugin ?? manifest(entry: entry);
  final result = hutatsuPluginPrepareExecution(
    ctx ?? context(),
    HutatsuPluginExecutionRequest(
      manifest: effective,
      artifactBytes: artifactBytes,
      entryBytes: entry ?? entryBytesOf(),
      consentBinding:
          HutatsuPluginConsentBinding.fromManifest(effective),
      enabledForProfile: true,
    ),
    phase: HutatsuPluginExecutionPhase.load,
  );
  expect(result.isAllowed, isTrue, reason: result.message);
  return result.plan!;
}

HutatsuPluginExtCatalogResult planCatalog({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginDeclarativePlan? plan,
  Set<HutatsuPluginExtCatalogOfficialBinding>? hostVerified,
  HutatsuPluginExtCatalogCategory? requestedCategory,
  HutatsuPluginExtCatalogHostCaps hostCaps =
      const HutatsuPluginExtCatalogHostCaps(),
}) {
  return hutatsuPluginPlanExtCatalog(
    context: ctx ?? context(),
    plan: plan ?? loadPlan(),
    hostVerifiedOfficialSources: hostVerified ??
        {
          const HutatsuPluginExtCatalogOfficialBinding(
            pluginId: 'contoh.katalog',
            sourceId: 'resmi-situs-a',
            indexUrl:
                'https://index.example.com/situs-a/catalog.json',
          ),
        },
    requestedCategory: requestedCategory,
    hostCaps: hostCaps,
  );
}

HutatsuPluginEntryReject? rejectOf(Map<String, dynamic> map) =>
    hutatsuPluginParseEntry(entryBytesOf(map)).reject;

void main() {
  group('profil katalog ekstensi deklaratif', () {
    test('entry sah memuat profil katalog terverifikasi hash', () {
      final plan = loadPlan();
      final profile = plan.extensionCatalogProfile;
      expect(profile, isNotNull);
      expect(profile!.sources, hasLength(3));
      final official = profile.sourceById('resmi-situs-a')!;
      expect(
        official.declaredTrust,
        HutatsuPluginExtCatalogTrust.officialManaged,
      );
      // Auto-update bawaan klaim resmi; berlaku hanya
      // sesudah verifikasi host di planner.
      expect(official.autoUpdate, isTrue);
      expect(official.refreshIntervalHours, 24);
      final community = profile.sourceById('komunitas-situs-b')!;
      expect(community.autoUpdate, isFalse);
      expect(community.refreshIntervalHours, isNull);
    });

    test('katalog di kind lain dan hook salah ditolak', () {
      expect(
        rejectOf(entryJson(kind: 'metadata')),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(entryJson(hooks: const ['searchProvide'])),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            hooks: const ['catalogProvide', 'downloadWrite'],
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            hooks: const ['catalogProvide', 'notificationShow'],
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    });

    test('field asing/kredensial di blok katalog ditolak', () {
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({'templateUrl': 'https://x.example/'}),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [sourceBlock({'apiKey': 'rahasia'})],
            }),
          ),
        ),
        HutatsuPluginEntryReject.credentialField,
      );
    });

    test('kepercayaan wajib eksplisit dan enum tertutup', () {
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock({'declaredTrust': 'verified'}),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock()..remove('declaredTrust'),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    });

    test('URL index wajib HTTPS kanonik bersih bukan blacklist', () {
      for (final badUrl in [
        'http://index.example.com/a.json',
        'https://index.example.com/a.json?v=2',
        'https://index.example.com/a.json#frag',
        'https://user@index.example.com/a.json',
        'https://127.0.0.1/a.json',
        'https://animeindo.cloud/a.json',
        'https://sub.myanimeku.com/a.json',
        'https://INDEX.example.com/a.json',
        'https://index.example.com/token/a.json',
      ]) {
        expect(
          rejectOf(
            entryJson(
              catalog: catalogBlock({
                'sources': [sourceBlock({'indexUrl': badUrl})],
              }),
            ),
          ),
          HutatsuPluginEntryReject.badExtensionCatalog,
          reason: badUrl,
        );
      }
    });

    test('kategori dan bahasa tertutup tanpa duplikat', () {
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock({
                  'categories': ['anime', 'dewasa'],
                }),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock({
                  'categories': ['anime', 'anime'],
                }),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock({
                  'languages': ['id', 'ID'],
                }),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock({
                  'languages': ['bukan bahasa!'],
                }),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    });

    test('id, siteId, dan URL index duplikat ditolak', () {
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [sourceBlock(), sourceBlock()],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock(),
                communityBlock({'siteId': 'situs-a'}),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock(),
                communityBlock({
                  'indexUrl':
                      'https://index.example.com/situs-a/catalog.json',
                }),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    });

    test('komunitas tidak boleh auto-update atau refresh otomatis',
        () {
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [communityBlock({'autoUpdate': true})],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                communityBlock({'refreshIntervalHours': 24}),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock({'refreshIntervalHours': 1}),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    });

    test('allowCommunitySources false menolak sumber komunitas', () {
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({'allowCommunitySources': false}),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    });

    test('label klaim resmi dan provides kontradiksi ditolak', () {
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                sourceBlock({'label': 'Hutatsu Official Catalog'}),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(provides: const {'extensionCatalog': false}),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            includeCatalog: false,
            provides: const {'extensionCatalog': true},
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    });

    test('sumber kosong atau terlalu banyak ditolak', () {
      expect(
        rejectOf(
          entryJson(catalog: catalogBlock({'sources': const []})),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
      expect(
        rejectOf(
          entryJson(
            catalog: catalogBlock({
              'sources': [
                for (var i = 0; i < 17; i++)
                  communityBlock({
                    'id': 'komunitas-$i',
                    'siteId': 'situs-$i',
                    'indexUrl':
                        'https://index.example.org/s$i/catalog.json',
                  }),
              ],
            }),
          ),
        ),
        HutatsuPluginEntryReject.badExtensionCatalog,
      );
    });
  });

  group('planner katalog ekstensi', () {
    test('resmi terverifikasi host terkelola otomatis', () {
      final result = planCatalog();
      expect(result.isAllowed, isTrue, reason: result.message);
      final plan = result.plan!;
      expect(plan.officialCount, 1);
      expect(plan.communityCount, 1);
      final official = plan.sources.first;
      expect(official.isVerifiedOfficial, isTrue);
      expect(official.autoManaged, isTrue);
      expect(official.autoUpdate, isTrue);
      expect(official.manualInstallOnly, isFalse);
      expect(official.refreshIntervalHours, 24);
    });

    test('komunitas manual berlabel belum terverifikasi', () {
      final result = planCatalog();
      final community = result.plan!.sources.last;
      expect(
        community.trustLabel,
        HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
      );
      expect(community.autoManaged, isFalse);
      expect(community.autoUpdate, isFalse);
      expect(community.manualInstallOnly, isTrue);
      expect(community.refreshIntervalHours, isNull);
    });

    test('klaim resmi tanpa verifikasi host dibuang utuh', () {
      final result = planCatalog(hostVerified: const {});
      expect(result.isAllowed, isTrue, reason: result.message);
      // Tidak tampil resmi dan tidak turun menjadi
      // komunitas: hanya sumber komunitas yang lolos.
      expect(result.plan!.officialCount, 0);
      expect(result.plan!.sources, hasLength(1));
      expect(
        result.dropped[
            HutatsuPluginExtCatalogDrop.unverifiedOfficialClaim],
        1,
      );
    });

    test('host bisa mematikan komunitas seluruhnya', () {
      final result = planCatalog(
        hostCaps: const HutatsuPluginExtCatalogHostCaps(
          allowCommunitySources: false,
        ),
      );
      expect(result.plan!.sources, hasLength(1));
      expect(result.plan!.communityCount, 0);
      expect(
        result.dropped[
            HutatsuPluginExtCatalogDrop.communityDisabledByHost],
        1,
      );
    });

    test('sumber NSFW disaring toggle mati, lolos toggle nyala', () {
      final filtered = planCatalog();
      expect(
        filtered.dropped[HutatsuPluginExtCatalogDrop.nsfwFiltered],
        1,
      );
      final allowed = planCatalog(
        ctx: context(adultToggle18: true),
      );
      expect(allowed.plan!.sources, hasLength(3));
      expect(allowed.plan!.sources.last.nsfw, isTrue);
    });

    test('konteks umur lolos seam, incognito/identitas ditahan',
        () {
      // Siklus97: gate umur seam catalog plan dicabut;
      // prepare konteks itu masih ditahan gate fondasi
      // (pin siklus97), rencana sah tidak diblokir seam.
      final planned = planCatalog(ctx: context(isKids: true));
      expect(planned.isAllowed, isTrue, reason: planned.message);
      expect(planned.plan!.sources, hasLength(2));
      expect(
        planCatalog(ctx: context(isIncognito: true)).decision,
        HutatsuPluginExtCatalogDecision.incognito,
      );
      expect(
        planCatalog(ctx: context(identityLoaded: false)).decision,
        HutatsuPluginExtCatalogDecision.identityNotLoaded,
      );
    });

    test('kemampuan belum disetujui dan plugin NSFW ditahan', () {
      expect(
        planCatalog(ctx: context(approved: const {})).decision,
        HutatsuPluginExtCatalogDecision.capabilityNotApproved,
      );
      final nsfwPlan = loadPlan(
        ctx: context(adultToggle18: true),
        plugin: manifest(nsfw: true),
      );
      expect(
        planCatalog(plan: nsfwPlan).decision,
        HutatsuPluginExtCatalogDecision.pluginNsfwBlocked,
      );
    });

    test('tanpa profil katalog planner menolak fail-closed', () {
      final entry = entryBytesOf(entryJson(includeCatalog: false));
      final plan = loadPlan(entry: entry);
      expect(
        planCatalog(plan: plan).decision,
        HutatsuPluginExtCatalogDecision.noCatalogProfile,
      );
    });

    test('filter kategori dan cap jumlah host terhitung', () {
      final animeOnly = planCatalog(
        requestedCategory: HutatsuPluginExtCatalogCategory.anime,
      );
      expect(animeOnly.plan!.sources, hasLength(1));
      expect(
        animeOnly.dropped[
            HutatsuPluginExtCatalogDrop.categoryNotDeclared],
        1,
      );
      final capped = planCatalog(
        hostCaps: const HutatsuPluginExtCatalogHostCaps(
          maxSources: 1,
        ),
      );
      expect(capped.plan!.sources, hasLength(1));
      expect(
        capped.dropped[
            HutatsuPluginExtCatalogDrop.overHostSourceCap],
        1,
      );
    });

    test('semua sumber tersaring adalah kosong jujur', () {
      final result = planCatalog(
        hostVerified: const {},
        hostCaps: const HutatsuPluginExtCatalogHostCaps(
          allowCommunitySources: false,
        ),
      );
      expect(result.isEmpty, isTrue);
      expect(result.plan, isNull);
      expect(result.dropped, isNotEmpty);
    });

    test('permintaan host tidak sah ditolak', () {
      expect(
        planCatalog(
          hostCaps: const HutatsuPluginExtCatalogHostCaps(
            maxSources: 0,
          ),
        ).decision,
        HutatsuPluginExtCatalogDecision.invalidRequest,
      );
      expect(
        planCatalog(
          hostVerified: {
            for (var i = 0; i < 257; i++)
              HutatsuPluginExtCatalogOfficialBinding(
                pluginId: 'contoh.katalog',
                sourceId: 'sumber-$i',
                indexUrl: 'https://index.example.com/s$i.json',
              ),
          },
        ).decision,
        HutatsuPluginExtCatalogDecision.invalidRequest,
      );
    });

    test('verifikasi resmi terikat plugin dan URL index persis', () {
      // Id sumber sama tetapi plugin atau URL beda:
      // peniruan id resmi tidak lolos sebagai resmi.
      for (final binding in [
        const HutatsuPluginExtCatalogOfficialBinding(
          pluginId: 'plugin.lain',
          sourceId: 'resmi-situs-a',
          indexUrl:
              'https://index.example.com/situs-a/catalog.json',
        ),
        const HutatsuPluginExtCatalogOfficialBinding(
          pluginId: 'contoh.katalog',
          sourceId: 'resmi-situs-a',
          indexUrl: 'https://index.example.com/lain/catalog.json',
        ),
      ]) {
        final result = planCatalog(hostVerified: {binding});
        expect(result.plan!.officialCount, 0);
        expect(
          result.dropped[
              HutatsuPluginExtCatalogDrop.unverifiedOfficialClaim],
          1,
        );
      }
    });

    test('label sumber tidak boleh mengklaim resmi', () {
      for (final label in ['Official Situs B', 'Situs Resmi B']) {
        expect(
          rejectOf(
            entryJson(
              catalog: catalogBlock({
                'sources': [communityBlock({'label': label})],
              }),
            ),
          ),
          HutatsuPluginEntryReject.badExtensionCatalog,
          reason: label,
        );
      }
    });

    test('rencana immutable dan log tanpa URL atau label', () {
      final plan = planCatalog().plan!;
      expect(
        () => plan.sources.add(plan.sources.first),
        throwsUnsupportedError,
      );
      expect(plan.logSummary, isNot(contains('example')));
      expect(plan.logSummary, isNot(contains('Situs')));
      expect(plan.logSummary, contains('official=1'));
    });
  });
}
