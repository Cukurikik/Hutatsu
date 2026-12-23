import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-eq-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginManifest manifest({
  String id = 'contoh.eq',
  String version = '1.2.3',
  HutatsuPluginKind kind = HutatsuPluginKind.player,
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.playbackProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Contoh EQ',
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/eq/entry.json',
    artifactUrl: 'https://cdn.example.com/eq.zip',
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
  String currentAppVersion = '2.3.7',
  Set<HutatsuPluginCapability> approved = const {},
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: currentAppVersion,
    approvedCapabilities: approved,
  );
}

HutatsuPluginGateRequest gateRequest(
  HutatsuPluginManifest plugin, {
  HutatsuPluginGateAction action =
      HutatsuPluginGateAction.activate,
}) {
  return HutatsuPluginGateRequest(
    manifest: plugin,
    action: action,
    artifactBytes: fixtureBytes,
    consentBinding:
        HutatsuPluginConsentBinding.fromManifest(plugin),
  );
}

const dialogueGains = <double>[
  -4, -3, -1, 0, 1.5, 3, 3.5, 2.5, 1, 0,
];

Map<String, dynamic> presetJson({
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'schemaVersion': 1,
    'pluginId': 'contoh.eq',
    'pluginVersion': '1.2.3',
    'presetId': 'dialog-jelas',
    'name': 'Dialog Jelas',
    'target': 'dialogue',
    'bandGainsDb': dialogueGains,
    'preampDb': -2,
    ...extra,
  };
  for (final field in remove) {
    map.remove(field);
  }
  return map;
}

List<int> presetRaw(Map<String, dynamic> map) =>
    utf8.encode(jsonEncode(map));

HutatsuEqPluginPreset preset({
  String pluginId = 'contoh.eq',
  String pluginVersion = '1.2.3',
  String presetId = 'dialog-jelas',
  List<double> bandGainsDb = dialogueGains,
  double preampDb = -2,
  bool requestsNormalize = false,
  bool adult = false,
}) {
  return HutatsuEqPluginPreset(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    presetId: presetId,
    name: 'Dialog Jelas',
    target: HutatsuEqPluginTarget.dialogue,
    bandGainsDb: bandGainsDb,
    preampDb: preampDb,
    requestsNormalize: requestsNormalize,
    adult: adult,
  );
}

HutatsuEqPluginRegistry registryWith({
  HutatsuPluginManifest? plugin,
  List<HutatsuEqPluginPreset>? presets,
  HutatsuPluginGateContext? ctx,
}) {
  final registry = HutatsuEqPluginRegistry();
  final result = registry.register(
    context: ctx ?? context(),
    gateRequest: gateRequest(plugin ?? manifest()),
    presets: presets ?? [preset()],
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

HutatsuEqPlanResult plan(
  HutatsuEqPluginRegistry registry, {
  HutatsuPluginGateContext? ctx,
  bool optIn = true,
  bool userEqEnabled = true,
  double userMaxGainDb = 12,
  bool userNormalizeEnabled = false,
  bool adultItem = false,
}) {
  return registry.planEq(
    ctx ?? context(),
    pluginId: 'contoh.eq',
    presetId: 'dialog-jelas',
    optIn: optIn,
    userEqEnabled: userEqEnabled,
    userMaxGainDb: userMaxGainDb,
    userNormalizeEnabled: userNormalizeEnabled,
    adultItem: adultItem,
  );
}

void main() {
  group('parser preset EQ', () {
    test('preset sah terbaca utuh, bawaan aman', () {
      final result =
          hutatsuEqPluginParsePreset(presetRaw(presetJson()));
      expect(result.isOk, isTrue, reason: '${result.reject}');
      final parsed = result.preset!;
      expect(parsed.target, HutatsuEqPluginTarget.dialogue);
      expect(parsed.bandGainsDb, dialogueGains);
      expect(parsed.preampDb, -2);
      expect(parsed.requestsNormalize, isFalse);
      expect(parsed.combinedBoostDb, 1.5);
      expect(parsed.isLoudBoost, isFalse);
      // preamp tidak dinyatakan = 0 dB.
      final noPreamp = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(remove: ['preampDb'])),
      );
      expect(noPreamp.preset!.preampDb, 0);
      // Gain int JSON diterima sebagai dB utuh.
      final intGains = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(extra: {
          'bandGainsDb': [6, 4, 2, 0, 0, 0, 0, 0, 0, 0],
          'preampDb': 0,
        })),
      );
      expect(intGains.isOk, isTrue);
      expect(intGains.preset!.combinedBoostDb, 6);
      expect(intGains.preset!.isLoudBoost, isFalse);
    });

    test('kredensial, duplikat, field asing ditolak', () {
      final credential = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(extra: {'apiKey': 'x'})),
      );
      expect(
        credential.reject,
        HutatsuEqPresetReject.credentialField,
      );
      final duplicate = hutatsuEqPluginParsePreset(
        utf8.encode('{"schemaVersion":1,"schemaVersion":1}'),
      );
      expect(
        duplicate.reject,
        HutatsuEqPresetReject.duplicateKey,
      );
      // Frekuensi/volume/judul tidak punya field.
      for (final extra in [
        {'bandFrequenciesHz': [31, 62]},
        {'volumeBoost': 200},
        {'title': 'Judul Anime'},
        {'filter': 'equalizer=f=1000:width_type=o:g=5'},
        {'sourceUrl': 'https://example.com/eq'},
      ]) {
        final rejected = hutatsuEqPluginParsePreset(
          presetRaw(presetJson(extra: extra)),
        );
        expect(
          rejected.reject,
          HutatsuEqPresetReject.unknownField,
          reason: '$extra',
        );
      }
      final missing = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(remove: ['bandGainsDb'])),
      );
      expect(
        missing.reject,
        HutatsuEqPresetReject.missingField,
      );
    });

    test('band rusak: jumlah, rentang, kisi, tipe', () {
      HutatsuEqPresetReject? rejectFor(Object gains) {
        return hutatsuEqPluginParsePreset(
          presetRaw(presetJson(extra: {
            'bandGainsDb': gains,
          })),
        ).reject;
      }

      expect(
        rejectFor([1, 2, 3]),
        HutatsuEqPresetReject.badBandGains,
      );
      expect(
        rejectFor([0, 0, 0, 0, 0, 0, 0, 0, 0, 13]),
        HutatsuEqPresetReject.badBandGains,
      );
      expect(
        rejectFor([0, 0, 0, 0, 0, 0, 0, 0, 0, -12.5]),
        HutatsuEqPresetReject.badBandGains,
      );
      // Di luar kisi 0,5 dB ditolak, tidak dibulatkan.
      expect(
        rejectFor([0, 0, 0, 0, 0, 0, 0, 0, 0, 1.25]),
        HutatsuEqPresetReject.badBandGains,
      );
      expect(
        rejectFor([0, 0, 0, 0, 0, 0, 0, 0, 0, '5']),
        HutatsuEqPresetReject.badBandGains,
      );
      expect(
        rejectFor('dialog'),
        HutatsuEqPresetReject.badBandGains,
      );
      // Preset rata = pilihan kosong; preamp saja
      // adalah volume boost menyamar.
      expect(
        rejectFor([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        HutatsuEqPresetReject.badBandGains,
      );
      final preampOnly = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(extra: {
          'bandGainsDb': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
          'preampDb': 6,
        })),
      );
      expect(
        preampOnly.reject,
        HutatsuEqPresetReject.badBandGains,
      );
    });

    test('preamp dan headroom gabungan ditegakkan', () {
      HutatsuEqPresetResult parse(
        List<num> gains,
        num preamp,
      ) {
        return hutatsuEqPluginParsePreset(
          presetRaw(presetJson(extra: {
            'bandGainsDb': gains,
            'preampDb': preamp,
          })),
        );
      }

      expect(
        parse(dialogueGains, 6.5).reject,
        HutatsuEqPresetReject.badPreamp,
      );
      expect(
        parse(dialogueGains, -12.5).reject,
        HutatsuEqPresetReject.badPreamp,
      );
      expect(
        parse(dialogueGains, 0.25).reject,
        HutatsuEqPresetReject.badPreamp,
      );
      // Band +12 ditumpuk preamp +6 = +18 ditolak.
      expect(
        parse([12, 0, 0, 0, 0, 0, 0, 0, 0, 0], 6).reject,
        HutatsuEqPresetReject.badHeadroom,
      );
      // Tepat +12 gabungan diterima dan ditandai keras.
      final edge = parse([6, 0, 0, 0, 0, 0, 0, 0, 0, 0], 6);
      expect(edge.isOk, isTrue, reason: '${edge.reject}');
      expect(edge.preset!.combinedBoostDb, 12);
      expect(edge.preset!.isLoudBoost, isTrue);
      // Preamp negatif memberi ruang headroom.
      final room = parse(
        [12, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        -2,
      );
      expect(room.isOk, isTrue);
      expect(room.preset!.combinedBoostDb, 10);
    });

    test('sasaran/nama/identitas longgar ditolak', () {
      final badTarget = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(extra: {'target': 'bass'})),
      );
      expect(badTarget.reject, HutatsuEqPresetReject.badTarget);
      final official = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(extra: {
          'name': 'Hutatsu Official EQ',
        })),
      );
      expect(official.reject, HutatsuEqPresetReject.badName);
      final badId = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(extra: {
          'presetId': 'Dialog Jelas!',
        })),
      );
      expect(badId.reject, HutatsuEqPresetReject.badPresetId);
      final badNormalize = hutatsuEqPluginParsePreset(
        presetRaw(presetJson(extra: {
          'requestsNormalize': 'ya',
        })),
      );
      expect(
        badNormalize.reject,
        HutatsuEqPresetReject.badNormalize,
      );
      final tooLarge = hutatsuEqPluginParsePreset(
        List.filled(hutatsuEqPluginPresetMaxBytes + 1, 32),
      );
      expect(tooLarge.reject, HutatsuEqPresetReject.tooLarge);
    });
  });

  group('registry EQ', () {
    test('kind/capability/install/prioritas ditolak', () {
      final registry = HutatsuEqPluginRegistry();
      final wrongKind = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(kind: HutatsuPluginKind.reader),
        ),
        presets: [preset()],
      );
      expect(
        wrongKind.reject,
        HutatsuEqRegisterReject.notPlayerKind,
      );
      final noCapability = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest(capabilities: [])),
        presets: [preset()],
      );
      expect(
        noCapability.reject,
        HutatsuEqRegisterReject.missingPlaybackCapability,
      );
      final install = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(),
          action: HutatsuPluginGateAction.install,
        ),
        presets: [preset()],
      );
      expect(
        install.reject,
        HutatsuEqRegisterReject.installActionNotActivation,
      );
      final badPriority = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset()],
        priority: 101,
      );
      expect(
        badPriority.reject,
        HutatsuEqRegisterReject.badPriority,
      );
      expect(registry.length, 0);
    });

    test('preset manual rusak tetap diperiksa registry', () {
      final registry = HutatsuEqPluginRegistry();
      final flat = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [
          preset(bandGainsDb: List.filled(10, 0)),
        ],
      );
      expect(
        flat.reject,
        HutatsuEqRegisterReject.invalidPreset,
      );
      expect(
        flat.presetReject,
        HutatsuEqPresetReject.badBandGains,
      );
      final stacked = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [
          preset(
            bandGainsDb: const [
              12, 0, 0, 0, 0, 0, 0, 0, 0, 0,
            ],
            preampDb: 6,
          ),
        ],
      );
      expect(
        stacked.presetReject,
        HutatsuEqPresetReject.badHeadroom,
      );
      final mismatch = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(pluginVersion: '9.9.9')],
      );
      expect(
        mismatch.reject,
        HutatsuEqRegisterReject.presetIdentityMismatch,
      );
      final duplicate = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(), preset()],
      );
      expect(
        duplicate.reject,
        HutatsuEqRegisterReject.duplicatePresetId,
      );
      final adultNoNsfw = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(adult: true)],
      );
      expect(
        adultNoNsfw.reject,
        HutatsuEqRegisterReject.adultPresetNeedsNsfwPlugin,
      );
      expect(registry.length, 0);
    });

    test('gate fondasi Kids/incognito/identitas menolak', () {
      for (final ctx in [
        context(isKids: true),
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final registry = HutatsuEqPluginRegistry();
        final result = registry.register(
          context: ctx,
          gateRequest: gateRequest(manifest()),
          presets: [preset()],
        );
        expect(
          result.reject,
          HutatsuEqRegisterReject.gateDenied,
        );
        expect(registry.length, 0);
      }
    });

    test('daftar deterministik, dewasa tersembunyi', () {
      final registry = HutatsuEqPluginRegistry();
      final loud = preset(
        pluginId: 'contoh.bass',
        presetId: 'bass-keras',
        bandGainsDb: const [8, 6, 3, 0, 0, 0, 0, 0, 0, 0],
        preampDb: 2,
        requestsNormalize: true,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(
                manifest(id: 'contoh.bass'),
              ),
              presets: [loud],
              priority: 5,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              presets: [preset()],
              priority: -5,
            )
            .isOk,
        isTrue,
      );
      final listed = registry.listPresets(context());
      expect(listed.isBlocked, isFalse);
      expect(
        listed.presets.map((s) => s.presetId),
        ['dialog-jelas', 'bass-keras'],
      );
      expect(listed.presets.last.isLoudBoost, isTrue);
      expect(listed.presets.last.combinedBoostDb, 10);
      expect(listed.presets.last.requestsNormalize, isTrue);
      // Konteks terblokir: daftar kosong + alasan.
      final blocked = registry.listPresets(
        context(isIncognito: true),
      );
      expect(blocked.block, HutatsuEqPlanBlock.incognito);
      expect(blocked.presets, isEmpty);
      // Siklus83: konteks umur lama tidak memblokir seam.
      final ageContext = registry.listPresets(
        context(isKids: true),
      );
      expect(ageContext.isBlocked, isFalse);
      expect(ageContext.presets, hasLength(2));
    });
  });

  group('rencana EQ', () {
    test('rencana sah persis preset, bentuk hook player', () {
      final registry = registryWith();
      final result = plan(registry);
      expect(result.isPlanned, isTrue, reason: '${result.block}');
      final planned = result.plan!;
      expect(planned.bandGainsDb, dialogueGains);
      expect(planned.preampDb, -2);
      expect(planned.normalize, isFalse);
      expect(planned.wasClamped, isFalse);
      expect(planned.combinedBoostDb, 1.5);
      final hook = planned.asPlayerEqResult();
      expect(hook.bandGainsDb, dialogueGains);
      expect(hook.preampDb, -2);
      expect(
        () => planned.bandGainsDb.add(1),
        throwsUnsupportedError,
      );
    });

    test('opt-in dan toggle EQ pengguna wajib', () {
      final registry = registryWith();
      expect(
        plan(registry, optIn: false).block,
        HutatsuEqPlanBlock.notOptedIn,
      );
      expect(
        plan(registry, userEqEnabled: false).block,
        HutatsuEqPlanBlock.userEqDisabled,
      );
    });

    test('konteks runtime dicek ulang tiap rencana', () {
      final registry = registryWith();
      // Siklus83: konteks umur lama tidak memblokir seam.
      expect(
        plan(registry, ctx: context(isKids: true)).isPlanned,
        isTrue,
      );
      expect(
        plan(registry, ctx: context(isIncognito: true)).block,
        HutatsuEqPlanBlock.incognito,
      );
      expect(
        plan(
          registry,
          ctx: context(identityLoaded: false),
        ).block,
        HutatsuEqPlanBlock.identityNotLoaded,
      );
      // Versi aplikasi turun di bawah minAppVersion.
      expect(
        plan(
          registry,
          ctx: context(currentAppVersion: '2.2.0'),
        ).block,
        HutatsuEqPlanBlock.presetInactive,
      );
    });

    test('batas pengguna hanya memperketat, dihitung jujur', () {
      final registry = registryWith(
        presets: [
          preset(
            bandGainsDb: const [
              8, 6, 3, 0, -3, -6, -8, 0, 0, 0,
            ],
            preampDb: 4,
          ),
        ],
      );
      final capped = plan(registry, userMaxGainDb: 3);
      expect(capped.isPlanned, isTrue);
      final planned = capped.plan!;
      expect(planned.bandGainsDb, [
        3, 3, 3, 0, -3, -3, -3, 0, 0, 0,
      ]);
      expect(planned.preampDb, 3);
      expect(planned.clampedBands, 4);
      expect(planned.preampClamped, isTrue);
      expect(planned.wasClamped, isTrue);
      expect(planned.combinedBoostDb, 6);
      // Batas 0: pengguna mematikan semua boost/cut
      // preset; rencana rata dinyatakan terpotong.
      final zero = plan(registry, userMaxGainDb: 0);
      expect(zero.plan!.bandGainsDb, List.filled(10, 0.0));
      expect(zero.plan!.preampDb, 0);
      expect(zero.plan!.clampedBands, 6);
      // Preamp negatif juga dipangkas dua arah:
      // deviasi volume keseluruhan tidak melewati
      // batas pengguna.
      final cutRegistry = registryWith();
      final cut = plan(cutRegistry, userMaxGainDb: 1);
      expect(cut.plan!.preampDb, -1);
      expect(cut.plan!.preampClamped, isTrue);
      expect(cut.plan!.clampedBands, 6);
      // Batas rusak ditolak, bukan ditebak.
      for (final bad in [-1.0, 12.5, 1.25, double.nan]) {
        expect(
          plan(registry, userMaxGainDb: bad).block,
          HutatsuEqPlanBlock.invalidUserLimits,
          reason: '$bad',
        );
      }
    });

    test('normalisasi hanya preset DAN toggle pengguna', () {
      final registry = registryWith(
        presets: [preset(requestsNormalize: true)],
      );
      expect(
        plan(registry, userNormalizeEnabled: false)
            .plan!
            .normalize,
        isFalse,
      );
      expect(
        plan(registry, userNormalizeEnabled: true)
            .plan!
            .normalize,
        isTrue,
      );
      final noRequest = registryWith();
      expect(
        plan(noRequest, userNormalizeEnabled: true)
            .plan!
            .normalize,
        isFalse,
      );
    });

    test('item dewasa hanya preset dewasa + toggle 18+', () {
      final registry = registryWith();
      expect(
        plan(registry, adultItem: true).block,
        HutatsuEqPlanBlock.adultNeedsToggle,
      );
      expect(
        plan(
          registry,
          ctx: context(adultToggle18: true),
          adultItem: true,
        ).block,
        HutatsuEqPlanBlock.adultNotInPreset,
      );
      final adultRegistry = registryWith(
        plugin: manifest(nsfw: true),
        presets: [preset(adult: true)],
        ctx: context(adultToggle18: true),
      );
      // Toggle mati sesudah daftar: preset mati.
      expect(
        plan(adultRegistry).block,
        HutatsuEqPlanBlock.presetInactive,
      );
      expect(
        adultRegistry.listPresets(context()).presets,
        isEmpty,
      );
      final ok = plan(
        adultRegistry,
        ctx: context(adultToggle18: true),
        adultItem: true,
      );
      expect(ok.isPlanned, isTrue);
      expect(ok.plan!.adult, isTrue);
    });

    test('persetujuan sensitif dicabut mematikan plugin', () {
      final plugin = manifest(capabilities: const [
        HutatsuPluginCapability.playbackProvide,
        HutatsuPluginCapability.networkFetch,
      ]);
      final registry = registryWith(
        plugin: plugin,
        ctx: context(approved: {
          HutatsuPluginCapability.networkFetch,
        }),
      );
      expect(plan(registry).block,
          HutatsuEqPlanBlock.presetInactive);
      expect(
        plan(
          registry,
          ctx: context(approved: {
            HutatsuPluginCapability.networkFetch,
          }),
        ).isPlanned,
        isTrue,
      );
    });

    test('preset tak dikenal dan unregister fail-closed', () {
      final registry = registryWith();
      final unknown = registry.planEq(
        context(),
        pluginId: 'contoh.eq',
        presetId: 'tidak-ada',
        optIn: true,
        userEqEnabled: true,
        userMaxGainDb: 12,
        userNormalizeEnabled: false,
      );
      expect(unknown.block, HutatsuEqPlanBlock.presetNotFound);
      expect(registry.unregister('contoh.eq'), isTrue);
      expect(plan(registry).block,
          HutatsuEqPlanBlock.presetNotFound);
      expect(registry.listPresets(context()).presets, isEmpty);
    });
  });
}
