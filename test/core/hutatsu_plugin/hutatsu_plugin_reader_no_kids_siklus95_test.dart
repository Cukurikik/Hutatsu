import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

List<int> artifact() => utf8.encode('artefak-tts-1.0.0');

List<int> entry() => utf8.encode(
      jsonEncode({
        'schemaVersion': 1,
        'id': 'contoh.tts',
        'version': '1.0.0',
        'kind': 'reader',
        'runtime': 'declarative',
        'hooks': ['ttsProvide'],
        'voice': {
          'locales': ['id-ID', 'en-US'],
          'voiceGender': 'female',
          'speechRatePermille': 1100,
          'pitchPermille': 1000,
          'maxUtteranceChars': 200,
          'maxUtterancesPerRequest': 20,
          'pauseBetweenUtterancesMs': 250,
          'splitStrategy': 'sentence',
          'readPunctuation': false,
        },
      }),
    );

HutatsuPluginManifest manifest() => HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'contoh.tts',
      name: 'Contoh TTS',
      version: '1.0.0',
      kind: HutatsuPluginKind.reader,
      capabilities: const [HutatsuPluginCapability.ttsProvide],
      entryUrl: 'https://plugins.example.com/tts/entry.json',
      artifactUrl: 'https://cdn.example.com/tts.zip',
      sha256: hutatsuPluginSha256Hex(artifact()),
      entrySha256: hutatsuPluginSha256Hex(entry()),
      nsfw: false,
      minAppVersion: '2.3.0',
    );

HutatsuPluginGateContext ctx({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) =>
    HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: isIncognito,
      adultToggle18: adultToggle18,
      currentAppVersion: '2.3.7',
      approvedCapabilities: const {
        HutatsuPluginCapability.ttsProvide,
      },
    );

void main() {
  test('siklus95 seam reader tts/mode/dictionary nol gate Kids', () {
    for (final path in [
      'lib/core/hutatsu_plugin/reader/'
          'hutatsu_plugin_reader_tts.dart',
      'lib/core/hutatsu_plugin/reader/'
          'hutatsu_plugin_reader_mode.dart',
      'lib/core/hutatsu_plugin/reader/'
          'hutatsu_plugin_reader_dictionary.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('Kids'), isFalse, reason: path);
      expect(src.contains('isKids'), isFalse, reason: path);
      expect(src.contains('kidsProfile'), isFalse, reason: path);
    }
    for (final names in [
      HutatsuReaderTtsPrepareReject.values.map((e) => e.name),
      HutatsuReaderTtsPlanBlock.values.map((e) => e.name),
      HutatsuReaderModePrepareReject.values.map((e) => e.name),
      HutatsuReaderModePlanBlock.values.map((e) => e.name),
      HutatsuReaderDictionaryPrepareReject.values
          .map((e) => e.name),
      HutatsuReaderDictionaryLookupBlock.values
          .map((e) => e.name),
    ]) {
      expect(names, isNot(contains('kidsProfile')));
    }

    // Prepare konteks umur masih gateRejected via gate
    // fondasi bersama (residual stack, tidak disentuh).
    final m = manifest();
    final prepared = hutatsuPluginPrepareReaderTtsProfile(
      ctx(isKids: true),
      m,
      phase: HutatsuReaderTtsPhase.install,
      artifactBytes: artifact(),
      entryBytes: entry(),
      entrySha256: hutatsuPluginSha256Hex(entry()),
      consentBinding:
          HutatsuPluginConsentBinding.fromManifest(m),
    );
    expect(
      prepared.reject,
      HutatsuReaderTtsPrepareReject.gateRejected,
    );
    expect(
      prepared.gateDecision,
      HutatsuPluginGateDecision.kidsProfile,
    );

    // Plan konteks umur tidak diblokir seam; incognito,
    // identitas, opt-in, dewasa toggle 18+ utuh.
    HutatsuReaderTtsUtterancePlan plan(
      HutatsuPluginGateContext context, {
      bool optedIn = true,
      bool adult = false,
    }) =>
        hutatsuPluginPlanReaderTtsUtterances(
          context,
          HutatsuReaderTtsVoiceProfile(
            locales: ['id-ID'],
            voiceGender: HutatsuReaderTtsVoiceGender.female,
            speechRatePermille: 1100,
            pitchPermille: 1000,
            maxUtteranceChars: 200,
            maxUtterancesPerRequest: 20,
            pauseBetweenUtterancesMs: 250,
            splitStrategy:
                HutatsuReaderTtsSplitStrategy.sentence,
            readPunctuation: false,
          ),
          optedInForProfile: optedIn,
          textApproved: true,
          isAdultContent: adult,
          locale: 'id-ID',
          text: 'Halo dunia.',
          userLimits: const HutatsuReaderTtsUserLimits(
            maxSpeechRatePermille: 2000,
            maxUtterancesPerRequest: 64,
          ),
        );
    expect(plan(ctx(isKids: true)).isBlocked, isFalse);
    expect(
      plan(ctx(isKids: true, isIncognito: true)).block,
      HutatsuReaderTtsPlanBlock.incognito,
    );
    expect(
      plan(ctx(isKids: true, identityLoaded: false)).block,
      HutatsuReaderTtsPlanBlock.identityNotLoaded,
    );
    expect(
      plan(ctx(isKids: true), optedIn: false).block,
      HutatsuReaderTtsPlanBlock.notOptedIn,
    );
    expect(
      plan(ctx(isKids: true), adult: true).block,
      HutatsuReaderTtsPlanBlock.adultNotAllowed,
    );
  });
}
