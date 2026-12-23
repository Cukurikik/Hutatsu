import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-skip-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginManifest manifest({
  String id = 'contoh.skip',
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
    name: 'Contoh Skip',
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/skip/entry.json',
    artifactUrl: 'https://cdn.example.com/skip.zip',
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

Map<String, dynamic> presetJson({
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'schemaVersion': 1,
    'pluginId': 'contoh.skip',
    'pluginVersion': '1.2.3',
    'presetId': 'intro-rapi',
    'name': 'Intro Rapi',
    'kinds': ['intro', 'recap', 'credits'],
    'sources': ['mediaChapters', 'hostManual'],
    'buttonKinds': ['intro', 'recap', 'credits'],
    'autoKinds': ['intro'],
    'startTrimMs': 500,
    'endTrimMs': 250,
    ...extra,
  };
  for (final field in remove) {
    map.remove(field);
  }
  return map;
}

List<int> presetRaw(Map<String, dynamic> map) =>
    utf8.encode(jsonEncode(map));

HutatsuSkipPluginPreset preset({
  String pluginId = 'contoh.skip',
  String pluginVersion = '1.2.3',
  String presetId = 'intro-rapi',
  List<HutatsuSkipPluginSource> sources = const [
    HutatsuSkipPluginSource.mediaChapters,
    HutatsuSkipPluginSource.hostManual,
  ],
  List<HutatsuSkipPluginKind> buttonKinds = const [
    HutatsuSkipPluginKind.intro,
    HutatsuSkipPluginKind.recap,
    HutatsuSkipPluginKind.credits,
  ],
  List<HutatsuSkipPluginKind> autoKinds = const [
    HutatsuSkipPluginKind.intro,
  ],
  int startTrimMs = 500,
  int endTrimMs = 250,
  bool adult = false,
}) {
  return HutatsuSkipPluginPreset(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    presetId: presetId,
    name: 'Intro Rapi',
    kinds: const [
      HutatsuSkipPluginKind.intro,
      HutatsuSkipPluginKind.recap,
      HutatsuSkipPluginKind.credits,
    ],
    sources: sources,
    buttonKinds: buttonKinds,
    autoKinds: autoKinds,
    startTrimMs: startTrimMs,
    endTrimMs: endTrimMs,
    adult: adult,
  );
}

HutatsuSkipPluginRegistry registryWith({
  HutatsuPluginManifest? plugin,
  List<HutatsuSkipPluginPreset>? presets,
  HutatsuPluginGateContext? ctx,
}) {
  final registry = HutatsuSkipPluginRegistry();
  final result = registry.register(
    context: ctx ?? context(),
    gateRequest: gateRequest(plugin ?? manifest()),
    presets: presets ?? [preset()],
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

const introCandidate = HutatsuSkipPluginCandidate(
  kind: HutatsuSkipPluginKind.intro,
  startMs: 60000,
  endMs: 150000,
  source: HutatsuSkipPluginSource.mediaChapters,
);

HutatsuSkipPlanResult plan(
  HutatsuSkipPluginRegistry registry, {
  HutatsuPluginGateContext? ctx,
  bool optIn = true,
  int durationMs = 1400000,
  int positionMs = 70000,
  List<HutatsuSkipPluginCandidate> candidates = const [
    introCandidate,
  ],
  bool userButtonEnabled = true,
  Set<HutatsuSkipPluginKind> userAutoKinds = const {},
  Set<int> firedStartMs = const {},
  bool adultItem = false,
}) {
  return registry.planSkip(
    ctx ?? context(),
    pluginId: 'contoh.skip',
    presetId: 'intro-rapi',
    optIn: optIn,
    durationMs: durationMs,
    positionMs: positionMs,
    candidates: candidates,
    userButtonEnabled: userButtonEnabled,
    userAutoKinds: userAutoKinds,
    firedStartMs: firedStartMs,
    adultItem: adultItem,
  );
}

void main() {
  group('parser preset skip', () {
    test('preset sah terbaca utuh, bawaan tanpa auto', () {
      final result =
          hutatsuSkipPluginParsePreset(presetRaw(presetJson()));
      expect(result.isOk, isTrue, reason: '${result.reject}');
      final parsed = result.preset!;
      expect(parsed.kinds, [
        HutatsuSkipPluginKind.intro,
        HutatsuSkipPluginKind.recap,
        HutatsuSkipPluginKind.credits,
      ]);
      expect(parsed.autoKinds, [HutatsuSkipPluginKind.intro]);
      expect(parsed.startTrimMs, 500);
      expect(parsed.minSegmentMs, 3000);
      expect(parsed.maxSegmentMs, 600000);
      expect(parsed.usesNetworkSource, isFalse);
      // autoKinds tidak dinyatakan = tidak meminta auto.
      final noAuto = hutatsuSkipPluginParsePreset(
        presetRaw(presetJson(remove: ['autoKinds'])),
      );
      expect(noAuto.preset!.autoKinds, isEmpty);
      expect(noAuto.preset!.requestsAutoSkip, isFalse);
    });

    test('kredensial, duplikat, penanda per judul ditolak', () {
      final credential = hutatsuSkipPluginParsePreset(
        presetRaw(presetJson(extra: {'apiKey': 'x'})),
      );
      expect(
        credential.reject,
        HutatsuSkipPresetReject.credentialField,
      );
      final duplicate = hutatsuSkipPluginParsePreset(
        utf8.encode('{"schemaVersion":1,"schemaVersion":1}'),
      );
      expect(
        duplicate.reject,
        HutatsuSkipPresetReject.duplicateKey,
      );
      // Penanda per judul / label bebas tidak punya field.
      for (final extra in [
        {'title': 'Judul Anime'},
        {'segments': []},
        {'buttonLabel': 'Lewati Saja'},
        {'sourceUrl': 'https://example.com/skip'},
      ]) {
        final rejected = hutatsuSkipPluginParsePreset(
          presetRaw(presetJson(extra: extra)),
        );
        expect(
          rejected.reject,
          HutatsuSkipPresetReject.unknownField,
          reason: '$extra',
        );
      }
      final missing = hutatsuSkipPluginParsePreset(
        presetRaw(presetJson(remove: ['buttonKinds'])),
      );
      expect(
        missing.reject,
        HutatsuSkipPresetReject.missingField,
      );
    });

    test('jenis/sumber longgar dan subset rusak ditolak', () {
      final badKind = hutatsuSkipPluginParsePreset(
        presetRaw(presetJson(extra: {
          'kinds': ['opening'],
        })),
      );
      expect(badKind.reject, HutatsuSkipPresetReject.badKinds);
      final dupKind = hutatsuSkipPluginParsePreset(
        presetRaw(presetJson(extra: {
          'kinds': ['intro', 'intro'],
        })),
      );
      expect(dupKind.reject, HutatsuSkipPresetReject.badKinds);
      final badSource = hutatsuSkipPluginParsePreset(
        presetRaw(presetJson(extra: {
          'sources': ['aniskip'],
        })),
      );
      expect(
        badSource.reject,
        HutatsuSkipPresetReject.badSources,
      );
      // buttonKinds di luar kinds.
      final outside = hutatsuSkipPluginParsePreset(
        presetRaw(presetJson(extra: {
          'kinds': ['intro'],
          'buttonKinds': ['credits'],
          'autoKinds': [],
        })),
      );
      expect(
        outside.reject,
        HutatsuSkipPresetReject.badButtonKinds,
      );
      // Preset kosong: tanpa tombol dan tanpa auto.
      final empty = hutatsuSkipPluginParsePreset(
        presetRaw(presetJson(extra: {
          'buttonKinds': [],
          'autoKinds': [],
        })),
      );
      expect(
        empty.reject,
        HutatsuSkipPresetReject.badButtonKinds,
      );
    });

    test('trim dan rentang segmen di luar cap ditolak', () {
      for (final (extra, reject) in [
        (
          {'startTrimMs': 5001},
          HutatsuSkipPresetReject.badStartTrim,
        ),
        (
          {'startTrimMs': 1.5},
          HutatsuSkipPresetReject.badStartTrim,
        ),
        (
          {'endTrimMs': -1},
          HutatsuSkipPresetReject.badEndTrim,
        ),
        (
          {'minSegmentMs': 999},
          HutatsuSkipPresetReject.badMinSegment,
        ),
        (
          {'maxSegmentMs': 600001},
          HutatsuSkipPresetReject.badMaxSegment,
        ),
        (
          {'minSegmentMs': 30000, 'maxSegmentMs': 10000},
          HutatsuSkipPresetReject.badMaxSegment,
        ),
        ({'adult': 'ya'}, HutatsuSkipPresetReject.badAdult),
      ]) {
        final result = hutatsuSkipPluginParsePreset(
          presetRaw(presetJson(extra: extra)),
        );
        expect(result.reject, reject, reason: '$extra');
      }
    });

    test('petakan tipe aplikasi persis, bukan substring', () {
      expect(
        hutatsuSkipPluginKindFromAppType('op'),
        HutatsuSkipPluginKind.intro,
      );
      expect(
        hutatsuSkipPluginKindFromAppType('mixed-op'),
        HutatsuSkipPluginKind.intro,
      );
      expect(
        hutatsuSkipPluginKindFromAppType('mixed-ed'),
        HutatsuSkipPluginKind.credits,
      );
      expect(
        hutatsuSkipPluginKindFromAppType('recap'),
        HutatsuSkipPluginKind.recap,
      );
      expect(hutatsuSkipPluginKindFromAppType('mixed'), isNull);
      expect(hutatsuSkipPluginKindFromAppType('OP'), isNull);
      expect(hutatsuSkipPluginKindFromAppType(''), isNull);
    });
  });

  group('registry plugin skip', () {
    test('kind, aksi install, kemampuan playback wajib', () {
      final registry = HutatsuSkipPluginRegistry();
      final wrongKind = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(kind: HutatsuPluginKind.reader),
        ),
        presets: [preset()],
      );
      expect(
        wrongKind.reject,
        HutatsuSkipRegisterReject.notPlayerKind,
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
        HutatsuSkipRegisterReject.installActionNotActivation,
      );
      final noCapability = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(
            capabilities: const [
              HutatsuPluginCapability.subtitleProvide,
            ],
          ),
        ),
        presets: [preset()],
      );
      expect(
        noCapability.reject,
        HutatsuSkipRegisterReject.missingPlaybackCapability,
      );
      expect(registry.length, 0);
    });

    test('sumber layanan resmi wajib networkFetch sensitif',
        () {
      final onlinePreset = preset(
        sources: const [
          HutatsuSkipPluginSource.officialSkipService,
        ],
      );
      final registry = HutatsuSkipPluginRegistry();
      final missing = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [onlinePreset],
      );
      expect(
        missing.reject,
        HutatsuSkipRegisterReject.missingNetworkCapability,
      );
      // Dengan networkFetch tetapi tanpa persetujuan
      // sensitif, gate fondasi yang menolak.
      final plugin = manifest(
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      final denied = registry.register(
        context: context(),
        gateRequest: gateRequest(plugin),
        presets: [onlinePreset],
      );
      expect(
        denied.reject,
        HutatsuSkipRegisterReject.gateDenied,
      );
      final approved = registry.register(
        context: context(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
        gateRequest: gateRequest(plugin),
        presets: [onlinePreset],
      );
      expect(approved.isOk, isTrue, reason: '${approved.reject}');
    });

    test('identitas preset, dewasa, duplikat ditolak', () {
      final registry = HutatsuSkipPluginRegistry();
      final mismatch = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(pluginVersion: '9.9.9')],
      );
      expect(
        mismatch.reject,
        HutatsuSkipRegisterReject.presetIdentityMismatch,
      );
      final adult = registry.register(
        context: context(adultToggle18: true),
        gateRequest: gateRequest(manifest()),
        presets: [preset(adult: true)],
      );
      expect(
        adult.reject,
        HutatsuSkipRegisterReject.adultPresetNeedsNsfwPlugin,
      );
      final duplicate = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(), preset()],
      );
      expect(
        duplicate.reject,
        HutatsuSkipRegisterReject.duplicatePresetId,
      );
      final invalid = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(startTrimMs: 99999)],
      );
      expect(
        invalid.reject,
        HutatsuSkipRegisterReject.invalidPreset,
      );
      expect(
        invalid.presetReject,
        HutatsuSkipPresetReject.badStartTrim,
      );
    });

    test('gate Kids/incognito/identitas menolak daftar', () {
      for (final ctx in [
        context(isKids: true),
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final registry = HutatsuSkipPluginRegistry();
        final result = registry.register(
          context: ctx,
          gateRequest: gateRequest(manifest()),
          presets: [preset()],
        );
        expect(
          result.reject,
          HutatsuSkipRegisterReject.gateDenied,
        );
        expect(registry.length, 0);
      }
    });
  });

  group('rencana skip', () {
    test('tombol manual di dalam segmen, label turunan', () {
      final registry = registryWith();
      final result = plan(registry);
      expect(result.isPlanned, isTrue, reason: '${result.block}');
      final segment = result.plan!.segments.single;
      // Pangkas preset diterapkan.
      expect(segment.startMs, 60500);
      expect(segment.endMs, 149750);
      expect(segment.seekToMs, 149750);
      expect(segment.action, HutatsuSkipPluginAction.button);
      expect(
        segment.buttonLabel,
        HutatsuSkipPluginButtonLabel.skipIntro,
      );
      expect(result.plan!.activeActionSegment, segment);
      expect(result.plan!.droppedCandidates, 0);
    });

    test('auto hanya bila preset DAN toggle pengguna', () {
      final registry = registryWith();
      // Preset meminta intro, pengguna belum opt-in auto.
      final buttonOnly = plan(registry);
      expect(
        buttonOnly.plan!.segments.single.action,
        HutatsuSkipPluginAction.button,
      );
      // Keduanya menyala: auto-skip.
      final auto = plan(
        registry,
        userAutoKinds: const {HutatsuSkipPluginKind.intro},
      );
      expect(
        auto.plan!.segments.single.action,
        HutatsuSkipPluginAction.autoSkip,
      );
      // Toggle pengguna menyala untuk credits, tetapi
      // preset tidak memintanya: tidak auto.
      final credits = plan(
        registry,
        positionMs: 1300000,
        candidates: const [
          HutatsuSkipPluginCandidate(
            kind: HutatsuSkipPluginKind.credits,
            startMs: 1250000,
            endMs: 1390000,
            source: HutatsuSkipPluginSource.mediaChapters,
          ),
        ],
        userAutoKinds: const {HutatsuSkipPluginKind.credits},
      );
      expect(
        credits.plan!.segments.single.action,
        HutatsuSkipPluginAction.button,
      );
    });

    test('toggle tombol pengguna mati mematikan tombol', () {
      final registry = registryWith();
      final result = plan(registry, userButtonEnabled: false);
      final segment = result.plan!.segments.single;
      expect(segment.isActiveAtPosition, isTrue);
      expect(segment.action, HutatsuSkipPluginAction.none);
      expect(result.plan!.activeActionSegment, isNull);
    });

    test('detik terakhir dan ujung durasi tidak auto', () {
      final registry = registryWith();
      final lastSecond = plan(
        registry,
        positionMs: 149000,
        userAutoKinds: const {HutatsuSkipPluginKind.intro},
      );
      expect(
        lastSecond.plan!.segments.single.action,
        HutatsuSkipPluginAction.button,
      );
      // Segmen berakhir persis di ujung durasi: tombol
      // saja, seek auto ke akhir media tidak dilakukan.
      final atEnd = plan(
        registry,
        durationMs: 150000,
        positionMs: 70000,
        candidates: const [
          HutatsuSkipPluginCandidate(
            kind: HutatsuSkipPluginKind.intro,
            startMs: 60000,
            endMs: 150000,
            source: HutatsuSkipPluginSource.mediaChapters,
          ),
        ],
        userAutoKinds: const {HutatsuSkipPluginKind.intro},
      );
      // Akhir sesudah pangkas 149750 masih di dalam
      // detik terakhir durasi 150000: tombol saja.
      expect(
        atEnd.plan!.segments.single.action,
        HutatsuSkipPluginAction.button,
      );
      final noTrim = registryWith(
        presets: [preset(startTrimMs: 0, endTrimMs: 0)],
      );
      final endExact = plan(
        noTrim,
        durationMs: 150000,
        positionMs: 70000,
        userAutoKinds: const {HutatsuSkipPluginKind.intro},
      );
      expect(
        endExact.plan!.segments.single.action,
        HutatsuSkipPluginAction.button,
      );
    });

    test('sudah pernah auto: tombol tetap boleh', () {
      final registry = registryWith();
      final result = plan(
        registry,
        userAutoKinds: const {HutatsuSkipPluginKind.intro},
        firedStartMs: const {60500},
      );
      expect(
        result.plan!.segments.single.action,
        HutatsuSkipPluginAction.button,
      );
    });

    test('di luar segmen tidak ada aksi, penanda tetap ada',
        () {
      final registry = registryWith();
      final result = plan(registry, positionMs: 10000);
      final segment = result.plan!.segments.single;
      expect(segment.isActiveAtPosition, isFalse);
      expect(segment.action, HutatsuSkipPluginAction.none);
    });

    test('konteks runtime dan opt-in fail-closed', () {
      final registry = registryWith();
      // S86: konteks umur tidak memblokir rencana; incognito
      // pada konteks itu tetap memblokir.
      expect(
        plan(registry, ctx: context(isKids: true)).isPlanned,
        isTrue,
      );
      expect(
        plan(
          registry,
          ctx: context(isKids: true, isIncognito: true),
        ).block,
        HutatsuSkipPlanBlock.incognito,
      );
      expect(
        plan(registry, ctx: context(isIncognito: true)).block,
        HutatsuSkipPlanBlock.incognito,
      );
      expect(
        plan(registry, ctx: context(identityLoaded: false))
            .block,
        HutatsuSkipPlanBlock.identityNotLoaded,
      );
      expect(
        plan(registry, optIn: false).block,
        HutatsuSkipPlanBlock.notOptedIn,
      );
      final missing = registry.planSkip(
        context(),
        pluginId: 'contoh.skip',
        presetId: 'tidak-ada',
        optIn: true,
        durationMs: 1400000,
        positionMs: 0,
        candidates: const [],
        userButtonEnabled: true,
        userAutoKinds: const {},
      );
      expect(missing.block, HutatsuSkipPlanBlock.presetNotFound);
    });

    test('kandidat rusak struktural memblokir rencana', () {
      final registry = registryWith();
      for (final candidates in [
        // Akhir melewati durasi.
        const [
          HutatsuSkipPluginCandidate(
            kind: HutatsuSkipPluginKind.intro,
            startMs: 60000,
            endMs: 1500000,
            source: HutatsuSkipPluginSource.mediaChapters,
          ),
        ],
        // Tumpang tindih.
        const [
          introCandidate,
          HutatsuSkipPluginCandidate(
            kind: HutatsuSkipPluginKind.recap,
            startMs: 100000,
            endMs: 200000,
            source: HutatsuSkipPluginSource.mediaChapters,
          ),
        ],
        // Rentang terbalik.
        const [
          HutatsuSkipPluginCandidate(
            kind: HutatsuSkipPluginKind.intro,
            startMs: 150000,
            endMs: 60000,
            source: HutatsuSkipPluginSource.mediaChapters,
          ),
        ],
      ]) {
        expect(
          plan(registry, candidates: candidates).block,
          HutatsuSkipPlanBlock.invalidCandidate,
        );
      }
      expect(
        plan(registry, durationMs: 0).block,
        HutatsuSkipPlanBlock.invalidPlayback,
      );
      expect(
        plan(registry, positionMs: 1400001).block,
        HutatsuSkipPlanBlock.invalidPlayback,
      );
      final many = List.generate(
        9,
        (i) => HutatsuSkipPluginCandidate(
          kind: HutatsuSkipPluginKind.intro,
          startMs: i * 100000,
          endMs: i * 100000 + 50000,
          source: HutatsuSkipPluginSource.mediaChapters,
        ),
      );
      expect(
        plan(registry, candidates: many).block,
        HutatsuSkipPlanBlock.tooManyCandidates,
      );
    });

    test('kandidat di luar kebijakan dibuang dan dihitung',
        () {
      final registry = registryWith();
      final result = plan(
        registry,
        candidates: const [
          introCandidate,
          // Sumber layanan resmi tidak diterima preset.
          HutatsuSkipPluginCandidate(
            kind: HutatsuSkipPluginKind.recap,
            startMs: 0,
            endMs: 45000,
            source:
                HutatsuSkipPluginSource.officialSkipService,
          ),
          // Terlalu pendek sesudah pangkas.
          HutatsuSkipPluginCandidate(
            kind: HutatsuSkipPluginKind.credits,
            startMs: 1300000,
            endMs: 1302000,
            source: HutatsuSkipPluginSource.hostManual,
          ),
          // Terlalu panjang (>10 menit).
          HutatsuSkipPluginCandidate(
            kind: HutatsuSkipPluginKind.credits,
            startMs: 200000,
            endMs: 900000,
            source: HutatsuSkipPluginSource.hostManual,
          ),
        ],
      );
      expect(result.isPlanned, isTrue, reason: '${result.block}');
      expect(result.plan!.segments, hasLength(1));
      expect(result.plan!.droppedCandidates, 3);
    });

    test('item dewasa hanya preset dewasa + toggle 18+', () {
      final registry = registryWith();
      expect(
        plan(registry, adultItem: true).block,
        HutatsuSkipPlanBlock.adultNeedsToggle,
      );
      expect(
        plan(
          registry,
          ctx: context(adultToggle18: true),
          adultItem: true,
        ).block,
        HutatsuSkipPlanBlock.adultNotInPreset,
      );
      final adultRegistry = registryWith(
        plugin: manifest(nsfw: true),
        presets: [preset(adult: true)],
        ctx: context(adultToggle18: true),
      );
      final ok = plan(
        adultRegistry,
        ctx: context(adultToggle18: true),
        adultItem: true,
      );
      expect(ok.isPlanned, isTrue, reason: '${ok.block}');
      expect(ok.plan!.adult, isTrue);
      // Toggle mati sesudah daftar: preset tidak aktif.
      expect(
        plan(adultRegistry, adultItem: true).block,
        HutatsuSkipPlanBlock.presetInactive,
      );
    });

    test('persetujuan network dicabut mematikan preset', () {
      final plugin = manifest(
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      final registry = registryWith(
        plugin: plugin,
        presets: [
          preset(
            sources: const [
              HutatsuSkipPluginSource.officialSkipService,
            ],
          ),
        ],
        ctx: context(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      const onlineCandidate = HutatsuSkipPluginCandidate(
        kind: HutatsuSkipPluginKind.intro,
        startMs: 60000,
        endMs: 150000,
        source: HutatsuSkipPluginSource.officialSkipService,
      );
      final ok = plan(
        registry,
        ctx: context(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
        candidates: const [onlineCandidate],
      );
      expect(ok.isPlanned, isTrue, reason: '${ok.block}');
      final revoked = plan(
        registry,
        candidates: const [onlineCandidate],
      );
      expect(revoked.block, HutatsuSkipPlanBlock.presetInactive);
    });

    test('daftar preset deterministik dan tandai auto', () {
      final registry = HutatsuSkipPluginRegistry();
      final second = manifest(id: 'aaa.skip');
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              presets: [preset()],
              priority: 10,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(second),
              presets: [
                preset(
                  pluginId: 'aaa.skip',
                  presetId: 'zzz-preset',
                  autoKinds: const [],
                ),
              ],
              priority: -5,
            )
            .isOk,
        isTrue,
      );
      final listed = registry.listPresets(context());
      expect(listed.isBlocked, isFalse);
      expect(
        listed.presets.map((p) => p.pluginId),
        ['aaa.skip', 'contoh.skip'],
      );
      expect(listed.presets.first.requestsAutoSkip, isFalse);
      expect(listed.presets.last.requestsAutoSkip, isTrue);
      // S86: konteks umur tidak memblokir daftar preset;
      // incognito pada konteks itu tetap memblokir.
      final kids = registry.listPresets(context(isKids: true));
      expect(kids.isBlocked, isFalse);
      expect(kids.presets, hasLength(2));
      final hidden = registry.listPresets(
        context(isKids: true, isIncognito: true),
      );
      expect(hidden.block, HutatsuSkipPlanBlock.incognito);
      expect(hidden.presets, isEmpty);
    });

    test('versi aplikasi turun mematikan preset', () {
      final registry = registryWith();
      final result = plan(
        registry,
        ctx: context(currentAppVersion: '2.2.0'),
      );
      expect(result.block, HutatsuSkipPlanBlock.presetInactive);
    });
  });
}
