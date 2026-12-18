import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

List<int> artifact() => utf8.encode('artefak-mode-baca-1.0.0');

Map<String, dynamic> presetMap({
  Map<String, dynamic> overrides = const {},
}) {
  return {
    'id': 'sepia-nyaman',
    'label': 'Sepia Nyaman',
    'description': 'Latar hangat untuk baca malam.',
    'theme': {
      'background': '#F4ECD8',
      'foreground': '#2B2118',
      'accent': '#7A3B12',
    },
    'typography': {
      'fontFamily': 'serif',
      'fontSizeSp': 18,
      'fontWeight': 400,
      'lineHeightPermille': 1600,
      'letterSpacingPermille': 10,
      'paragraphSpacingSp': 12,
      'textAlign': 'justify',
      'hyphenation': true,
    },
    'layout': {
      'marginDp': 24,
      'maxLineWidthChars': 68,
      'pageMode': 'scroll',
      'columnCount': 1,
    },
    'appliesTo': ['chapter', 'page'],
    ...overrides,
  };
}

Map<String, dynamic> readingModeMap({
  List<dynamic>? presets,
}) {
  return {
    'presets': presets ??
        [
          presetMap(),
          presetMap(
            overrides: {
              'id': 'gelap',
              'label': 'Gelap',
              'theme': {
                'background': '#101418',
                'foreground': '#E8EDF2',
              },
              'appliesTo': ['chapter'],
            },
          ),
        ],
  };
}

List<int> entry({
  String id = 'contoh.modebaca',
  String version = '1.0.0',
  String kind = 'reader',
  String runtime = 'declarative',
  List<String> hooks = const ['readingModeProvide'],
  Map<String, dynamic>? readingMode,
  Map<String, dynamic> extra = const {},
  int schemaVersion = 1,
}) {
  return utf8.encode(
    jsonEncode({
      'schemaVersion': schemaVersion,
      'id': id,
      'version': version,
      'kind': kind,
      'runtime': runtime,
      'hooks': hooks,
      'readingMode': readingMode ?? readingModeMap(),
      ...extra,
    }),
  );
}

HutatsuPluginManifest manifest({
  HutatsuPluginKind kind = HutatsuPluginKind.reader,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.readingModeProvide,
  ],
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.modebaca',
    name: 'Contoh Mode Baca',
    version: '1.0.0',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/mode/entry.json',
    artifactUrl: 'https://cdn.example.com/mode.zip',
    sha256: hutatsuPluginSha256Hex(artifact()),
    entrySha256: hutatsuPluginSha256Hex(entry()),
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
    HutatsuPluginCapability.readingModeProvide,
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

HutatsuReaderModePrepareResult prepare({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? manifestOverride,
  HutatsuReaderModePhase phase = HutatsuReaderModePhase.install,
  List<int>? entryBytes,
  String? entrySha256,
  bool omitBinding = false,
  bool enabledForProfile = false,
}) {
  final m = manifestOverride ?? manifest();
  final e = entryBytes ?? entry();
  return hutatsuPluginPrepareReaderMode(
    ctx ?? context(),
    m,
    phase: phase,
    artifactBytes: artifact(),
    entryBytes: e,
    entrySha256: entrySha256 ?? hutatsuPluginSha256Hex(e),
    consentBinding: omitBinding
        ? null
        : HutatsuPluginConsentBinding.fromManifest(m),
    enabledForProfile: enabledForProfile,
  );
}

HutatsuReaderModePreset preset({
  String id = 'sepia-nyaman',
  String background = '#F4ECD8',
  String foreground = '#2B2118',
  int fontSizeSp = 18,
  int lineHeightPermille = 1600,
  List<HutatsuPluginReaderSourceKind> appliesTo = const [
    HutatsuPluginReaderSourceKind.chapter,
    HutatsuPluginReaderSourceKind.page,
  ],
}) {
  return HutatsuReaderModePreset(
    id: id,
    label: 'Sepia Nyaman',
    theme: HutatsuReaderModeTheme(
      background: background,
      foreground: foreground,
    ),
    typography: HutatsuReaderModeTypography(
      fontFamily: HutatsuReaderModeFontFamily.serif,
      fontSizeSp: fontSizeSp,
      fontWeight: 400,
      lineHeightPermille: lineHeightPermille,
      letterSpacingPermille: 10,
      paragraphSpacingSp: 12,
      textAlign: HutatsuReaderModeTextAlign.justify,
      hyphenation: true,
    ),
    layout: const HutatsuReaderModeLayout(
      marginDp: 24,
      maxLineWidthChars: 68,
      pageMode: HutatsuReaderModePageMode.scroll,
      columnCount: 1,
    ),
    appliesTo: appliesTo,
  );
}

HutatsuReaderModeStyleResult plan({
  HutatsuPluginGateContext? ctx,
  HutatsuReaderModePack? pack,
  bool optedInForProfile = true,
  bool isAdultContent = false,
  String presetId = 'sepia-nyaman',
  HutatsuPluginReaderSourceKind sourceKind =
      HutatsuPluginReaderSourceKind.chapter,
  HutatsuReaderModeUserLimits userLimits =
      const HutatsuReaderModeUserLimits(
    minFontSizeSp: 14,
    maxFontSizeSp: 24,
    minLineHeightPermille: 1400,
    minContrastPermille: 4500,
  ),
}) {
  return hutatsuPluginPlanReaderMode(
    ctx ?? context(),
    pack ?? HutatsuReaderModePack(presets: [preset()]),
    optedInForProfile: optedInForProfile,
    isAdultContent: isAdultContent,
    presetId: presetId,
    sourceKind: sourceKind,
    userLimits: userLimits,
  );
}

void main() {
  group('kontras WCAG', () {
    test('hitam di putih 21:1, sama persis 1:1', () {
      expect(
        hutatsuReaderModeContrastPermille('#000000', '#FFFFFF'),
        21000,
      );
      expect(
        hutatsuReaderModeContrastPermille('#808080', '#808080'),
        1000,
      );
    });

    test('warna tidak sah menghasilkan 0 fail-closed', () {
      expect(
        hutatsuReaderModeContrastPermille('red', '#FFFFFF'),
        0,
      );
      expect(
        hutatsuReaderModeContrastPermille('#FFF', '#FFFFFF'),
        0,
      );
      expect(
        hutatsuReaderModeContrastPermille(
          '#FF000000',
          '#FFFFFF',
        ),
        0,
      );
    });
  });

  group('parse entry preset', () {
    test('entry sah menghasilkan paket persis', () {
      final result = hutatsuPluginParseReaderModeEntry(
        entry(),
        manifest(),
      );
      expect(result.isOk, isTrue);
      final pack = result.pack!;
      expect(pack.presets.length, 2);
      expect(pack.presets.first.id, 'sepia-nyaman');
      expect(pack.presets.first.theme.background, '#F4ECD8');
      expect(
        pack.presets.first.typography.fontFamily,
        HutatsuReaderModeFontFamily.serif,
      );
      expect(pack.presets.last.theme.accent, isNull);
      expect(
        pack.presets.last.appliesTo,
        [HutatsuPluginReaderSourceKind.chapter],
      );
    });

    test('warna huruf kecil dinormalisasi huruf besar', () {
      final result = hutatsuPluginParseReaderModeEntry(
        entry(
          readingMode: readingModeMap(
            presets: [
              presetMap(
                overrides: {
                  'theme': {
                    'background': '#f4ecd8',
                    'foreground': '#2b2118',
                  },
                },
              ),
            ],
          ),
        ),
        manifest(),
      );
      expect(result.isOk, isTrue);
      expect(
        result.pack!.presets.single.theme.background,
        '#F4ECD8',
      );
    });

    test('kontras teks di bawah AA ditolak', () {
      final result = hutatsuPluginParseReaderModeEntry(
        entry(
          readingMode: readingModeMap(
            presets: [
              presetMap(
                overrides: {
                  'theme': {
                    'background': '#FFFFFF',
                    'foreground': '#999999',
                  },
                },
              ),
            ],
          ),
        ),
        manifest(),
      );
      expect(
        result.reject,
        HutatsuReaderModeReject.contrastTooLow,
      );
    });

    test('aksen kontras rendah ditolak', () {
      final result = hutatsuPluginParseReaderModeEntry(
        entry(
          readingMode: readingModeMap(
            presets: [
              presetMap(
                overrides: {
                  'theme': {
                    'background': '#FFFFFF',
                    'foreground': '#111111',
                    'accent': '#DDDDDD',
                  },
                },
              ),
            ],
          ),
        ),
        manifest(),
      );
      expect(
        result.reject,
        HutatsuReaderModeReject.contrastTooLow,
      );
    });

    test('warna alfa dan nama warna ditolak', () {
      for (final bad in ['#FF2B2118', 'sepia', '#12345']) {
        final result = hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(
              presets: [
                presetMap(
                  overrides: {
                    'theme': {
                      'background': '#F4ECD8',
                      'foreground': bad,
                    },
                  },
                ),
              ],
            ),
          ),
          manifest(),
        );
        expect(result.isOk, isFalse, reason: bad);
      }
    });

    test('field tak dikenal di semua tingkat ditolak', () {
      final topLevel = hutatsuPluginParseReaderModeEntry(
        entry(extra: {'fontUrl': 'https://x.example/f.woff2'}),
        manifest(),
      );
      expect(
        topLevel.reject,
        HutatsuReaderModeReject.unknownField,
      );
      final nested = hutatsuPluginParseReaderModeEntry(
        entry(
          readingMode: readingModeMap(
            presets: [
              presetMap(
                overrides: {
                  'typography': {
                    'fontFamily': 'serif',
                    'fontSizeSp': 18,
                    'fontWeight': 400,
                    'lineHeightPermille': 1600,
                    'letterSpacingPermille': 10,
                    'paragraphSpacingSp': 12,
                    'textAlign': 'justify',
                    'hyphenation': true,
                    'animation': 'fade',
                  },
                },
              ),
            ],
          ),
        ),
        manifest(),
      );
      expect(
        nested.reject,
        HutatsuReaderModeReject.unknownField,
      );
    });

    test('field kredensial bersarang ditolak', () {
      final result = hutatsuPluginParseReaderModeEntry(
        entry(
          readingMode: readingModeMap(
            presets: [
              presetMap(
                overrides: {
                  'theme': {
                    'background': '#F4ECD8',
                    'foreground': '#2B2118',
                    'apiToken': 'rahasia',
                  },
                },
              ),
            ],
          ),
        ),
        manifest(),
      );
      expect(
        result.reject,
        HutatsuReaderModeReject.credentialField,
      );
    });

    test('identitas, runtime, hooks tidak persis ditolak', () {
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(id: 'lain.mode'),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.identityMismatch,
      );
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(runtime: 'wasm'),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.badRuntime,
      );
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(hooks: ['ttsProvide']),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.badHooks,
      );
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(hooks: ['readingModeProvide', 'ttsProvide']),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.badHooks,
      );
    });

    test('angka double dan bool sebagai angka ditolak', () {
      final doubleSize = presetMap();
      (doubleSize['typography'] as Map<String, dynamic>)[
          'fontSizeSp'] = 18.0;
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(presets: [doubleSize]),
          ),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.badPack,
      );
      final boolMargin = presetMap();
      (boolMargin['layout'] as Map<String, dynamic>)['marginDp'] =
          true;
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(presets: [boolMargin]),
          ),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.badPack,
      );
    });

    test('rentang tipografi dan layout ditegakkan', () {
      for (final badSize in [11, 33]) {
        final p = presetMap();
        (p['typography'] as Map<String, dynamic>)['fontSizeSp'] =
            badSize;
        expect(
          hutatsuPluginParseReaderModeEntry(
            entry(readingMode: readingModeMap(presets: [p])),
            manifest(),
          ).reject,
          HutatsuReaderModeReject.outOfRange,
        );
      }
      final badWeight = presetMap();
      (badWeight['typography'] as Map<String, dynamic>)[
          'fontWeight'] = 450;
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(readingMode: readingModeMap(presets: [badWeight])),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.outOfRange,
      );
      final badColumns = presetMap();
      (badColumns['layout'] as Map<String, dynamic>)[
          'columnCount'] = 3;
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(presets: [badColumns]),
          ),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.outOfRange,
      );
    });

    test('id preset ganda dan slug rusak ditolak', () {
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(
              presets: [presetMap(), presetMap()],
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.incoherent,
      );
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(
              presets: [
                presetMap(overrides: {'id': 'Sepia Nyaman!'}),
              ],
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.incoherent,
      );
    });

    test('id cadangan dan label meniru aplikasi ditolak', () {
      for (final reserved in ['default', 'system', 'official']) {
        expect(
          hutatsuPluginParseReaderModeEntry(
            entry(
              readingMode: readingModeMap(
                presets: [
                  presetMap(overrides: {'id': reserved}),
                ],
              ),
            ),
            manifest(),
          ).reject,
          HutatsuReaderModeReject.incoherent,
          reason: reserved,
        );
      }
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(
              presets: [
                presetMap(
                  overrides: {'label': 'Hutatsu Resmi'},
                ),
              ],
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.incoherent,
      );
    });

    test('label bidi dan terlalu panjang ditolak', () {
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(
              presets: [
                presetMap(
                  overrides: {'label': 'Sepia\u202Eaman'},
                ),
              ],
            ),
          ),
          manifest(),
        ).isOk,
        isFalse,
      );
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(
              presets: [
                presetMap(overrides: {'label': 'a' * 49}),
              ],
            ),
          ),
          manifest(),
        ).isOk,
        isFalse,
      );
    });

    test('appliesTo kosong, ganda, tak dikenal ditolak', () {
      for (final bad in [
        <String>[],
        ['chapter', 'chapter'],
        ['video'],
      ]) {
        expect(
          hutatsuPluginParseReaderModeEntry(
            entry(
              readingMode: readingModeMap(
                presets: [
                  presetMap(overrides: {'appliesTo': bad}),
                ],
              ),
            ),
            manifest(),
          ).isOk,
          isFalse,
          reason: '$bad',
        );
      }
    });

    test('preset kosong dan lebih dari delapan ditolak', () {
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(readingMode: readingModeMap(presets: [])),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.badPack,
      );
      expect(
        hutatsuPluginParseReaderModeEntry(
          entry(
            readingMode: readingModeMap(
              presets: [
                for (var i = 0; i < 9; i++)
                  presetMap(overrides: {'id': 'preset-$i'}),
              ],
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderModeReject.badPack,
      );
    });

    test('BOM, kunci ganda, dan byte rusak ditolak', () {
      expect(
        hutatsuPluginParseReaderModeEntry(
          [0xef, 0xbb, 0xbf, ...entry()],
          manifest(),
        ).reject,
        HutatsuReaderModeReject.invalidBytes,
      );
      final duplicate = utf8.encode(
        '{"schemaVersion":1,"schemaVersion":1}',
      );
      expect(
        hutatsuPluginParseReaderModeEntry(
          duplicate,
          manifest(),
        ).reject,
        HutatsuReaderModeReject.duplicateKey,
      );
      expect(
        hutatsuPluginParseReaderModeEntry(
          [0xff, 0xfe],
          manifest(),
        ).reject,
        HutatsuReaderModeReject.invalidBytes,
      );
    });
  });

  group('prepare dua fase', () {
    test('install sah menghasilkan rencana terpin', () {
      final result = prepare();
      expect(result.isOk, isTrue);
      expect(result.plan!.pluginId, 'contoh.modebaca');
      expect(result.plan!.pack.presets.length, 2);
    });

    test('load tanpa opt-in profil ditolak, dengan opt-in sah',
        () {
      expect(
        prepare(phase: HutatsuReaderModePhase.load).reject,
        HutatsuReaderModePrepareReject.notEnabledForProfile,
      );
      expect(
        prepare(
          phase: HutatsuReaderModePhase.load,
          enabledForProfile: true,
        ).isOk,
        isTrue,
      );
    });

    test('Kids, incognito, identitas belum termuat fail-closed',
        () {
      expect(
        prepare(ctx: context(isKids: true)).reject,
        HutatsuReaderModePrepareReject.kidsProfile,
      );
      expect(
        prepare(ctx: context(isIncognito: true)).reject,
        HutatsuReaderModePrepareReject.incognito,
      );
      expect(
        prepare(ctx: context(identityLoaded: false)).reject,
        HutatsuReaderModePrepareReject.identityNotLoaded,
      );
    });

    test('pin entry tidak cocok ditolak sebelum parse', () {
      expect(
        prepare(entrySha256: '0' * 64).reject,
        HutatsuReaderModePrepareReject.entryPinMismatch,
      );
      expect(
        prepare(entrySha256: 'bukan-hash').reject,
        HutatsuReaderModePrepareReject.entryPinMalformed,
      );
    });

    test('binding persetujuan wajib dan cocok persis', () {
      expect(
        prepare(omitBinding: true).reject,
        HutatsuReaderModePrepareReject.consentBindingMissing,
      );
      final other = manifest(
        capabilities: const [
          HutatsuPluginCapability.readingModeProvide,
          HutatsuPluginCapability.ttsProvide,
        ],
      );
      final result = hutatsuPluginPrepareReaderMode(
        context(
          approved: const {
            HutatsuPluginCapability.readingModeProvide,
            HutatsuPluginCapability.ttsProvide,
          },
        ),
        other,
        phase: HutatsuReaderModePhase.install,
        artifactBytes: artifact(),
        entryBytes: entry(),
        entrySha256: hutatsuPluginSha256Hex(entry()),
        consentBinding:
            HutatsuPluginConsentBinding.fromManifest(manifest()),
      );
      expect(
        result.reject,
        HutatsuReaderModePrepareReject.consentBindingMismatch,
      );
    });

    test('networkFetch dan storage terlarang untuk jalur ini',
        () {
      for (final capability in [
        HutatsuPluginCapability.networkFetch,
        HutatsuPluginCapability.ownStorage,
        HutatsuPluginCapability.chapterProvide,
      ]) {
        final m = manifest(
          capabilities: [
            HutatsuPluginCapability.readingModeProvide,
            capability,
          ],
        );
        expect(
          prepare(
            manifestOverride: m,
            ctx: context(
              approved: {
                HutatsuPluginCapability.readingModeProvide,
                capability,
              },
            ),
          ).reject,
          HutatsuReaderModePrepareReject.forbiddenCapability,
          reason: capability.wireName,
        );
      }
    });

    test('plugin gabungan TTS tetap boleh', () {
      final m = manifest(
        capabilities: const [
          HutatsuPluginCapability.readingModeProvide,
          HutatsuPluginCapability.ttsProvide,
          HutatsuPluginCapability.dictionaryProvide,
        ],
      );
      expect(
        prepare(
          manifestOverride: m,
          ctx: context(
            approved: const {
              HutatsuPluginCapability.readingModeProvide,
              HutatsuPluginCapability.ttsProvide,
              HutatsuPluginCapability.dictionaryProvide,
            },
          ),
        ).isOk,
        isTrue,
      );
    });

    test('kemampuan mode baca belum disetujui ditolak gate', () {
      final result = prepare(ctx: context(approved: const {}));
      expect(
        result.reject,
        HutatsuReaderModePrepareReject.gateRejected,
      );
    });

    test('manifest NSFW hanya lolos dengan toggle 18+', () {
      expect(
        prepare(manifestOverride: manifest(nsfw: true)).reject,
        HutatsuReaderModePrepareReject.gateRejected,
      );
      expect(
        prepare(
          manifestOverride: manifest(nsfw: true),
          ctx: context(adultToggle18: true),
        ).isOk,
        isTrue,
      );
    });

    test('sideload tanpa pengakuan ditolak gate', () {
      final m = manifest();
      final e = entry();
      final result = hutatsuPluginPrepareReaderMode(
        context(),
        m,
        phase: HutatsuReaderModePhase.install,
        artifactBytes: artifact(),
        entryBytes: e,
        entrySha256: hutatsuPluginSha256Hex(e),
        consentBinding:
            HutatsuPluginConsentBinding.fromManifest(m),
        source: HutatsuPluginSource.manualSideload,
      );
      expect(
        result.reject,
        HutatsuReaderModePrepareReject.gateRejected,
      );
    });

    test('bukan kind reader dan tanpa kemampuan ditolak', () {
      expect(
        prepare(
          manifestOverride:
              manifest(kind: HutatsuPluginKind.player),
        ).reject,
        HutatsuReaderModePrepareReject.notReaderKind,
      );
      expect(
        prepare(
          manifestOverride: manifest(
            capabilities: const [
              HutatsuPluginCapability.ttsProvide,
            ],
          ),
        ).reject,
        HutatsuReaderModePrepareReject.capabilityMissing,
      );
    });
  });

  group('perencana gaya efektif', () {
    test('preset sah tanpa penyesuaian', () {
      final result = plan();
      expect(result.isOk, isTrue);
      expect(result.style!.fontSizeSp, 18);
      expect(result.style!.lineHeightPermille, 1600);
      expect(result.style!.adjustments, isEmpty);
      expect(
        result.style!.contrastPermille,
        greaterThanOrEqualTo(4500),
      );
    });

    test('batas pengguna menang dan dilaporkan jujur', () {
      final small = plan(
        pack: HutatsuReaderModePack(
          presets: [preset(fontSizeSp: 12, lineHeightPermille: 1200)],
        ),
      );
      expect(small.style!.fontSizeSp, 14);
      expect(small.style!.lineHeightPermille, 1400);
      expect(
        small.style!.adjustments,
        containsAll([
          HutatsuReaderModeAdjustment
              .fontSizeRaisedToUserMinimum,
          HutatsuReaderModeAdjustment
              .lineHeightRaisedToUserMinimum,
        ]),
      );
      final large = plan(
        pack: HutatsuReaderModePack(
          presets: [preset(fontSizeSp: 32)],
        ),
      );
      expect(large.style!.fontSizeSp, 24);
      expect(
        large.style!.adjustments,
        [
          HutatsuReaderModeAdjustment
              .fontSizeLoweredToUserMaximum,
        ],
      );
    });

    test('kontras di bawah minimum pengguna diblokir', () {
      final result = plan(
        userLimits: const HutatsuReaderModeUserLimits(
          minFontSizeSp: 14,
          maxFontSizeSp: 24,
          minLineHeightPermille: 1400,
          minContrastPermille: 21000,
        ),
      );
      expect(
        result.block,
        HutatsuReaderModePlanBlock.contrastBelowUserMinimum,
      );
      expect(result.style, isNull);
    });

    test('gate profil dan opt-in fail-closed', () {
      expect(
        plan(ctx: context(isKids: true)).block,
        HutatsuReaderModePlanBlock.kidsProfile,
      );
      expect(
        plan(ctx: context(isIncognito: true)).block,
        HutatsuReaderModePlanBlock.incognito,
      );
      expect(
        plan(ctx: context(identityLoaded: false)).block,
        HutatsuReaderModePlanBlock.identityNotLoaded,
      );
      expect(
        plan(optedInForProfile: false).block,
        HutatsuReaderModePlanBlock.notOptedInForProfile,
      );
    });

    test('konten dewasa butuh toggle 18+', () {
      expect(
        plan(isAdultContent: true).block,
        HutatsuReaderModePlanBlock.adultNeedsToggle,
      );
      expect(
        plan(
          isAdultContent: true,
          ctx: context(adultToggle18: true),
        ).isOk,
        isTrue,
      );
    });

    test('preset tak dikenal dan sumber tak berlaku diblokir',
        () {
      expect(
        plan(presetId: 'tidak-ada').block,
        HutatsuReaderModePlanBlock.presetNotFound,
      );
      expect(
        plan(
          pack: HutatsuReaderModePack(
            presets: [
              preset(
                appliesTo: const [
                  HutatsuPluginReaderSourceKind.chapter,
                ],
              ),
            ],
          ),
          sourceKind: HutatsuPluginReaderSourceKind.page,
        ).block,
        HutatsuReaderModePlanBlock.sourceNotApplicable,
      );
    });

    test('paket manual rusak divalidasi ulang', () {
      expect(
        plan(
          pack: HutatsuReaderModePack(
            presets: [preset(foreground: '#F4ECD8')],
          ),
        ).block,
        HutatsuReaderModePlanBlock.invalidPack,
      );
      expect(
        plan(
          pack: HutatsuReaderModePack(presets: []),
        ).block,
        HutatsuReaderModePlanBlock.invalidPack,
      );
    });

    test('batas pengguna tidak sah diblokir', () {
      expect(
        plan(
          userLimits: const HutatsuReaderModeUserLimits(
            minFontSizeSp: 24,
            maxFontSizeSp: 14,
            minLineHeightPermille: 1400,
            minContrastPermille: 4500,
          ),
        ).block,
        HutatsuReaderModePlanBlock.invalidUserLimits,
      );
      expect(
        plan(
          userLimits: const HutatsuReaderModeUserLimits(
            minFontSizeSp: 14,
            maxFontSizeSp: 24,
            minLineHeightPermille: 1400,
            minContrastPermille: 3000,
          ),
        ).block,
        HutatsuReaderModePlanBlock.invalidUserLimits,
      );
    });

    test('hasil gaya immutable', () {
      final result = plan();
      expect(
        () => result.style!.adjustments.add(
          HutatsuReaderModeAdjustment
              .fontSizeRaisedToUserMinimum,
        ),
        throwsUnsupportedError,
      );
      final pack = HutatsuReaderModePack(presets: [preset()]);
      expect(
        () => pack.presets.add(preset(id: 'lain')),
        throwsUnsupportedError,
      );
    });
  });
}
