import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

List<int> artifact() => utf8.encode('artefak-tts-1.0.0');

Map<String, dynamic> voiceMap({
  Map<String, dynamic> overrides = const {},
}) {
  return {
    'locales': ['id-ID', 'en-US'],
    'voiceGender': 'female',
    'speechRatePermille': 1100,
    'pitchPermille': 1000,
    'maxUtteranceChars': 200,
    'maxUtterancesPerRequest': 20,
    'pauseBetweenUtterancesMs': 250,
    'splitStrategy': 'sentence',
    'readPunctuation': false,
    ...overrides,
  };
}

List<int> entry({
  String id = 'contoh.tts',
  String version = '1.0.0',
  String kind = 'reader',
  String runtime = 'declarative',
  List<String> hooks = const ['ttsProvide'],
  Map<String, dynamic>? voice,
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
      'voice': voice ?? voiceMap(),
      ...extra,
    }),
  );
}

HutatsuPluginManifest manifest({
  HutatsuPluginKind kind = HutatsuPluginKind.reader,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.ttsProvide,
  ],
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.tts',
    name: 'Contoh TTS',
    version: '1.0.0',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/tts/entry.json',
    artifactUrl: 'https://cdn.example.com/tts.zip',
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
    HutatsuPluginCapability.ttsProvide,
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

HutatsuReaderTtsPrepareResult prepare({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? manifestOverride,
  HutatsuReaderTtsPhase phase = HutatsuReaderTtsPhase.install,
  List<int>? entryBytes,
  String? entrySha256,
  bool omitBinding = false,
  bool enabledForProfile = false,
}) {
  final m = manifestOverride ?? manifest();
  final e = entryBytes ?? entry();
  return hutatsuPluginPrepareReaderTtsProfile(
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

HutatsuReaderTtsVoiceProfile profile({
  List<String> locales = const ['id-ID', 'en-US'],
  HutatsuReaderTtsVoiceGender voiceGender =
      HutatsuReaderTtsVoiceGender.female,
  int speechRatePermille = 1100,
  int pitchPermille = 1000,
  int maxUtteranceChars = 200,
  int maxUtterancesPerRequest = 20,
  int pauseBetweenUtterancesMs = 250,
  HutatsuReaderTtsSplitStrategy splitStrategy =
      HutatsuReaderTtsSplitStrategy.sentence,
  bool readPunctuation = false,
}) {
  return HutatsuReaderTtsVoiceProfile(
    locales: locales,
    voiceGender: voiceGender,
    speechRatePermille: speechRatePermille,
    pitchPermille: pitchPermille,
    maxUtteranceChars: maxUtteranceChars,
    maxUtterancesPerRequest: maxUtterancesPerRequest,
    pauseBetweenUtterancesMs: pauseBetweenUtterancesMs,
    splitStrategy: splitStrategy,
    readPunctuation: readPunctuation,
  );
}

HutatsuReaderTtsUtterancePlan plan({
  HutatsuPluginGateContext? ctx,
  HutatsuReaderTtsVoiceProfile? profileOverride,
  bool optedInForProfile = true,
  bool textApproved = true,
  bool isAdultContent = false,
  String locale = 'id-ID',
  String text = 'Halo dunia. Apa kabar? Baik-baik saja!',
  HutatsuReaderTtsUserLimits userLimits =
      const HutatsuReaderTtsUserLimits(
    maxSpeechRatePermille: 2000,
    maxUtterancesPerRequest: 64,
  ),
}) {
  return hutatsuPluginPlanReaderTtsUtterances(
    ctx ?? context(),
    profileOverride ?? profile(),
    optedInForProfile: optedInForProfile,
    textApproved: textApproved,
    isAdultContent: isAdultContent,
    locale: locale,
    text: text,
    userLimits: userLimits,
  );
}

void main() {
  group('parse entry profil suara', () {
    test('entry sah menghasilkan profil persis', () {
      final result = hutatsuPluginParseReaderTtsProfileEntry(
        entry(),
        manifest(),
      );
      expect(result.isOk, isTrue);
      expect(result.profile!.locales, ['id-ID', 'en-US']);
      expect(result.profile!.speechRatePermille, 1100);
      expect(
        result.profile!.splitStrategy,
        HutatsuReaderTtsSplitStrategy.sentence,
      );
    });

    test('runtime bukan declarative ditolak', () {
      for (final runtime in ['dart', 'js', 'native', '']) {
        final result = hutatsuPluginParseReaderTtsProfileEntry(
          entry(runtime: runtime),
          manifest(),
        );
        expect(
          result.reject,
          HutatsuReaderTtsProfileReject.badRuntime,
          reason: runtime,
        );
      }
    });

    test('identitas entry beda manifest ditolak', () {
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(id: 'lain.tts'),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.identityMismatch,
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(version: '2.0.0'),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.identityMismatch,
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(kind: 'player'),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.identityMismatch,
      );
    });

    test('hooks wajib persis ttsProvide', () {
      for (final hooks in [
        <String>[],
        ['dictionaryProvide'],
        ['ttsProvide', 'dictionaryProvide'],
        ['ttsProvide', 'ttsProvide'],
        ['networkFetch'],
      ]) {
        final result = hutatsuPluginParseReaderTtsProfileEntry(
          entry(hooks: hooks),
          manifest(
            capabilities: const [
              HutatsuPluginCapability.ttsProvide,
              HutatsuPluginCapability.dictionaryProvide,
            ],
          ),
        );
        expect(
          result.reject,
          HutatsuReaderTtsProfileReject.badHooks,
          reason: '$hooks',
        );
      }
    });

    test('field tak dikenal dan kredensial ditolak', () {
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(extra: {'voiceName': 'suara-rahasia'}),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.unknownField,
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(
            voice: voiceMap(
              overrides: {'audioUrl': 'https://x.example.com/a.mp3'},
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.unknownField,
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(
            voice: voiceMap(overrides: {'apiKey': 'rahasia'}),
          ),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.credentialField,
      );
    });

    test('field hilang ditolak di entry dan voice', () {
      final noVoice = utf8.encode(
        jsonEncode({
          'schemaVersion': 1,
          'id': 'contoh.tts',
          'version': '1.0.0',
          'kind': 'reader',
          'runtime': 'declarative',
          'hooks': ['ttsProvide'],
        }),
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          noVoice,
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.missingField,
      );
      final voice = voiceMap()..remove('pitchPermille');
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(voice: voice),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.missingField,
      );
    });

    test('kunci ganda bersarang di voice ditolak', () {
      final raw = '{"schemaVersion":1,"id":"contoh.tts",'
          '"version":"1.0.0","kind":"reader",'
          '"runtime":"declarative","hooks":["ttsProvide"],'
          '"voice":{"locales":["id-ID"],"voiceGender":"female",'
          '"speechRatePermille":1000,"speechRatePermille":2000,'
          '"pitchPermille":1000,"maxUtteranceChars":200,'
          '"maxUtterancesPerRequest":20,'
          '"pauseBetweenUtterancesMs":0,'
          '"splitStrategy":"sentence","readPunctuation":false}}';
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          utf8.encode(raw),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.duplicateKey,
      );
    });

    test('schemaVersion bukan int 1 ditolak', () {
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(schemaVersion: 2),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.badSchemaVersion,
      );
      final raw = utf8
          .decode(entry())
          .replaceFirst('"schemaVersion":1', '"schemaVersion":true');
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          utf8.encode(raw),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.badSchemaVersion,
      );
    });

    test('locale tidak sah, ganda, dan berlebih ditolak', () {
      for (final locales in [
        <String>[],
        ['ID-id'],
        ['id_ID'],
        ['id-ID-x-private'],
        ['id-ID', 'id-ID'],
        ['toolonglanguage'],
        List.filled(9, 'id-ID'),
      ]) {
        final result = hutatsuPluginParseReaderTtsProfileEntry(
          entry(voice: voiceMap(overrides: {'locales': locales})),
          manifest(),
        );
        expect(result.isOk, isFalse, reason: '$locales');
      }
    });

    test('tipe longgar ditolak: double dan bool bukan int', () {
      for (final overrides in [
        {'speechRatePermille': 1100.0},
        {'pitchPermille': true},
        {'readPunctuation': 'false'},
        {'voiceGender': 'robot'},
        {'splitStrategy': 'word'},
      ]) {
        final result = hutatsuPluginParseReaderTtsProfileEntry(
          entry(voice: voiceMap(overrides: overrides)),
          manifest(),
        );
        expect(
          result.reject,
          HutatsuReaderTtsProfileReject.badProfile,
          reason: '$overrides',
        );
      }
    });

    test('rentang profil di luar batas ditolak', () {
      for (final overrides in [
        {'speechRatePermille': 499},
        {'speechRatePermille': 2001},
        {'pitchPermille': 0},
        {'maxUtteranceChars': 39},
        {'maxUtteranceChars': 1001},
        {'maxUtterancesPerRequest': 0},
        {'maxUtterancesPerRequest': 65},
        {'pauseBetweenUtterancesMs': -1},
        {'pauseBetweenUtterancesMs': 2001},
      ]) {
        final result = hutatsuPluginParseReaderTtsProfileEntry(
          entry(voice: voiceMap(overrides: overrides)),
          manifest(),
        );
        expect(
          result.reject,
          HutatsuReaderTtsProfileReject.outOfRange,
          reason: '$overrides',
        );
      }
    });

    test('hasil kali cap melebihi total reader tidak koheren', () {
      final result = hutatsuPluginParseReaderTtsProfileEntry(
        entry(
          voice: voiceMap(
            overrides: {
              'maxUtteranceChars': 1000,
              'maxUtterancesPerRequest': 9,
            },
          ),
        ),
        manifest(),
      );
      expect(
        result.reject,
        HutatsuReaderTtsProfileReject.incoherent,
      );
      // Tepat di batas total sah.
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(
            voice: voiceMap(
              overrides: {
                'maxUtteranceChars': 1000,
                'maxUtterancesPerRequest': 8,
              },
            ),
          ),
          manifest(),
        ).isOk,
        isTrue,
      );
    });

    test('byte entry rusak dan terlalu besar ditolak', () {
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          [0xff, 0xfe, 0x00],
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.invalidBytes,
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          List.filled(hutatsuReaderTtsEntryMaxBytes + 1, 0x20),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.tooLarge,
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          utf8.encode('[1,2]'),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.notJsonObject,
      );
    });
  });

  group('prepare dua fase', () {
    test('install sah menghasilkan rencana terpin', () {
      final e = entry();
      final result = prepare(entryBytes: e);
      expect(result.isOk, isTrue);
      expect(result.plan!.pluginId, 'contoh.tts');
      expect(
        result.plan!.entrySha256,
        hutatsuPluginSha256Hex(e),
      );
      expect(result.plan!.profile.locales, ['id-ID', 'en-US']);
    });

    test('konteks incognito/belum termuat sebelum byte, umur via gate fondasi', () {
      // Entry sengaja rusak: konteks tetap menang,
      // isi profil tidak bocor lewat urutan penolakan.
      final rusak = utf8.encode('bukan json');
      expect(
        prepare(
          ctx: context(identityLoaded: false),
          entryBytes: rusak,
        ).reject,
        HutatsuReaderTtsPrepareReject.identityNotLoaded,
      );
      expect(
        // Umur bukan seam reader: entry sah ditolak
        // gate fondasi bersama (residual stack).
        prepare(ctx: context(isKids: true)).reject,
        HutatsuReaderTtsPrepareReject.gateRejected,
      );
      expect(
        prepare(
          ctx: context(isIncognito: true),
          entryBytes: rusak,
        ).reject,
        HutatsuReaderTtsPrepareReject.incognito,
      );
    });

    test('kind bukan reader dan tanpa ttsProvide ditolak', () {
      expect(
        prepare(
          manifestOverride: manifest(
            kind: HutatsuPluginKind.player,
            capabilities: const [
              HutatsuPluginCapability.playbackProvide,
            ],
          ),
        ).reject,
        HutatsuReaderTtsPrepareReject.notReaderKind,
      );
      expect(
        prepare(
          manifestOverride: manifest(
            capabilities: const [
              HutatsuPluginCapability.dictionaryProvide,
            ],
          ),
        ).reject,
        HutatsuReaderTtsPrepareReject.capabilityMissing,
      );
    });

    test('kemampuan terlarang jalur deklaratif ditolak', () {
      for (final capability
          in hutatsuReaderTtsForbiddenCapabilities) {
        final result = prepare(
          manifestOverride: manifest(
            capabilities: [
              HutatsuPluginCapability.ttsProvide,
              capability,
            ],
          ),
          ctx: context(
            approved: {
              HutatsuPluginCapability.ttsProvide,
              capability,
            },
          ),
        );
        expect(
          result.reject,
          HutatsuReaderTtsPrepareReject.forbiddenCapability,
          reason: capability.name,
        );
      }
    });

    test('plugin gabungan kamus/mode baca tetap boleh', () {
      final m = manifest(
        capabilities: const [
          HutatsuPluginCapability.ttsProvide,
          HutatsuPluginCapability.dictionaryProvide,
          HutatsuPluginCapability.readingModeProvide,
        ],
      );
      final result = prepare(
        manifestOverride: m,
        ctx: context(
          approved: const {
            HutatsuPluginCapability.ttsProvide,
            HutatsuPluginCapability.dictionaryProvide,
            HutatsuPluginCapability.readingModeProvide,
          },
        ),
      );
      expect(result.isOk, isTrue);
    });

    test('binding persetujuan hilang/tidak cocok ditolak', () {
      expect(
        prepare(omitBinding: true).reject,
        HutatsuReaderTtsPrepareReject.consentBindingMissing,
      );
      final lain = manifest(nsfw: true);
      final result = hutatsuPluginPrepareReaderTtsProfile(
        context(adultToggle18: true),
        manifest(),
        phase: HutatsuReaderTtsPhase.install,
        artifactBytes: artifact(),
        entryBytes: entry(),
        entrySha256: hutatsuPluginSha256Hex(entry()),
        consentBinding:
            HutatsuPluginConsentBinding.fromManifest(lain),
      );
      expect(
        result.reject,
        HutatsuReaderTtsPrepareReject.consentBindingMismatch,
      );
    });

    test('pin rusak, kosong, dan tidak cocok ditolak', () {
      expect(
        prepare(entrySha256: 'bukan-hash').reject,
        HutatsuReaderTtsPrepareReject.entryPinMalformed,
      );
      expect(
        prepare(entryBytes: const []).reject,
        HutatsuReaderTtsPrepareReject.entryEmpty,
      );
      // Hash diperiksa sebelum parse: entry rusak
      // dengan pin salah = pinMismatch, bukan isi.
      expect(
        prepare(
          entryBytes: utf8.encode('bukan json'),
          entrySha256: hutatsuPluginSha256Hex(entry()),
        ).reject,
        HutatsuReaderTtsPrepareReject.entryPinMismatch,
      );
    });

    test('entry tidak sah sesudah pin cocok ditolak', () {
      final e = entry(runtime: 'dart');
      final result = prepare(entryBytes: e);
      expect(
        result.reject,
        HutatsuReaderTtsPrepareReject.entryInvalid,
      );
      expect(
        result.entryReject,
        HutatsuReaderTtsProfileReject.badRuntime,
      );
    });

    test('load wajib opt-in per profil', () {
      expect(
        prepare(phase: HutatsuReaderTtsPhase.load).reject,
        HutatsuReaderTtsPrepareReject.notEnabledForProfile,
      );
      expect(
        prepare(
          phase: HutatsuReaderTtsPhase.load,
          enabledForProfile: true,
        ).isOk,
        isTrue,
      );
    });

    test('gate fondasi: persetujuan sensitif wajib', () {
      final result = prepare(
        ctx: context(approved: const {}),
      );
      expect(
        result.reject,
        HutatsuReaderTtsPrepareReject.gateRejected,
      );
      expect(result.gateDecision, isNotNull);
    });

    test('manifest NSFW hanya dengan toggle 18+', () {
      final m = manifest(nsfw: true);
      expect(
        prepare(manifestOverride: m).reject,
        HutatsuReaderTtsPrepareReject.gateRejected,
      );
      expect(
        prepare(
          manifestOverride: m,
          ctx: context(adultToggle18: true),
        ).isOk,
        isTrue,
      );
    });
  });

  group('perencana ujaran', () {
    test('pemisahan kalimat dasar deterministik', () {
      final result = plan();
      expect(result.isBlocked, isFalse);
      expect(result.utterances, [
        'Halo dunia.',
        'Apa kabar?',
        'Baik-baik saja!',
      ]);
      expect(result.effectiveSpeechRatePermille, 1100);
      expect(result.deferredUtteranceCount, 0);
    });

    test('gate profil/opt-in sebelum teks diproses', () {
      expect(
        plan(ctx: context(identityLoaded: false)).block,
        HutatsuReaderTtsPlanBlock.identityNotLoaded,
      );
      expect(plan(ctx: context(isKids: true)).isBlocked, isFalse);
      expect(
        plan(ctx: context(isIncognito: true)).block,
        HutatsuReaderTtsPlanBlock.incognito,
      );
      final blocked = plan(optedInForProfile: false);
      expect(blocked.block, HutatsuReaderTtsPlanBlock.notOptedIn);
      expect(blocked.utterances, isEmpty);
    });

    test('teks tanpa persetujuan eksplisit diblokir', () {
      final result = plan(textApproved: false);
      expect(
        result.block,
        HutatsuReaderTtsPlanBlock.textNotApproved,
      );
      expect(result.utterances, isEmpty);
    });

    test('konten dewasa hanya dengan toggle 18+', () {
      expect(
        plan(isAdultContent: true).block,
        HutatsuReaderTtsPlanBlock.adultNotAllowed,
      );
      expect(
        plan(
          isAdultContent: true,
          ctx: context(adultToggle18: true),
        ).isBlocked,
        isFalse,
      );
    });

    test('locale wajib sah dan didukung profil persis', () {
      expect(
        plan(locale: 'ID_id').block,
        HutatsuReaderTtsPlanBlock.invalidLocale,
      );
      expect(
        plan(locale: 'ja-JP').block,
        HutatsuReaderTtsPlanBlock.localeNotSupported,
      );
      // Bahasa saja tidak cocok dengan id-ID: tanpa
      // fallback diam.
      expect(
        plan(locale: 'id').block,
        HutatsuReaderTtsPlanBlock.localeNotSupported,
      );
      expect(plan(locale: 'en-US').isBlocked, isFalse);
    });

    test('profil manual tidak sah divalidasi ulang', () {
      expect(
        plan(
          profileOverride: profile(speechRatePermille: 3000),
        ).block,
        HutatsuReaderTtsPlanBlock.invalidProfile,
      );
      expect(
        plan(
          profileOverride: profile(locales: const ['bukan locale']),
        ).block,
        HutatsuReaderTtsPlanBlock.invalidProfile,
      );
    });

    test('batas pengguna tidak sah diblokir', () {
      expect(
        plan(
          userLimits: const HutatsuReaderTtsUserLimits(
            maxSpeechRatePermille: 100,
            maxUtterancesPerRequest: 10,
          ),
        ).block,
        HutatsuReaderTtsPlanBlock.invalidUserLimits,
      );
      expect(
        plan(
          userLimits: const HutatsuReaderTtsUserLimits(
            maxSpeechRatePermille: 1000,
            maxUtterancesPerRequest: 0,
          ),
        ).block,
        HutatsuReaderTtsPlanBlock.invalidUserLimits,
      );
    });

    test('plugin hanya memperketat laju dan jumlah ujaran', () {
      final result = plan(
        userLimits: const HutatsuReaderTtsUserLimits(
          maxSpeechRatePermille: 900,
          maxUtterancesPerRequest: 2,
        ),
      );
      expect(result.effectiveSpeechRatePermille, 900);
      expect(result.utterances.length, 2);
      expect(result.deferredUtteranceCount, 1);
      expect(result.deferredChars, 'Baik-baik saja!'.length);
      // Profil lebih ketat dari pengguna: profil menang.
      final ketat = plan(
        profileOverride: profile(
          speechRatePermille: 700,
          maxUtterancesPerRequest: 1,
        ),
      );
      expect(ketat.effectiveSpeechRatePermille, 700);
      expect(ketat.utterances.length, 1);
      expect(ketat.deferredUtteranceCount, 2);
    });

    test('strategi klausa memisah koma, kalimat tidak', () {
      const text = 'Pagi ini cerah, burung berkicau, '
          'dan angin bertiup pelan.';
      expect(plan(text: text).utterances, [text]);
      final clause = plan(
        text: text,
        profileOverride: profile(
          splitStrategy: HutatsuReaderTtsSplitStrategy.clause,
        ),
      );
      expect(clause.utterances, [
        'Pagi ini cerah,',
        'burung berkicau,',
        'dan angin bertiup pelan.',
      ]);
    });

    test('koma desimal tidak memisah klausa', () {
      final clause = plan(
        text: 'Harganya 3,5 ribu saja.',
        profileOverride: profile(
          splitStrategy: HutatsuReaderTtsSplitStrategy.clause,
        ),
      );
      expect(clause.utterances, ['Harganya 3,5 ribu saja.']);
    });

    test('strategi paragraf menghormati batas paragraf', () {
      final result = plan(
        text: 'Paragraf satu tanpa titik\n\n'
            'Paragraf dua. Kalimat kedua.',
        profileOverride: profile(
          splitStrategy: HutatsuReaderTtsSplitStrategy.paragraph,
        ),
      );
      expect(result.utterances, [
        'Paragraf satu tanpa titik',
        'Paragraf dua.',
        'Kalimat kedua.',
      ]);
    });

    test('rangkaian tanda akhir dan kutip penutup satu batas', () {
      final result = plan(
        text: 'Benarkah?! "Sungguh." Lalu pergi...',
      );
      expect(result.utterances, [
        'Benarkah?!',
        '"Sungguh."',
        'Lalu pergi...',
      ]);
    });

    test('ujaran panjang dipotong pada batas kata', () {
      final words = List.filled(30, 'kata').join(' ');
      final result = plan(
        text: '$words.',
        profileOverride: profile(maxUtteranceChars: 40),
      );
      expect(result.utterances.length, greaterThan(1));
      for (final utterance in result.utterances) {
        expect(utterance.length, lessThanOrEqualTo(40));
        expect(utterance, isNot(contains('  ')));
      }
      // Tidak ada kata hilang.
      expect(
        result.utterances.join(' ').replaceAll('.', ''),
        words,
      );
    });

    test('kata tunggal raksasa dipotong keras tanpa belah '
        'surrogate', () {
      final long = 'a' * 95;
      final result = plan(
        text: long,
        profileOverride: profile(maxUtteranceChars: 40),
      );
      expect(
        result.utterances.map((u) => u.length),
        [40, 40, 15],
      );
      final emoji = '😀' * 30; // 60 code unit
      final emojiResult = plan(
        text: emoji,
        profileOverride: profile(maxUtteranceChars: 41),
      );
      for (final utterance in emojiResult.utterances) {
        // Tidak ada surrogate tunggal di hasil.
        expect(
          utterance.runes.any(
            (r) => r >= 0xd800 && r <= 0xdfff,
          ),
          isFalse,
        );
      }
      expect(emojiResult.utterances.join(), emoji);
    });

    test('teks tidak sah diblokir', () {
      for (final text in [
        '',
        '   \n\t ',
        'a' * (hutatsuReaderTtsMaxTextLength + 1),
        'halo\u0007dunia',
        'halo\u202Edunia',
        'halo\u2066dunia',
        'halo\ud800dunia',
      ]) {
        expect(
          plan(text: text).block,
          HutatsuReaderTtsPlanBlock.invalidText,
          reason: 'panjang ${text.length}',
        );
      }
    });

    test('teks tepat di cap sah', () {
      final text = '${'a' * 3999}.';
      final result = plan(
        text: text,
        profileOverride: profile(
          maxUtteranceChars: 1000,
          maxUtterancesPerRequest: 8,
        ),
      );
      expect(result.isBlocked, isFalse);
      expect(result.plannedChars, 4000);
    });

    test('hasil rencana immutable', () {
      final result = plan();
      expect(
        () => result.utterances.add('sisipan'),
        throwsUnsupportedError,
      );
      final parsed = hutatsuPluginParseReaderTtsProfileEntry(
        entry(),
        manifest(),
      );
      expect(
        () => parsed.profile!.locales.add('ja-JP'),
        throwsUnsupportedError,
      );
    });
  });

  group('probe adversarial', () {
    test('hooks non-string dan locales non-string ditolak', () {
      final hooksAngka = utf8.encode(
        jsonEncode({
          'schemaVersion': 1,
          'id': 'contoh.tts',
          'version': '1.0.0',
          'kind': 'reader',
          'runtime': 'declarative',
          'hooks': [42],
          'voice': voiceMap(),
        }),
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          hooksAngka,
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.badHooks,
      );
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(
          entry(
            voice: voiceMap(
              overrides: {
                'locales': [42],
              },
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderTtsProfileReject.badProfile,
      );
    });

    test('capability di luar allowedKinds reader ditolak gate',
        () {
      final m = manifest(
        capabilities: const [
          HutatsuPluginCapability.ttsProvide,
          HutatsuPluginCapability.syncRead,
        ],
      );
      final result = prepare(
        manifestOverride: m,
        ctx: context(
          approved: const {
            HutatsuPluginCapability.ttsProvide,
            HutatsuPluginCapability.syncRead,
          },
        ),
      );
      expect(result.isOk, isFalse);
    });

    test('sideload tanpa pengakuan peringatan ditolak gate', () {
      final m = manifest();
      final e = entry();
      final result = hutatsuPluginPrepareReaderTtsProfile(
        context(),
        m,
        phase: HutatsuReaderTtsPhase.install,
        artifactBytes: artifact(),
        entryBytes: e,
        entrySha256: hutatsuPluginSha256Hex(e),
        consentBinding:
            HutatsuPluginConsentBinding.fromManifest(m),
        source: HutatsuPluginSource.manualSideload,
      );
      expect(
        result.reject,
        HutatsuReaderTtsPrepareReject.gateRejected,
      );
    });

    test('jam dan rasio tidak memisah klausa', () {
      final clause = plan(
        text: 'Mulai pukul 12:30, selesai 13:45.',
        profileOverride: profile(
          splitStrategy: HutatsuReaderTtsSplitStrategy.clause,
        ),
      );
      expect(clause.utterances, [
        'Mulai pukul 12:30,',
        'selesai 13:45.',
      ]);
    });

    test('entry BOM dan byte nol ditolak fail-closed', () {
      final bom = [0xef, 0xbb, 0xbf, ...entry()];
      expect(
        hutatsuPluginParseReaderTtsProfileEntry(bom, manifest())
            .isOk,
        isFalse,
      );
      expect(
        prepare(entryBytes: bom).reject,
        HutatsuReaderTtsPrepareReject.entryInvalid,
      );
    });
  });
}
