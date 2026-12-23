import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-subtitle-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginManifest manifest({
  String id = 'contoh.subtitle',
  String version = '1.2.3',
  HutatsuPluginKind kind = HutatsuPluginKind.player,
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.subtitleProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Contoh Subtitle',
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/subtitle/entry.json',
    artifactUrl: 'https://cdn.example.com/subtitle.zip',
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
    'pluginId': 'contoh.subtitle',
    'pluginVersion': '1.2.3',
    'presetId': 'kuning-besar',
    'name': 'Kuning Besar',
    'languages': ['id', 'en'],
    'sources': ['embeddedTrack', 'externalFile'],
    'formats': ['srt', 'webVtt', 'ass'],
    'offsetMs': 250,
    'scale': 1.3,
    'positionPercent': 92,
    'font': 'inter',
    'textColorHex': '#FFFF00FF',
    'outline': 'outline',
    'outlineWidth': 3,
    ...extra,
  };
  for (final field in remove) {
    map.remove(field);
  }
  return map;
}

List<int> presetRaw(Map<String, dynamic> map) =>
    utf8.encode(jsonEncode(map));

HutatsuSubtitlePluginPreset preset({
  String pluginId = 'contoh.subtitle',
  String pluginVersion = '1.2.3',
  String presetId = 'kuning-besar',
  List<HutatsuSubtitlePluginSource> sources = const [
    HutatsuSubtitlePluginSource.embeddedTrack,
    HutatsuSubtitlePluginSource.externalFile,
  ],
  int offsetMs = 250,
  bool adult = false,
}) {
  return HutatsuSubtitlePluginPreset(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    presetId: presetId,
    name: 'Kuning Besar',
    languages: const ['id', 'en'],
    sources: sources,
    formats: const [
      HutatsuSubtitlePluginFormat.srt,
      HutatsuSubtitlePluginFormat.webVtt,
      HutatsuSubtitlePluginFormat.ass,
    ],
    offsetMs: offsetMs,
    adult: adult,
  );
}

HutatsuSubtitlePluginRegistry registryWith({
  HutatsuPluginManifest? plugin,
  List<HutatsuSubtitlePluginPreset>? presets,
  HutatsuPluginGateContext? ctx,
}) {
  final registry = HutatsuSubtitlePluginRegistry();
  final result = registry.register(
    context: ctx ?? context(),
    gateRequest: gateRequest(plugin ?? manifest()),
    presets: presets ?? [preset()],
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

void main() {
  group('parser preset subtitle', () {
    test('preset sah terbaca utuh, bawaan gaya aplikasi', () {
      final result =
          hutatsuSubtitlePluginParsePreset(presetRaw(presetJson()));
      expect(result.isOk, isTrue, reason: '${result.reject}');
      final parsed = result.preset!;
      expect(parsed.languages, ['id', 'en']);
      expect(parsed.offsetMs, 250);
      expect(parsed.scale, 1.3);
      expect(parsed.font, HutatsuSubtitlePluginFont.inter);
      expect(
        hutatsuSubtitlePluginFontFamilies[parsed.font],
        'Inter',
      );
      // Bawaan yang tidak dinyatakan di dokumen.
      expect(parsed.outlineColorHex, '#000000FF');
      expect(parsed.textOpacity, 1.0);
      expect(parsed.backgroundOpacity, 0.0);
      expect(parsed.adult, isFalse);
    });

    test('field kredensial, kunci duplikat, URL bebas ditolak',
        () {
      final credential = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {'apiKey': 'x'})),
      );
      expect(
        credential.reject,
        HutatsuSubtitlePresetReject.credentialField,
      );
      final duplicate = hutatsuSubtitlePluginParsePreset(
        utf8.encode('{"schemaVersion":1,"schemaVersion":1}'),
      );
      expect(
        duplicate.reject,
        HutatsuSubtitlePresetReject.duplicateKey,
      );
      // Sumber bebas/URL tidak punya field: unknownField.
      final freeUrl = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'sourceUrl': 'https://example.com/subs.srt',
        })),
      );
      expect(
        freeUrl.reject,
        HutatsuSubtitlePresetReject.unknownField,
      );
      final missing = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(remove: ['languages'])),
      );
      expect(
        missing.reject,
        HutatsuSubtitlePresetReject.missingField,
      );
    });

    test('offset dan gaya di luar cap ditolak, bukan di-clamp',
        () {
      final offset = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {'offsetMs': 60001})),
      );
      expect(offset.reject, HutatsuSubtitlePresetReject.badOffset);
      final offsetDouble = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {'offsetMs': 1.5})),
      );
      expect(
        offsetDouble.reject,
        HutatsuSubtitlePresetReject.badOffset,
      );
      final scale = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {'scale': 2.5})),
      );
      expect(scale.reject, HutatsuSubtitlePresetReject.badScale);
      final position = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {'positionPercent': 101})),
      );
      expect(
        position.reject,
        HutatsuSubtitlePresetReject.badPosition,
      );
      final opacity = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {'textOpacity': 0.05})),
      );
      expect(
        opacity.reject,
        HutatsuSubtitlePresetReject.badTextOpacity,
      );
    });

    test('warna transparan dan outline tak konsisten ditolak',
        () {
      final invisible = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'textColorHex': '#FFFFFF00',
        })),
      );
      expect(
        invisible.reject,
        HutatsuSubtitlePresetReject.badTextColor,
      );
      final badHex = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'textColorHex': 'yellow',
        })),
      );
      expect(badHex.reject, HutatsuSubtitlePresetReject.badTextColor);
      final noneWithWidth = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {'outline': 'none'})),
      );
      expect(
        noneWithWidth.reject,
        HutatsuSubtitlePresetReject.badOutlineWidth,
      );
      final glowNoWidth = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'outline': 'glow',
          'outlineWidth': 0,
        })),
      );
      expect(
        glowNoWidth.reject,
        HutatsuSubtitlePresetReject.badOutlineWidth,
      );
      // Alpha nyaris nol sama tak terlihatnya dengan 00.
      final faint = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'textColorHex': '#FFFFFF01',
        })),
      );
      expect(faint.reject, HutatsuSubtitlePresetReject.badTextColor);
      final transparentOutline = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'outline': 'glow',
          'outlineColorHex': '#FF000000',
        })),
      );
      expect(
        transparentOutline.reject,
        HutatsuSubtitlePresetReject.badOutlineColor,
      );
    });

    test('peta font lengkap untuk semua enum font', () {
      for (final font in HutatsuSubtitlePluginFont.values) {
        expect(
          hutatsuSubtitlePluginFontFamilies.containsKey(font),
          isTrue,
          reason: font.name,
        );
      }
    });

    test('bahasa, sumber, format, font enum tertutup', () {
      final badLanguage = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'languages': ['id', 'ID'],
        })),
      );
      expect(
        badLanguage.reject,
        HutatsuSubtitlePresetReject.badLanguages,
      );
      final badSource = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'sources': ['subscene'],
        })),
      );
      expect(
        badSource.reject,
        HutatsuSubtitlePresetReject.badSources,
      );
      final badFormat = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'formats': ['ttml'],
        })),
      );
      expect(
        badFormat.reject,
        HutatsuSubtitlePresetReject.badFormats,
      );
      final badFont = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {'font': 'comicSans'})),
      );
      expect(badFont.reject, HutatsuSubtitlePresetReject.badFont);
      final officialClaim = hutatsuSubtitlePluginParsePreset(
        presetRaw(presetJson(extra: {
          'name': 'Hutatsu Official Subtitle',
        })),
      );
      expect(
        officialClaim.reject,
        HutatsuSubtitlePresetReject.badName,
      );
    });
  });

  group('registry subtitle', () {
    test('hanya kind player + subtitleProvide, bukan install',
        () {
      final registry = HutatsuSubtitlePluginRegistry();
      final wrongKind = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(kind: HutatsuPluginKind.reader),
        ),
        presets: [preset()],
      );
      expect(
        wrongKind.reject,
        HutatsuSubtitleRegisterReject.notPlayerKind,
      );
      final noCapability = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest(capabilities: const [
          HutatsuPluginCapability.playbackProvide,
        ])),
        presets: [preset()],
      );
      expect(
        noCapability.reject,
        HutatsuSubtitleRegisterReject.missingSubtitleCapability,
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
        HutatsuSubtitleRegisterReject.installActionNotActivation,
      );
    });

    test('sumber online wajib networkFetch sensitif di gate',
        () {
      final online = preset(sources: const [
        HutatsuSubtitlePluginSource.officialOnline,
      ]);
      final registry = HutatsuSubtitlePluginRegistry();
      final noNetwork = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [online],
      );
      expect(
        noNetwork.reject,
        HutatsuSubtitleRegisterReject.missingNetworkCapability,
      );
      final plugin = manifest(capabilities: const [
        HutatsuPluginCapability.subtitleProvide,
        HutatsuPluginCapability.networkFetch,
      ]);
      final unapproved = registry.register(
        context: context(),
        gateRequest: gateRequest(plugin),
        presets: [online],
      );
      expect(
        unapproved.reject,
        HutatsuSubtitleRegisterReject.gateDenied,
      );
      final approved = registry.register(
        context: context(approved: const {
          HutatsuPluginCapability.networkFetch,
        }),
        gateRequest: gateRequest(plugin),
        presets: [online],
      );
      expect(approved.isOk, isTrue, reason: '${approved.reject}');
    });

    test('identitas, duplikat, dewasa, prioritas fail-closed',
        () {
      final registry = HutatsuSubtitlePluginRegistry();
      final mismatch = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(pluginVersion: '9.9.9')],
      );
      expect(
        mismatch.reject,
        HutatsuSubtitleRegisterReject.presetIdentityMismatch,
      );
      final adult = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(adult: true)],
      );
      expect(
        adult.reject,
        HutatsuSubtitleRegisterReject.adultPresetNeedsNsfwPlugin,
      );
      final duplicate = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(), preset()],
      );
      expect(
        duplicate.reject,
        HutatsuSubtitleRegisterReject.duplicatePresetId,
      );
      final badPriority = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset()],
        priority: 101,
      );
      expect(
        badPriority.reject,
        HutatsuSubtitleRegisterReject.badPriority,
      );
      final manualInvalid = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [preset(offsetMs: -60001)],
      );
      expect(
        manualInvalid.reject,
        HutatsuSubtitleRegisterReject.invalidPreset,
      );
      expect(
        manualInvalid.presetReject,
        HutatsuSubtitlePresetReject.badOffset,
      );
    });

    test('Kids/incognito/identitas gate fondasi menolak', () {
      for (final ctx in [
        context(isKids: true),
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final registry = HutatsuSubtitlePluginRegistry();
        final result = registry.register(
          context: ctx,
          gateRequest: gateRequest(manifest()),
          presets: [preset()],
        );
        expect(
          result.reject,
          HutatsuSubtitleRegisterReject.gateDenied,
        );
        expect(registry.length, 0);
      }
    });
  });

  group('rencana subtitle', () {
    test('rencana immutable utuh sesudah opt-in', () {
      final registry = registryWith();
      final result = registry.planSubtitle(
        context(),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
        requestedLanguage: 'id-ID',
      );
      expect(result.isPlanned, isTrue, reason: '${result.block}');
      final plan = result.plan!;
      expect(plan.offsetMs, 250);
      expect(plan.sources, hasLength(2));
      expect(
        () => plan.languages.add('fr'),
        throwsUnsupportedError,
      );
      expect(plan.toString(), isNot(contains('Kuning')));
    });

    test('tanpa opt-in dan bahasa di luar preset terblokir',
        () {
      final registry = registryWith();
      final noOptIn = registry.planSubtitle(
        context(),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: false,
      );
      expect(noOptIn.block, HutatsuSubtitlePlanBlock.notOptedIn);
      final wrongLanguage = registry.planSubtitle(
        context(),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
        requestedLanguage: 'fr',
      );
      expect(
        wrongLanguage.block,
        HutatsuSubtitlePlanBlock.languageNotInPreset,
      );
      final badLanguage = registry.planSubtitle(
        context(),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
        requestedLanguage: 'id;drop',
      );
      expect(
        badLanguage.block,
        HutatsuSubtitlePlanBlock.badRequestedLanguage,
      );
    });

    test('konteks runtime dicek ulang tiap pemakaian', () {
      final registry = registryWith();
      for (final entry in <(HutatsuPluginGateContext,
          HutatsuSubtitlePlanBlock)>[
        (
          context(identityLoaded: false),
          HutatsuSubtitlePlanBlock.identityNotLoaded,
        ),
        (
          context(isIncognito: true),
          HutatsuSubtitlePlanBlock.incognito,
        ),
      ]) {
        final result = registry.planSubtitle(
          entry.$1,
          pluginId: 'contoh.subtitle',
          presetId: 'kuning-besar',
          optIn: true,
        );
        expect(result.block, entry.$2);
      }
      // Konteks umur tidak lagi memblokir seam ini;
      // incognito pada konteks itu tetap memblokir.
      final kidsPlan = registry.planSubtitle(
        context(isKids: true),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
      );
      expect(kidsPlan.isPlanned, isTrue);
      final kidsIncognito = registry.planSubtitle(
        context(isKids: true, isIncognito: true),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
      );
      expect(
        kidsIncognito.block,
        HutatsuSubtitlePlanBlock.incognito,
      );
      final listed = registry.listPresets(context(isKids: true));
      expect(listed.isBlocked, isFalse);
      expect(listed.presets, hasLength(1));
      final listedIncognito = registry.listPresets(
        context(isKids: true, isIncognito: true),
      );
      expect(listedIncognito.isBlocked, isTrue);
      expect(listedIncognito.presets, isEmpty);
    });

    test('online butuh izin host; cabut networkFetch mematikan',
        () {
      final plugin = manifest(capabilities: const [
        HutatsuPluginCapability.subtitleProvide,
        HutatsuPluginCapability.networkFetch,
      ]);
      final approved = context(approved: const {
        HutatsuPluginCapability.networkFetch,
      });
      final registry = registryWith(
        plugin: plugin,
        ctx: approved,
        presets: [
          preset(sources: const [
            HutatsuSubtitlePluginSource.embeddedTrack,
            HutatsuSubtitlePluginSource.officialOnline,
          ]),
        ],
      );
      final notAllowed = registry.planSubtitle(
        approved,
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
      );
      expect(
        notAllowed.block,
        HutatsuSubtitlePlanBlock.onlineSourceNotAllowed,
      );
      final allowed = registry.planSubtitle(
        approved,
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
        onlineSourceAllowed: true,
      );
      expect(allowed.isPlanned, isTrue);
      expect(allowed.plan!.usesOnlineSource, isTrue);
      final revoked = registry.planSubtitle(
        context(),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
        onlineSourceAllowed: true,
      );
      expect(
        revoked.block,
        HutatsuSubtitlePlanBlock.presetInactive,
      );
    });

    test('item dewasa hanya preset dewasa + toggle 18+', () {
      final plugin = manifest(nsfw: true);
      final registry = registryWith(
        plugin: plugin,
        ctx: context(adultToggle18: true),
        presets: [preset(adult: true)],
      );
      final toggleOff = registry.planSubtitle(
        context(),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
        adultItem: true,
      );
      expect(
        toggleOff.block,
        HutatsuSubtitlePlanBlock.presetInactive,
      );
      final planned = registry.planSubtitle(
        context(adultToggle18: true),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
        adultItem: true,
      );
      expect(planned.isPlanned, isTrue);
      expect(planned.plan!.adult, isTrue);
      final hidden = registry.listPresets(context());
      expect(hidden.presets, isEmpty);

      final plain = registryWith();
      final adultOnPlain = plain.planSubtitle(
        context(adultToggle18: true),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
        adultItem: true,
      );
      expect(
        adultOnPlain.block,
        HutatsuSubtitlePlanBlock.adultNotInPreset,
      );
    });

    test('versi aplikasi turun dan preset berlebih ditolak', () {
      final registry = registryWith();
      final downgraded = registry.planSubtitle(
        context(currentAppVersion: '2.2.0'),
        pluginId: 'contoh.subtitle',
        presetId: 'kuning-besar',
        optIn: true,
      );
      expect(
        downgraded.block,
        HutatsuSubtitlePlanBlock.presetInactive,
      );
      final many = HutatsuSubtitlePluginRegistry().register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        presets: [
          for (var i = 0; i < 9; i++)
            preset(presetId: 'preset-$i'),
        ],
      );
      expect(
        many.reject,
        HutatsuSubtitleRegisterReject.tooManyPresets,
      );
    });

    test('daftar preset deterministik prioritas lalu id', () {
      final registry = HutatsuSubtitlePluginRegistry();
      for (final entry in <(String, int)>[
        ('zeta.subtitle', 10),
        ('alfa.subtitle', 10),
        ('awal.subtitle', -5),
      ]) {
        final plugin = manifest(id: entry.$1);
        final result = registry.register(
          context: context(),
          gateRequest: gateRequest(plugin),
          presets: [preset(pluginId: entry.$1)],
          priority: entry.$2,
        );
        expect(result.isOk, isTrue, reason: '${result.reject}');
      }
      expect(registry.pluginIds, [
        'awal.subtitle',
        'alfa.subtitle',
        'zeta.subtitle',
      ]);
      final listed = registry.listPresets(context());
      expect(
        listed.presets.map((p) => p.pluginId).toList(),
        registry.pluginIds,
      );
    });
  });
}
