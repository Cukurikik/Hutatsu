import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-pencarian-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginManifest manifest({
  String id = 'contoh.pencarian',
  String version = '1.2.3',
  HutatsuPluginKind kind = HutatsuPluginKind.extension,
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.searchProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Contoh Pencarian',
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/search/entry.json',
    artifactUrl: 'https://cdn.example.com/search.zip',
    sha256: fixtureHash,
    entrySha256: fixtureHash,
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
    HutatsuPluginCapability.searchProvide,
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

HutatsuPluginGateRequest gateRequest(
  HutatsuPluginManifest plugin, {
  HutatsuPluginGateAction action =
      HutatsuPluginGateAction.activate,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  bool warning = false,
  bool consent = false,
  String? sideloadHash,
  bool useBinding = true,
}) {
  final needsBinding = plugin.sensitiveCapabilities.isNotEmpty ||
      action == HutatsuPluginGateAction.sideload ||
      source == HutatsuPluginSource.manualSideload;
  return HutatsuPluginGateRequest(
    manifest: plugin,
    action: action,
    source: source,
    artifactBytes: fixtureBytes,
    consentBinding: useBinding && needsBinding
        ? HutatsuPluginConsentBinding.fromManifest(plugin)
        : null,
    sideloadWarningAcknowledged: warning,
    sideloadExplicitConsent: consent,
    sideloadExpectedSha256: sideloadHash,
  );
}

Map<String, dynamic> presetJson({
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'schemaVersion': 1,
    'pluginId': 'contoh.pencarian',
    'pluginVersion': '1.2.3',
    'presetId': 'aksi-terbaru',
    'name': 'Aksi Terbaru',
    'genres': ['Action'],
    'excludeGenres': ['Horror'],
    'yearFrom': 2020,
    'yearTo': 2026,
    'season': 'winter',
    'format': 'tv',
    'status': 'finished',
    'sort': 'newest',
    'minScore': 70,
    'transform': {
      'ops': ['collapseWhitespace', 'lowercase'],
      'synonyms': {'sf': 'science fiction'},
    },
    ...extra,
  };
  for (final field in remove) {
    map.remove(field);
  }
  return map;
}

List<int> presetRaw(Map<String, dynamic> map) =>
    utf8.encode(jsonEncode(map));

HutatsuSearchPluginPreset preset({
  String pluginId = 'contoh.pencarian',
  String pluginVersion = '1.2.3',
  String presetId = 'aksi-terbaru',
  bool adult = false,
  List<String> genres = const ['Action'],
}) {
  return HutatsuSearchPluginPreset(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    presetId: presetId,
    name: 'Aksi Terbaru',
    genres: genres,
    sort: HutatsuSearchPluginSort.newest,
    adult: adult,
    transform: HutatsuSearchPluginQueryTransform(
      ops: const [
        HutatsuSearchPluginQueryOp.collapseWhitespace,
        HutatsuSearchPluginQueryOp.lowercase,
      ],
      synonyms: const {'sf': 'science fiction'},
    ),
  );
}

HutatsuSearchPluginRegistry registryWith({
  HutatsuPluginManifest? plugin,
  List<HutatsuSearchPluginPreset>? presets,
  HutatsuPluginGateContext? ctx,
  int priority = 0,
}) {
  final registry = HutatsuSearchPluginRegistry();
  final result = registry.register(
    context: ctx ?? context(),
    gateRequest: gateRequest(plugin ?? manifest()),
    presets: presets ?? [preset()],
    priority: priority,
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

void main() {
  group('parser preset pencarian', () {
    test('preset sah terbaca utuh', () {
      final result =
          hutatsuSearchPluginParsePreset(presetRaw(presetJson()));
      expect(result.isOk, isTrue, reason: '${result.reject}');
      final parsed = result.preset!;
      expect(parsed.pluginId, 'contoh.pencarian');
      expect(parsed.presetId, 'aksi-terbaru');
      expect(parsed.genres, ['Action']);
      expect(parsed.excludeGenres, ['Horror']);
      expect(parsed.yearFrom, 2020);
      expect(parsed.yearTo, 2026);
      expect(parsed.season, HutatsuSearchPluginSeason.winter);
      expect(parsed.format, HutatsuSearchPluginFormat.tv);
      expect(parsed.status, HutatsuSearchPluginStatus.finished);
      expect(parsed.sort, HutatsuSearchPluginSort.newest);
      expect(parsed.minScore, 70);
      expect(parsed.adult, isFalse);
      expect(parsed.transform.synonyms, {'sf': 'science fiction'});
    });

    test('field asing, hilang, skema longgar ditolak', () {
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {'surprise': true})),
        ).reject,
        HutatsuSearchPresetReject.unknownField,
      );
      for (final field in [
        'schemaVersion',
        'pluginId',
        'pluginVersion',
        'presetId',
        'name',
      ]) {
        expect(
          hutatsuSearchPluginParsePreset(
            presetRaw(presetJson(remove: [field])),
          ).reject,
          HutatsuSearchPresetReject.missingField,
          reason: field,
        );
      }
      for (final schema in [0, 2, '1', 1.0, true]) {
        expect(
          hutatsuSearchPluginParsePreset(
            presetRaw(presetJson(extra: {'schemaVersion': schema})),
          ).reject,
          HutatsuSearchPresetReject.badSchemaVersion,
          reason: '$schema',
        );
      }
    });

    test('kunci duplikat dan field kredensial ditolak', () {
      final duplicate = utf8.encode(
        '{"schemaVersion":1,"schemaVersion":1,'
        '"pluginId":"contoh.pencarian",'
        '"pluginVersion":"1.2.3","presetId":"aksi-terbaru",'
        '"name":"Aksi","genres":["Action"]}',
      );
      expect(
        hutatsuSearchPluginParsePreset(duplicate).reject,
        HutatsuSearchPresetReject.duplicateKey,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {
            'transform': {
              'synonyms': {'apiKey': 'rahasia'},
            },
          })),
        ).reject,
        HutatsuSearchPresetReject.credentialField,
      );
    });

    test('genre asing, tumpang tindih, dewasa tanpa adult '
        'ditolak', () {
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {
            'genres': ['BukanGenre'],
          })),
        ).reject,
        HutatsuSearchPresetReject.unknownGenre,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {
            'excludeGenres': ['Action'],
          })),
        ).reject,
        HutatsuSearchPresetReject.genreOverlap,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {
            'genres': ['Hentai'],
          })),
        ).reject,
        HutatsuSearchPresetReject.adultGenreNeedsAdultPreset,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {
            'genres': ['Action', 'Action'],
          })),
        ).reject,
        HutatsuSearchPresetReject.badGenres,
      );
    });

    test('rentang tahun, skor, enum rusak ditolak', () {
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {'yearFrom': 2027})),
        ).reject,
        HutatsuSearchPresetReject.badYearRange,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {'minScore': 101})),
        ).reject,
        HutatsuSearchPresetReject.badMinScore,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {'minScore': 70.5})),
        ).reject,
        HutatsuSearchPresetReject.badMinScore,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {'sort': 'acak'})),
        ).reject,
        HutatsuSearchPresetReject.badSort,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {'adult': 'ya'})),
        ).reject,
        HutatsuSearchPresetReject.badAdult,
      );
    });

    test('transform rusak dan preset kosong ditolak', () {
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {
            'transform': {
              'ops': ['jalankanKode'],
            },
          })),
        ).reject,
        HutatsuSearchPresetReject.badTransform,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {
            'transform': {
              'synonyms': {'SF': 'science fiction'},
            },
          })),
        ).reject,
        HutatsuSearchPresetReject.badTransform,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(extra: {
            'transform': {
              'synonyms': {'movie': 'hentai'},
            },
          })),
        ).reject,
        HutatsuSearchPresetReject.badTransform,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          presetRaw(presetJson(
            remove: [
              'genres',
              'excludeGenres',
              'yearFrom',
              'yearTo',
              'season',
              'format',
              'status',
              'sort',
              'minScore',
              'transform',
            ],
          )),
        ).reject,
        HutatsuSearchPresetReject.emptyPreset,
      );
    });

    test('byte rusak dan dokumen terlalu besar ditolak', () {
      expect(
        hutatsuSearchPluginParsePreset(const [0xff, 0xfe]).reject,
        HutatsuSearchPresetReject.invalidBytes,
      );
      expect(
        hutatsuSearchPluginParsePreset(
          List.filled(hutatsuSearchPluginPresetMaxBytes + 1, 0x20),
        ).reject,
        HutatsuSearchPresetReject.tooLarge,
      );
    });
  });

  group('registry plugin pencarian', () {
    test('searchProvide sensitif: tanpa persetujuan gate '
        'menolak', () {
      expect(
        HutatsuPluginCapability.searchProvide.isSensitive,
        isTrue,
      );
      final registry = HutatsuSearchPluginRegistry();
      final noApproval = registry.register(
        context: context(approved: const {}),
        gateRequest: gateRequest(manifest()),
        presets: [preset()],
      );
      expect(noApproval.reject, HutatsuSearchRegisterReject.gateDenied);
      expect(
        noApproval.gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      final noBinding = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest(), useBinding: false),
        presets: [preset()],
      );
      expect(noBinding.reject, HutatsuSearchRegisterReject.gateDenied);
      expect(
        noBinding.gateDecision,
        HutatsuPluginGateDecision.consentBindingMissing,
      );
      expect(registry.length, 0);
    });

    test('kind salah, tanpa kemampuan, aksi install ditolak',
        () {
      final registry = HutatsuSearchPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(
                kind: HutatsuPluginKind.player,
                capabilities: const [
                  HutatsuPluginCapability.playbackProvide,
                ],
              )),
              presets: [preset()],
            )
            .reject,
        HutatsuSearchRegisterReject.notExtensionKind,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(
                capabilities: const [
                  HutatsuPluginCapability.catalogProvide,
                ],
              )),
              presets: [preset()],
            )
            .reject,
        HutatsuSearchRegisterReject.missingSearchCapability,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(
                manifest(),
                action: HutatsuPluginGateAction.install,
              ),
              presets: [preset()],
            )
            .reject,
        HutatsuSearchRegisterReject.installActionNotActivation,
      );
    });

    test('identitas preset beda dan preset dewasa di plugin '
        'non-NSFW ditolak', () {
      final registry = HutatsuSearchPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              presets: [preset(pluginVersion: '9.9.9')],
            )
            .reject,
        HutatsuSearchRegisterReject.presetIdentityMismatch,
      );
      expect(
        registry
            .register(
              context: context(adultToggle18: true),
              gateRequest: gateRequest(manifest()),
              presets: [
                preset(adult: true, genres: const ['Hentai']),
              ],
            )
            .reject,
        HutatsuSearchRegisterReject.adultPresetNeedsNsfwPlugin,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              presets: [preset(), preset()],
            )
            .reject,
        HutatsuSearchRegisterReject.duplicatePresetId,
      );
    });

    test('Kids/incognito/identitas belum termuat ditolak gate',
        () {
      for (final ctx in [
        context(isKids: true),
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final registry = HutatsuSearchPluginRegistry();
        final result = registry.register(
          context: ctx,
          gateRequest: gateRequest(manifest()),
          presets: [preset()],
        );
        expect(
          result.reject,
          HutatsuSearchRegisterReject.gateDenied,
        );
        expect(registry.length, 0);
      }
    });

    test('preset sah terdaftar, daftar dan terapkan jalan', () {
      final registry = registryWith();
      expect(registry.pluginIds, ['contoh.pencarian']);
      final list = registry.listPresets(context());
      expect(list.isBlocked, isFalse);
      expect(list.presets.single.presetId, 'aksi-terbaru');
      expect(list.presets.single.adult, isFalse);

      final applied = registry.applyPreset(
        context(),
        pluginId: 'contoh.pencarian',
        presetId: 'aksi-terbaru',
        userQuery: '  SF   Movie  ',
      );
      expect(applied.isApplied, isTrue);
      expect(applied.query, 'science fiction movie');
      expect(applied.filter!.genres, ['Action']);
      expect(applied.filter!.sort, HutatsuSearchPluginSort.newest);
      expect(applied.filter!.adult, isFalse);
    });

    test('sinonim kata-utuh satu lintasan, tidak berantai', () {
      final registry = registryWith(presets: [
        HutatsuSearchPluginPreset(
          pluginId: 'contoh.pencarian',
          pluginVersion: '1.2.3',
          presetId: 'sinonim-uji',
          name: 'Sinonim Uji',
          transform: HutatsuSearchPluginQueryTransform(
            synonyms: const {'a': 'b', 'b': 'c'},
          ),
        ),
      ]);
      final applied = registry.applyPreset(
        context(),
        pluginId: 'contoh.pencarian',
        presetId: 'sinonim-uji',
        userQuery: 'a b ab',
      );
      expect(applied.query, 'b c ab');
    });

    test('konteks runtime terblokir sebelum query disentuh',
        () {
      final registry = registryWith();
      final cases = <(HutatsuPluginGateContext,
          HutatsuSearchApplyBlock)>[
        (
          context(identityLoaded: false),
          HutatsuSearchApplyBlock.identityNotLoaded,
        ),
        (
          context(isIncognito: true),
          HutatsuSearchApplyBlock.incognito,
        ),
      ];
      for (final (ctx, block) in cases) {
        final applied = registry.applyPreset(
          ctx,
          pluginId: 'contoh.pencarian',
          presetId: 'aksi-terbaru',
          userQuery: 'query dewasa rahasia',
        );
        expect(applied.block, block);
        expect(applied.query, isNull);
        expect(registry.listPresets(ctx).presets, isEmpty);
      }
      // Konteks umur tidak lagi memblokir seam ini;
      // incognito pada konteks itu tetap memblokir.
      final kidsApplied = registry.applyPreset(
        context(isKids: true),
        pluginId: 'contoh.pencarian',
        presetId: 'aksi-terbaru',
        userQuery: '  SF   Movie  ',
      );
      expect(kidsApplied.isApplied, isTrue);
      expect(kidsApplied.query, 'science fiction movie');
      final kidsIncognito = registry.applyPreset(
        context(isKids: true, isIncognito: true),
        pluginId: 'contoh.pencarian',
        presetId: 'aksi-terbaru',
        userQuery: 'query dewasa rahasia',
      );
      expect(kidsIncognito.block, HutatsuSearchApplyBlock.incognito);
      expect(kidsIncognito.query, isNull);
      final listed = registry.listPresets(context(isKids: true));
      expect(listed.isBlocked, isFalse);
      expect(listed.presets, hasLength(1));
      final listedIncognito = registry.listPresets(
        context(isKids: true, isIncognito: true),
      );
      expect(listedIncognito.isBlocked, isTrue);
      expect(listedIncognito.presets, isEmpty);
    });

    test('persetujuan dicabut mematikan preset saat runtime',
        () {
      final registry = registryWith();
      final applied = registry.applyPreset(
        context(approved: const {}),
        pluginId: 'contoh.pencarian',
        presetId: 'aksi-terbaru',
        userQuery: 'aksi',
      );
      expect(applied.block, HutatsuSearchApplyBlock.presetInactive);
      expect(registry.listPresets(context(approved: const {}))
          .presets, isEmpty);
    });

    test('preset dewasa hanya aktif toggle 18+ menyala', () {
      final adultPlugin = manifest(nsfw: true);
      final registry = registryWith(
        plugin: adultPlugin,
        presets: [
          preset(adult: true, genres: const ['Hentai']),
          preset(presetId: 'umum'),
        ],
        ctx: context(adultToggle18: true),
      );
      final off = registry.listPresets(context());
      expect(off.presets, isEmpty);
      final on = registry.listPresets(context(adultToggle18: true));
      expect(on.presets.map((p) => p.presetId),
          ['aksi-terbaru', 'umum']);
      final appliedOff = registry.applyPreset(
        context(),
        pluginId: 'contoh.pencarian',
        presetId: 'aksi-terbaru',
        userQuery: 'dewasa',
      );
      expect(
        appliedOff.block,
        HutatsuSearchApplyBlock.presetInactive,
      );
      final appliedOn = registry.applyPreset(
        context(adultToggle18: true),
        pluginId: 'contoh.pencarian',
        presetId: 'aksi-terbaru',
        userQuery: 'dewasa',
      );
      expect(appliedOn.isApplied, isTrue);
      expect(appliedOn.filter!.adult, isTrue);
      expect(appliedOn.filter!.genres, ['Hentai']);
    });

    test('query rusak, kosong, terlalu panjang ditolak tanpa '
        'gema', () {
      final registry = registryWith();
      for (final query in [
        '   ',
        'aksi\u202Etersembunyi',
        'aksi\u200Ftersembunyi',
        'a' * (hutatsuSearchPluginMaxQueryLength + 1),
      ]) {
        final applied = registry.applyPreset(
          context(),
          pluginId: 'contoh.pencarian',
          presetId: 'aksi-terbaru',
          userQuery: query,
        );
        expect(applied.block, HutatsuSearchApplyBlock.invalidQuery);
        expect(applied.query, isNull);
      }
      final missing = registry.applyPreset(
        context(),
        pluginId: 'contoh.pencarian',
        presetId: 'tidak-ada',
        userQuery: 'aksi',
      );
      expect(missing.block, HutatsuSearchApplyBlock.presetNotFound);
    });

    test('sideload butuh peringatan, persetujuan, hash eksplisit',
        () {
      final registry = HutatsuSearchPluginRegistry();
      final denied = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(),
          action: HutatsuPluginGateAction.sideload,
          source: HutatsuPluginSource.manualSideload,
        ),
        presets: [preset()],
      );
      expect(denied.reject, HutatsuSearchRegisterReject.gateDenied);
      final allowed = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(),
          action: HutatsuPluginGateAction.sideload,
          source: HutatsuPluginSource.manualSideload,
          warning: true,
          consent: true,
          sideloadHash: fixtureHash,
        ),
        presets: [preset()],
      );
      expect(allowed.isOk, isTrue, reason: '${allowed.reject}');
    });
  });
}
