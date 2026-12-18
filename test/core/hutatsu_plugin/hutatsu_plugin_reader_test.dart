import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-reader-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

const allReaderCapabilities = <HutatsuPluginCapability>{
  HutatsuPluginCapability.ttsProvide,
  HutatsuPluginCapability.dictionaryProvide,
  HutatsuPluginCapability.readingModeProvide,
};

Map<String, dynamic> manifestJson({
  String kind = 'reader',
  List<Object?> capabilities = const [
    'ttsProvide',
    'dictionaryProvide',
    'readingModeProvide',
  ],
  String entry = 'https://plugins.example.com/reader/entry.json',
  String artifact = 'https://cdn.example.com/reader.zip',
  Object? nsfw = false,
  Map<String, dynamic> extra = const {},
}) {
  return <String, dynamic>{
    'schemaVersion': 1,
    'id': 'contoh.reader',
    'name': 'Contoh Reader',
    'version': '1.0.0',
    'kind': kind,
    'capabilities': capabilities,
    'entry': entry,
    'artifact': artifact,
    'sha256': fixtureHash,
    'entrySha256': fixtureHash,
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
    ...extra,
  };
}

HutatsuPluginManifest manifest({
  HutatsuPluginKind kind = HutatsuPluginKind.reader,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.ttsProvide,
    HutatsuPluginCapability.dictionaryProvide,
    HutatsuPluginCapability.readingModeProvide,
  ],
  String entryUrl = 'https://plugins.example.com/reader/entry.json',
  String artifactUrl = 'https://cdn.example.com/reader.zip',
  String? homepageUrl,
  bool nsfw = false,
  String name = 'Contoh Reader',
  String version = '1.0.0',
  String? sha256Value,
  String minAppVersion = '2.3.0',
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.reader',
    name: name,
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: entryUrl,
    artifactUrl: artifactUrl,
    sha256: sha256Value ?? fixtureHash,
    entrySha256: fixtureHash,
    nsfw: nsfw,
    minAppVersion: minAppVersion,
    homepageUrl: homepageUrl,
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  String currentAppVersion = '2.3.7',
  Set<HutatsuPluginCapability> approved = allReaderCapabilities,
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

HutatsuPluginReaderRequest requestFor(
  HutatsuPluginReaderOperation operation, {
  String? text,
  String locale = 'id-ID',
  bool textApproved = true,
  double? speechRate,
}) {
  return HutatsuPluginReaderRequest(
    schemaVersion: 1,
    operation: operation,
    text: text ??
        switch (operation) {
          HutatsuPluginReaderOperation.tts =>
            'Bab satu dimulai di pagi hari.',
          HutatsuPluginReaderOperation.dictionary => 'fajar',
          HutatsuPluginReaderOperation.readingMode =>
            'Bab satu.\n\nFajar menyingsing di ufuk timur.',
        },
    locale: locale,
    sourceKind: HutatsuPluginReaderSourceKind.chapter,
    textApproved: textApproved,
    speechRate: speechRate,
  );
}

Map<String, dynamic> requestJson({
  String operation = 'tts',
  Object? text = 'Bab satu dimulai di pagi hari.',
  Object? locale = 'id-ID',
  Object? sourceKind = 'chapter',
  Object? textApproved = true,
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'schemaVersion': 1,
    'operation': operation,
    'text': text,
    'locale': locale,
    'sourceKind': sourceKind,
    'textApproved': textApproved,
    ...extra,
  };
  for (final key in remove) {
    map.remove(key);
  }
  return map;
}

HutatsuPluginReaderGateResult gate({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? plugin,
  HutatsuPluginReaderOperation operation =
      HutatsuPluginReaderOperation.tts,
  HutatsuPluginReaderRequest? request,
  HutatsuPluginConsentBinding? binding,
  bool useBinding = true,
}) {
  final pluginManifest = plugin ?? manifest();
  return hutatsuPluginReaderGate(
    context: ctx ?? context(),
    manifest: pluginManifest,
    operation: operation,
    request: request ?? requestFor(operation),
    consentBinding: useBinding
        ? (binding ??
            HutatsuPluginConsentBinding.fromManifest(pluginManifest))
        : null,
  );
}

HutatsuPluginReaderResponseForRequestResult validateForRequest(
  HutatsuPluginReaderRequest request,
  HutatsuPluginReaderResponse response, {
  HutatsuPluginManifest? plugin,
  HutatsuPluginGateContext? ctx,
  HutatsuPluginConsentBinding? binding,
  bool useBinding = true,
}) {
  final pluginManifest = plugin ?? manifest();
  return hutatsuPluginReaderValidateResponseForRequest(
    context: ctx ?? context(),
    manifest: pluginManifest,
    consentBinding: useBinding
        ? (binding ??
            HutatsuPluginConsentBinding.fromManifest(pluginManifest))
        : null,
    request: request,
    response: response,
  );
}

void main() {
  group('manifest plugin reader', () {
    test('manifest reader sah: 3 kemampuan sensitif reader-only', () {
      final result = hutatsuPluginParseReaderManifest(
        jsonEncode(manifestJson()),
      );
      expect(result.isOk, isTrue, reason: '${result.reject}');
      final parsed = result.manifest!;
      expect(parsed.kind, HutatsuPluginKind.reader);
      expect(parsed.capabilities.toSet(), allReaderCapabilities);
      expect(parsed.sensitiveCapabilities, allReaderCapabilities);
      for (final capability in allReaderCapabilities) {
        expect(capability.isSensitive, isTrue);
        expect(capability.allowedKinds, {HutatsuPluginKind.reader});
        expect(capability.labelId, isNotEmpty);
      }
      expect(HutatsuPluginCapability.values, hasLength(22));
      expect(hutatsuPluginMaxCapabilities, 22);
      for (final operation in HutatsuPluginReaderOperation.values) {
        expect(
          hutatsuPluginReaderOperationFromWire(operation.wireName),
          operation,
        );
        expect(
          allReaderCapabilities.contains(operation.capability),
          isTrue,
        );
      }
    });

    test('kind bukan reader dan tanpa kemampuan reader ditolak', () {
      final player = hutatsuPluginParseReaderManifest(
        jsonEncode(manifestJson(
          kind: 'player',
          capabilities: const ['playbackProvide'],
        )),
      );
      expect(
        player.reject,
        HutatsuPluginReaderManifestReject.notReaderKind,
      );
      for (final capabilities in const [
        ['chapterProvide', 'pageProvide'],
        ['subtitleProvide'],
        ['ownStorage'],
      ]) {
        final result = hutatsuPluginParseReaderManifest(
          jsonEncode(manifestJson(capabilities: capabilities)),
        );
        expect(
          result.reject,
          HutatsuPluginReaderManifestReject.noReaderCapability,
          reason: '$capabilities',
        );
      }
      // Kemampuan reader di kind lain kena mismatch fondasi.
      final mismatch = hutatsuPluginParseReaderManifest(
        jsonEncode(manifestJson(kind: 'player')),
      );
      expect(
        mismatch.reject,
        HutatsuPluginReaderManifestReject.foundation,
      );
      expect(
        mismatch.foundationReject,
        HutatsuPluginManifestReject.capabilityKindMismatch,
      );
    });

    test('field tak dikenal/kredensial/URL privat/blacklist ditolak',
        () {
      HutatsuPluginReaderManifestResult parse(
        Map<String, dynamic> map,
      ) =>
          hutatsuPluginParseReaderManifest(jsonEncode(map));

      expect(
        parse(manifestJson(extra: {'fiturBaru': true}))
            .foundationReject,
        HutatsuPluginManifestReject.unknownField,
      );
      expect(
        parse(manifestJson(extra: {'apiToken': 'rahasia'}))
            .foundationReject,
        HutatsuPluginManifestReject.credentialField,
      );
      expect(
        parse(manifestJson(extra: {
          'author': 'Tim',
          'homepage': 'https://example.com/?token=rahasia',
        })).foundationReject,
        HutatsuPluginManifestReject.badHomepageUrl,
      );
      expect(
        parse(manifestJson(
          entry: 'https://127.0.0.1/reader/entry.json',
        )).foundationReject,
        HutatsuPluginManifestReject.privateHost,
      );
      expect(
        parse(manifestJson(
          artifact: 'https://sub.animeindo.cloud/reader.zip',
        )).foundationReject,
        HutatsuPluginManifestReject.blacklistedHost,
      );
      expect(
        parse(manifestJson(
          capabilities: const ['ttsProvide', 'profileRead'],
        )).foundationReject,
        HutatsuPluginManifestReject.credentialCapability,
      );
      expect(
        parse(manifestJson(
          capabilities: const ['ttsProvide', 'historyRead'],
        )).foundationReject,
        HutatsuPluginManifestReject.unknownCapability,
      );
      final duplicate = hutatsuPluginParseReaderManifest(
        '{"schemaVersion":1,"schemaVersion":1}',
      );
      expect(
        duplicate.foundationReject,
        HutatsuPluginManifestReject.duplicateKey,
      );
    });

    test('manifest manual divalidasi ulang strukturnya', () {
      expect(hutatsuPluginValidateReaderManifest(manifest()).isOk,
          isTrue);
      final duplicate = hutatsuPluginValidateReaderManifest(
        manifest(capabilities: const [
          HutatsuPluginCapability.ttsProvide,
          HutatsuPluginCapability.ttsProvide,
        ]),
      );
      expect(
        duplicate.foundationReject,
        HutatsuPluginManifestReject.duplicateCapability,
      );
      final wrongKind = hutatsuPluginValidateReaderManifest(
        manifest(kind: HutatsuPluginKind.player),
      );
      expect(
        wrongKind.foundationReject,
        HutatsuPluginManifestReject.capabilityKindMismatch,
      );
    });

    test('gate fondasi: sensitif reader butuh persetujuan+binding',
        () {
      final plugin = manifest();
      HutatsuPluginGateResult install(
        Set<HutatsuPluginCapability> approved, {
        bool withBinding = true,
      }) {
        return hutatsuPluginGate(
          context(approved: approved),
          HutatsuPluginGateRequest(
            manifest: plugin,
            action: HutatsuPluginGateAction.install,
            artifactBytes: fixtureBytes,
            consentBinding: withBinding
                ? HutatsuPluginConsentBinding.fromManifest(plugin)
                : null,
          ),
        );
      }

      expect(install(allReaderCapabilities).isAllowed, isTrue);
      expect(
        install(const {}).decision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      expect(
        install(allReaderCapabilities, withBinding: false).decision,
        HutatsuPluginGateDecision.consentBindingMissing,
      );
    });
  });

  group('request reader: hanya teks yang disetujui', () {
    test('tiga operasi sah terparse, speechRate int jadi double', () {
      final tts = hutatsuPluginParseReaderRequest(
        jsonEncode(requestJson(extra: {'speechRate': 1})),
      );
      expect(tts.isOk, isTrue, reason: '${tts.reject}');
      expect(tts.request!.speechRate, 1.0);
      expect(tts.request!.textApproved, isTrue);

      final dictionary = hutatsuPluginParseReaderRequest(
        jsonEncode(requestJson(
          operation: 'dictionary',
          text: 'fajar',
          sourceKind: 'page',
        )),
      );
      expect(dictionary.isOk, isTrue, reason: '${dictionary.reject}');
      expect(
        dictionary.request!.sourceKind,
        HutatsuPluginReaderSourceKind.page,
      );

      final reading = hutatsuPluginParseReaderRequest(
        jsonEncode(requestJson(
          operation: 'readingMode',
          text: 'Paragraf satu.\n\nParagraf dua 👨‍👩‍👧.',
          locale: 'zh-Hant-TW',
        )),
      );
      expect(reading.isOk, isTrue, reason: '${reading.reject}');
    });

    test('teks belum disetujui ditolak sebelum isi diperiksa', () {
      for (final approved in <Object?>[false, 'true', 1, null]) {
        final result = hutatsuPluginReaderRequestFromMap(
          requestJson(text: '', textApproved: approved),
        );
        expect(
          result.reject,
          HutatsuPluginReaderRequestReject.textNotApproved,
          reason: '$approved',
        );
      }
      expect(
        hutatsuPluginReaderRequestFromMap(
          requestJson(remove: const ['textApproved']),
        ).reject,
        HutatsuPluginReaderRequestReject.missingField,
      );
      expect(
        hutatsuPluginReaderValidateRequest(
          requestFor(
            HutatsuPluginReaderOperation.tts,
            textApproved: false,
          ),
        ),
        HutatsuPluginReaderRequestReject.textNotApproved,
      );
    });

    test('riwayat/profil/kredensial/field tak dikenal ditolak', () {
      HutatsuPluginReaderRequestReject? rejectOf(
        Map<String, dynamic> map,
      ) =>
          hutatsuPluginReaderRequestFromMap(map).reject;

      for (final field in const [
        'readingHistory',
        'history',
        'userProfile',
        'userId',
        'accountEmail',
        'library',
        'bookmarks',
        'readingProgress',
        'deviceId',
      ]) {
        expect(
          rejectOf(requestJson(extra: {field: 'x'})),
          HutatsuPluginReaderRequestReject.forbiddenDataField,
          reason: field,
        );
      }
      expect(
        rejectOf(requestJson(extra: {
          'meta': {'history': <Object?>[]},
        })),
        HutatsuPluginReaderRequestReject.forbiddenDataField,
      );
      for (final field in const ['token', 'myOtpCode', 'apiKey']) {
        expect(
          rejectOf(requestJson(extra: {field: 'x'})),
          HutatsuPluginReaderRequestReject.credentialField,
          reason: field,
        );
      }
      expect(
        rejectOf(requestJson(extra: {'chapterId': 'bab-1'})),
        HutatsuPluginReaderRequestReject.unknownField,
      );
      expect(
        rejectOf(requestJson(extra: {'chapterTitle': 'Bab 1'})),
        HutatsuPluginReaderRequestReject.unknownField,
      );
    });

    test('duplikat kunci, terlalu besar, bukan objek ditolak', () {
      expect(
        hutatsuPluginParseReaderRequest(
          '{"schemaVersion":1,"\\u0073chemaVersion":1}',
        ).reject,
        HutatsuPluginReaderRequestReject.duplicateKey,
      );
      expect(
        hutatsuPluginParseReaderRequest(
          'x' * (hutatsuPluginReaderRequestMaxBytes + 1),
        ).reject,
        HutatsuPluginReaderRequestReject.tooLarge,
      );
      expect(
        hutatsuPluginParseReaderRequest('[1,2]').reject,
        HutatsuPluginReaderRequestReject.notJsonObject,
      );
      expect(
        hutatsuPluginParseReaderRequest('{rusak').reject,
        HutatsuPluginReaderRequestReject.notJsonObject,
      );
    });

    test('skema/operasi/locale/asal/speechRate ketat', () {
      HutatsuPluginReaderRequestReject? rejectOf(
        Map<String, dynamic> map,
      ) =>
          hutatsuPluginReaderRequestFromMap(map).reject;

      expect(
        rejectOf(requestJson(extra: {'schemaVersion': 2})),
        HutatsuPluginReaderRequestReject.badSchemaVersion,
      );
      expect(
        rejectOf(requestJson(operation: 'translate')),
        HutatsuPluginReaderRequestReject.badOperation,
      );
      for (final locale in const [
        'ID',
        'id_ID',
        'id-ID-x-private',
        'en-US-u-ca-buddhist',
        'i-klingon',
        'id-',
        '',
      ]) {
        expect(
          rejectOf(requestJson(locale: locale)),
          HutatsuPluginReaderRequestReject.badLocale,
          reason: locale,
        );
      }
      for (final locale in const ['id', 'id-ID', 'ja', 'es-419']) {
        expect(
          hutatsuPluginReaderRequestFromMap(
            requestJson(locale: locale),
          ).isOk,
          isTrue,
          reason: locale,
        );
      }
      expect(
        rejectOf(requestJson(sourceKind: 'library')),
        HutatsuPluginReaderRequestReject.badSourceKind,
      );
      expect(
        rejectOf(requestJson(
          operation: 'dictionary',
          text: 'fajar',
          extra: {'speechRate': 1.0},
        )),
        HutatsuPluginReaderRequestReject.fieldNotForOperation,
      );
      for (final rate in <Object?>[0.4, 2.1, 'cepat', true]) {
        expect(
          rejectOf(requestJson(extra: {'speechRate': rate})),
          HutatsuPluginReaderRequestReject.badSpeechRate,
          reason: '$rate',
        );
      }
      expect(
        hutatsuPluginReaderValidateRequest(
          requestFor(
            HutatsuPluginReaderOperation.tts,
            speechRate: double.nan,
          ),
        ),
        HutatsuPluginReaderRequestReject.badSpeechRate,
      );
    });

    test('batas teks per operasi + bidi/surrogate ditolak', () {
      HutatsuPluginReaderRequestReject? rejectOf(
        Map<String, dynamic> map,
      ) =>
          hutatsuPluginReaderRequestFromMap(map).reject;

      expect(
        rejectOf(requestJson(
          operation: 'dictionary',
          text: 'a' * 129,
        )),
        HutatsuPluginReaderRequestReject.badText,
      );
      expect(
        rejectOf(requestJson(text: 'a' * 4001)),
        HutatsuPluginReaderRequestReject.badText,
      );
      expect(
        rejectOf(requestJson(
          operation: 'readingMode',
          text: 'a' * 20001,
        )),
        HutatsuPluginReaderRequestReject.badText,
      );
      expect(
        rejectOf(requestJson(
          operation: 'dictionary',
          text: 'dua\nbaris',
        )),
        HutatsuPluginReaderRequestReject.badText,
      );
      expect(
        rejectOf(requestJson(
          operation: 'dictionary',
          text: ' fajar ',
        )),
        HutatsuPluginReaderRequestReject.badText,
      );
      expect(
        rejectOf(requestJson(text: 'teks\u202Etersamar')),
        HutatsuPluginReaderRequestReject.badText,
      );
      expect(
        rejectOf(requestJson(text: 'teks\u{E0041}tersembunyi')),
        HutatsuPluginReaderRequestReject.badText,
      );
      expect(
        hutatsuPluginReaderValidateRequest(
          requestFor(
            HutatsuPluginReaderOperation.tts,
            text: 'rusak\uD800',
          ),
        ),
        HutatsuPluginReaderRequestReject.badText,
      );
      expect(
        rejectOf(requestJson(text: '   ')),
        HutatsuPluginReaderRequestReject.badText,
      );
    });
  });

  group('response reader ketat per operasi', () {
    test('tiga bentuk respons sah, URL dikanonikkan', () {
      final tts = hutatsuPluginParseReaderResponse(jsonEncode({
        'schemaVersion': 1,
        'operation': 'tts',
        'segments': [
          {'text': 'Bab satu dimulai.'},
          {'text': 'Di pagi hari.'},
        ],
        'audioUrl': 'https://EXAMPLE.com:443/audio/bab1.mp3',
        'audioMimeType': 'audio/mpeg',
        'audioDurationMs': 42000,
      }));
      expect(tts.isOk, isTrue, reason: '${tts.reject}');
      expect(tts.response!.segments, hasLength(2));
      expect(
        tts.response!.audioUrl,
        'https://example.com/audio/bab1.mp3',
      );

      final dictionary = hutatsuPluginParseReaderResponse(jsonEncode({
        'schemaVersion': 1,
        'operation': 'dictionary',
        'term': 'fajar',
        'definitions': [
          {
            'definition': 'Cahaya kemerahan sebelum matahari terbit.',
            'partOfSpeech': 'noun',
            'example': 'Fajar menyingsing.',
          },
        ],
        'sourceUrl': 'https://example.com/kamus?kata=fajar',
      }));
      expect(dictionary.isOk, isTrue, reason: '${dictionary.reject}');
      expect(
        dictionary.response!.sourceUrl,
        'https://example.com/kamus?kata=fajar',
      );

      final reading = hutatsuPluginParseReaderResponse(jsonEncode({
        'schemaVersion': 1,
        'operation': 'readingMode',
        'transformedText': 'Bab satu.\n\nFajar menyingsing.',
      }));
      expect(reading.isOk, isTrue, reason: '${reading.reject}');
    });

    test('field operasi lain/tak dikenal/terlarang ditolak', () {
      HutatsuPluginReaderResponseReject? rejectOf(
        Map<String, dynamic> map,
      ) =>
          hutatsuPluginReaderResponseFromMap(map).reject;

      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': [
            {'text': 'Halo.'},
          ],
          'term': 'halo',
        }),
        HutatsuPluginReaderResponseReject.fieldNotForOperation,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'readingMode',
          'transformedText': 'Halo.',
          'sourceUrl': 'https://example.com/',
        }),
        HutatsuPluginReaderResponseReject.fieldNotForOperation,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': [
            {'text': 'Halo.', 'voiceId': 'suara-1'},
          ],
        }),
        HutatsuPluginReaderResponseReject.unknownField,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': [
            {'text': 'Halo.', 'token': 'rahasia'},
          ],
        }),
        HutatsuPluginReaderResponseReject.credentialField,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'dictionary',
          'term': 'fajar',
          'definitions': [
            {'definition': 'Cahaya pagi.', 'userProfile': 'x'},
          ],
        }),
        HutatsuPluginReaderResponseReject.forbiddenDataField,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': [
            {'text': 'Halo.'},
          ],
          'pelacak': true,
        }),
        HutatsuPluginReaderResponseReject.unknownField,
      );
    });

    test('URL audio/sumber privat/blacklist/kredensial ditolak', () {
      HutatsuPluginReaderResponseReject? ttsReject(String audioUrl) {
        return hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': [
            {'text': 'Halo.'},
          ],
          'audioUrl': audioUrl,
          'audioMimeType': 'audio/mpeg',
        }).reject;
      }

      expect(
        ttsReject('https://10.0.0.5/audio.mp3'),
        HutatsuPluginReaderResponseReject.privateHost,
      );
      expect(
        ttsReject('https://myanimeku.com/audio.mp3'),
        HutatsuPluginReaderResponseReject.blacklistedHost,
      );
      expect(
        ttsReject('https://example.com/audio.mp3?v=2'),
        HutatsuPluginReaderResponseReject.badAudioUrl,
      );
      expect(
        ttsReject('https://example.com/audio.mp3?token=rahasia'),
        HutatsuPluginReaderResponseReject.badAudioUrl,
      );
      expect(
        ttsReject('http://example.com/audio.mp3'),
        HutatsuPluginReaderResponseReject.badAudioUrl,
      );
      expect(
        ttsReject('https://user:pass@example.com/audio.mp3'),
        HutatsuPluginReaderResponseReject.badAudioUrl,
      );
      expect(
        ttsReject('https://example.com/token/rahasia.mp3'),
        HutatsuPluginReaderResponseReject.badAudioUrl,
      );

      HutatsuPluginReaderResponseReject? dictReject(String sourceUrl) {
        return hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'dictionary',
          'term': 'fajar',
          'definitions': [
            {'definition': 'Cahaya pagi.'},
          ],
          'sourceUrl': sourceUrl,
        }).reject;
      }

      expect(
        dictReject('https://192.168.1.1/kamus'),
        HutatsuPluginReaderResponseReject.privateHost,
      );
      expect(
        dictReject('https://sub.animeindo.cloud/kamus'),
        HutatsuPluginReaderResponseReject.blacklistedHost,
      );
      expect(
        dictReject('https://example.com/kamus?apiKey=rahasia'),
        HutatsuPluginReaderResponseReject.badSourceUrl,
      );
    });

    test('konsistensi audio + batas segmen/definisi ketat', () {
      HutatsuPluginReaderResponseReject? rejectOf(
        Map<String, dynamic> map,
      ) =>
          hutatsuPluginReaderResponseFromMap(map).reject;

      Map<String, dynamic> ttsMap(Map<String, dynamic> extra) => {
            'schemaVersion': 1,
            'operation': 'tts',
            'segments': [
              {'text': 'Halo.'},
            ],
            ...extra,
          };

      expect(
        rejectOf(ttsMap({'audioMimeType': 'audio/mpeg'})),
        HutatsuPluginReaderResponseReject.inconsistentAudioField,
      );
      expect(
        rejectOf(ttsMap({
          'audioUrl': 'https://example.com/a.mp3',
        })),
        HutatsuPluginReaderResponseReject.inconsistentAudioField,
      );
      expect(
        rejectOf(ttsMap({
          'audioUrl': 'https://example.com/a.mp3',
          'audioMimeType': 'audio/flac',
        })),
        HutatsuPluginReaderResponseReject.badAudioMimeType,
      );
      for (final duration in <Object?>[0, -1, 14400001, 1.5]) {
        expect(
          rejectOf(ttsMap({
            'audioUrl': 'https://example.com/a.mp3',
            'audioMimeType': 'audio/mpeg',
            'audioDurationMs': duration,
          })),
          HutatsuPluginReaderResponseReject.badAudioDuration,
          reason: '$duration',
        );
      }
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': <Object?>[],
        }),
        HutatsuPluginReaderResponseReject.badSegments,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': List.generate(
            65,
            (_) => {'text': 'Halo.'},
          ),
        }),
        HutatsuPluginReaderResponseReject.badSegments,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': List.generate(
            9,
            (_) => {'text': 'a' * 1000},
          ),
        }),
        HutatsuPluginReaderResponseReject.badSegments,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'dictionary',
          'term': 'fajar',
          'definitions': <Object?>[],
        }),
        HutatsuPluginReaderResponseReject.badDefinitions,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'dictionary',
          'term': 'fajar',
          'definitions': [
            {'definition': 'Cahaya.', 'partOfSpeech': 'kata'},
          ],
        }),
        HutatsuPluginReaderResponseReject.badDefinitions,
      );
      expect(
        rejectOf({
          'schemaVersion': 1,
          'operation': 'readingMode',
          'transformedText': 'a' * 20001,
        }),
        HutatsuPluginReaderResponseReject.badTransformedText,
      );
    });

    test('respons manual: URL non-kanonik + field asing ditolak', () {
      final nonCanonical = HutatsuPluginReaderResponse(
        schemaVersion: 1,
        operation: HutatsuPluginReaderOperation.tts,
        segments: const [HutatsuPluginReaderSegment(text: 'Halo.')],
        audioUrl: 'https://EXAMPLE.com/a.mp3',
        audioMimeType: 'audio/mpeg',
      );
      expect(
        hutatsuPluginReaderValidateResponse(nonCanonical),
        HutatsuPluginReaderResponseReject.badAudioUrl,
      );
      final foreignField = HutatsuPluginReaderResponse(
        schemaVersion: 1,
        operation: HutatsuPluginReaderOperation.readingMode,
        transformedText: 'Halo.',
        term: 'halo',
      );
      expect(
        hutatsuPluginReaderValidateResponse(foreignField),
        HutatsuPluginReaderResponseReject.fieldNotForOperation,
      );
    });

    test('respons wajib cocok operasi + istilah request', () {
      final dictionaryRequest = requestFor(
        HutatsuPluginReaderOperation.dictionary,
      );
      HutatsuPluginReaderResponse dictionaryResponse(String term) {
        return HutatsuPluginReaderResponse(
          schemaVersion: 1,
          operation: HutatsuPluginReaderOperation.dictionary,
          term: term,
          definitions: const [
            HutatsuPluginReaderDefinition(
              definition: 'Cahaya pagi.',
            ),
          ],
        );
      }

      expect(
        validateForRequest(
          dictionaryRequest,
          dictionaryResponse('fajar'),
        ).isAllowed,
        isTrue,
      );
      expect(
        validateForRequest(
          dictionaryRequest,
          dictionaryResponse('senja'),
        ).reject,
        HutatsuPluginReaderResponseReject.termMismatch,
      );
      expect(
        validateForRequest(
          requestFor(HutatsuPluginReaderOperation.tts),
          dictionaryResponse('fajar'),
        ).reject,
        HutatsuPluginReaderResponseReject.operationMismatch,
      );
      expect(
        validateForRequest(
          requestFor(
            HutatsuPluginReaderOperation.dictionary,
            textApproved: false,
          ),
          dictionaryResponse('fajar'),
        ).reject,
        HutatsuPluginReaderResponseReject.invalidRequest,
      );
    });

    test('null eksplisit field opsional + respons membengkak ditolak',
        () {
      expect(
        hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': [
            {'text': 'Halo.'},
          ],
          'audioMimeType': null,
        }).reject,
        HutatsuPluginReaderResponseReject.badAudioMimeType,
      );
      expect(
        hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'dictionary',
          'term': 'fajar',
          'definitions': [
            {'definition': 'Cahaya pagi.', 'example': null},
          ],
        }).reject,
        HutatsuPluginReaderResponseReject.badDefinitions,
      );
      final shortRequest = requestFor(
        HutatsuPluginReaderOperation.readingMode,
        text: 'Pendek.',
      );
      expect(
        validateForRequest(
          shortRequest,
          HutatsuPluginReaderResponse(
            schemaVersion: 1,
            operation: HutatsuPluginReaderOperation.readingMode,
            transformedText: 'x' * 2000,
          ),
        ).reject,
        HutatsuPluginReaderResponseReject.badTransformedText,
      );
      expect(
        validateForRequest(
          requestFor(HutatsuPluginReaderOperation.tts, text: 'Halo.'),
          HutatsuPluginReaderResponse(
            schemaVersion: 1,
            operation: HutatsuPluginReaderOperation.tts,
            segments: [
              HutatsuPluginReaderSegment(text: 'x' * 1000),
            ],
          ),
        ).reject,
        HutatsuPluginReaderResponseReject.badSegments,
      );
    });
  });

  group('gate pemanggilan reader fail-closed', () {
    test('tiga operasi boleh dengan binding + persetujuan penuh', () {
      for (final operation in HutatsuPluginReaderOperation.values) {
        final result = gate(operation: operation);
        expect(result.isAllowed, isTrue, reason: '$operation');
        expect(
          result.decision,
          HutatsuPluginReaderGateDecision.allowed,
        );
      }
    });

    test('identitas/Kids/incognito mendahului manifest rusak', () {
      final broken = manifest(
        kind: HutatsuPluginKind.player,
        capabilities: const [HutatsuPluginCapability.playbackProvide],
      );
      expect(
        gate(ctx: context(identityLoaded: false), plugin: broken)
            .decision,
        HutatsuPluginReaderGateDecision.identityNotLoaded,
      );
      expect(
        gate(ctx: context(isKids: true), plugin: broken).decision,
        HutatsuPluginReaderGateDecision.kidsProfile,
      );
      expect(
        gate(ctx: context(isIncognito: true), plugin: broken)
            .decision,
        HutatsuPluginReaderGateDecision.incognito,
      );
      expect(
        gate(
          ctx: context(isKids: true, isIncognito: true),
        ).decision,
        HutatsuPluginReaderGateDecision.kidsProfile,
      );
    });

    test('manifest rusak/versi lama/URL berbahaya ditahan', () {
      final noCapability = gate(
        plugin: manifest(capabilities: const [
          HutatsuPluginCapability.chapterProvide,
        ]),
      );
      expect(
        noCapability.decision,
        HutatsuPluginReaderGateDecision.manifestInvalid,
      );
      expect(
        noCapability.readerManifestReject,
        HutatsuPluginReaderManifestReject.noReaderCapability,
      );
      expect(
        gate(ctx: context(currentAppVersion: '2.2.0')).decision,
        HutatsuPluginReaderGateDecision.appVersionTooOld,
      );
      expect(
        gate(ctx: context(currentAppVersion: 'bukan-semver'))
            .decision,
        HutatsuPluginReaderGateDecision.manifestInvalid,
      );
      expect(
        gate(
          plugin: manifest(
            entryUrl: 'http://plugins.example.com/entry.json',
          ),
        ).decision,
        HutatsuPluginReaderGateDecision.nonHttpsUrl,
      );
      expect(
        gate(
          plugin: manifest(
            artifactUrl: 'https://127.0.0.1/reader.zip',
          ),
        ).decision,
        HutatsuPluginReaderGateDecision.privateHost,
      );
      expect(
        gate(
          plugin: manifest(
            homepageUrl: 'https://animeindo.cloud/reader',
          ),
        ).decision,
        HutatsuPluginReaderGateDecision.blacklistedHost,
      );
      expect(
        gate(
          plugin: manifest(
            entryUrl: 'https://PLUGINS.example.com/entry.json',
          ),
        ).decision,
        HutatsuPluginReaderGateDecision.nonCanonicalUrl,
      );
      final badSha = gate(plugin: manifest(sha256Value: 'bukan-hash'));
      expect(
        badSha.decision,
        HutatsuPluginReaderGateDecision.manifestInvalid,
      );
      expect(
        badSha.manifestReject,
        HutatsuPluginManifestReject.badSha256,
      );
    });

    test('NSFW butuh toggle 18+', () {
      final nsfwPlugin = manifest(nsfw: true);
      expect(
        gate(plugin: nsfwPlugin).decision,
        HutatsuPluginReaderGateDecision.nsfwNeedsAdultToggle,
      );
      expect(
        gate(
          ctx: context(adultToggle18: true),
          plugin: nsfwPlugin,
        ).isAllowed,
        isTrue,
      );
    });

    test('kemampuan tidak dinyatakan + binding wajib cocok', () {
      final ttsOnly = manifest(capabilities: const [
        HutatsuPluginCapability.ttsProvide,
      ]);
      expect(
        gate(
          plugin: ttsOnly,
          operation: HutatsuPluginReaderOperation.dictionary,
        ).decision,
        HutatsuPluginReaderGateDecision.capabilityNotDeclared,
      );
      expect(
        gate(useBinding: false).decision,
        HutatsuPluginReaderGateDecision.consentBindingMissing,
      );
      // Binding manifest lain (nama/versi/kemampuan beda)
      // tidak bisa dipakai ulang.
      for (final other in [
        manifest(name: 'Reader Lain'),
        manifest(version: '2.0.0'),
        manifest(capabilities: const [
          HutatsuPluginCapability.ttsProvide,
        ]),
      ]) {
        expect(
          gate(
            binding: HutatsuPluginConsentBinding.fromManifest(other),
          ).decision,
          HutatsuPluginReaderGateDecision.consentBindingMismatch,
        );
      }
    });

    test('kemampuan sensitif wajib disetujui satu per satu', () {
      final partial = gate(
        ctx: context(approved: const {
          HutatsuPluginCapability.ttsProvide,
        }),
      );
      expect(
        partial.decision,
        HutatsuPluginReaderGateDecision
            .sensitiveCapabilityNotApproved,
      );
      expect(partial.missingCapabilities, {
        HutatsuPluginCapability.dictionaryProvide,
        HutatsuPluginCapability.readingModeProvide,
      });
      // networkFetch yang dinyatakan ikut wajib disetujui,
      // walau operasi ini sendiri sudah disetujui.
      final networkPlugin = manifest(capabilities: const [
        HutatsuPluginCapability.ttsProvide,
        HutatsuPluginCapability.networkFetch,
      ]);
      final networkGate = gate(plugin: networkPlugin);
      expect(
        networkGate.decision,
        HutatsuPluginReaderGateDecision
            .sensitiveCapabilityNotApproved,
      );
      expect(networkGate.missingCapabilities, {
        HutatsuPluginCapability.networkFetch,
      });
      expect(
        gate(
          ctx: context(approved: const {
            HutatsuPluginCapability.ttsProvide,
            HutatsuPluginCapability.networkFetch,
          }),
          plugin: networkPlugin,
        ).isAllowed,
        isTrue,
      );
      // ownStorage bisa menyimpan teks yang disetujui:
      // ikut wajib persetujuan eksplisit di gate reader.
      final storagePlugin = manifest(capabilities: const [
        HutatsuPluginCapability.ttsProvide,
        HutatsuPluginCapability.ownStorage,
      ]);
      final storageGate = gate(
        ctx: context(approved: const {
          HutatsuPluginCapability.ttsProvide,
        }),
        plugin: storagePlugin,
      );
      expect(
        storageGate.decision,
        HutatsuPluginReaderGateDecision
            .sensitiveCapabilityNotApproved,
      );
      expect(storageGate.missingCapabilities, {
        HutatsuPluginCapability.ownStorage,
      });
      expect(
        gate(
          ctx: context(approved: const {
            HutatsuPluginCapability.ttsProvide,
            HutatsuPluginCapability.ownStorage,
          }),
          plugin: storagePlugin,
        ).isAllowed,
        isTrue,
      );
    });

    test('request tidak sah/operasi beda ditahan di gate', () {
      final unapproved = gate(
        request: requestFor(
          HutatsuPluginReaderOperation.tts,
          textApproved: false,
        ),
      );
      expect(
        unapproved.decision,
        HutatsuPluginReaderGateDecision.requestInvalid,
      );
      expect(
        unapproved.requestReject,
        HutatsuPluginReaderRequestReject.textNotApproved,
      );
      final mismatch = gate(
        operation: HutatsuPluginReaderOperation.tts,
        request: requestFor(HutatsuPluginReaderOperation.dictionary),
      );
      expect(
        mismatch.decision,
        HutatsuPluginReaderGateDecision.requestInvalid,
      );
      expect(
        mismatch.requestReject,
        HutatsuPluginReaderRequestReject.badOperation,
      );
      final badLocale = gate(
        request: requestFor(
          HutatsuPluginReaderOperation.tts,
          locale: 'id_ID',
        ),
      );
      expect(
        badLocale.requestReject,
        HutatsuPluginReaderRequestReject.badLocale,
      );
    });

    test('semua pesan keputusan/reject terisi Bahasa Indonesia', () {
      for (final decision in HutatsuPluginReaderGateDecision.values) {
        expect(
          hutatsuPluginReaderGateMessage(decision),
          isNotEmpty,
          reason: '$decision',
        );
      }
      for (final reject in HutatsuPluginReaderRequestReject.values) {
        expect(
          hutatsuPluginReaderRequestRejectMessage(reject),
          isNotEmpty,
          reason: '$reject',
        );
      }
      for (final reject in HutatsuPluginReaderResponseReject.values) {
        expect(
          hutatsuPluginReaderResponseRejectMessage(reject),
          isNotEmpty,
          reason: '$reject',
        );
      }
      expect(
        hutatsuPluginReaderManifestRejectMessage(
          hutatsuPluginParseReaderManifest(
            jsonEncode(manifestJson(
              kind: 'player',
              capabilities: const ['playbackProvide'],
            )),
          ),
        ),
        contains('bukan plugin reader'),
      );
    });
  });

  group('regresi verdict FAIL 08:46 JST', () {
    HutatsuPluginManifest networkPlugin({
      String? homepageUrl,
    }) {
      return manifest(
        capabilities: const [
          HutatsuPluginCapability.ttsProvide,
          HutatsuPluginCapability.dictionaryProvide,
          HutatsuPluginCapability.networkFetch,
        ],
        homepageUrl: homepageUrl,
      );
    }

    HutatsuPluginGateContext networkContext() {
      return context(approved: const {
        HutatsuPluginCapability.ttsProvide,
        HutatsuPluginCapability.dictionaryProvide,
        HutatsuPluginCapability.networkFetch,
      });
    }

    HutatsuPluginReaderResponse ttsAudio(
      String audioUrl, {
      int? durationMs = 3000,
    }) {
      return HutatsuPluginReaderResponse(
        schemaVersion: 1,
        operation: HutatsuPluginReaderOperation.tts,
        segments: const [
          HutatsuPluginReaderSegment(
            text: 'Bab satu dimulai di pagi hari.',
          ),
        ],
        audioUrl: audioUrl,
        audioMimeType: 'audio/mpeg',
        audioDurationMs: durationMs,
      );
    }

    test('H1: host audio terikat entry/artifact + networkFetch',
        () {
      final plugin = networkPlugin();
      final request = requestFor(HutatsuPluginReaderOperation.tts);
      for (final url in const [
        'https://plugins.example.com/audio/bab1.mp3',
        'https://cdn.example.com/audio/bab1.mp3',
      ]) {
        expect(
          validateForRequest(
            request,
            ttsAudio(url),
            plugin: plugin,
            ctx: networkContext(),
          ).isAllowed,
          isTrue,
          reason: url,
        );
      }
      // Host lain sah secara sintaksis, tetapi egress
      // ditolak: parse/validasi sintaksis bukan izin.
      final foreign = ttsAudio('https://example.com/audio.mp3');
      expect(hutatsuPluginReaderValidateResponse(foreign), isNull);
      expect(
        validateForRequest(
          request,
          foreign,
          plugin: plugin,
          ctx: networkContext(),
        ).reject,
        HutatsuPluginReaderResponseReject.egressHostNotApproved,
      );
      // Subdomain host yang disetujui pun bukan host persis.
      expect(
        validateForRequest(
          request,
          ttsAudio('https://sub.plugins.example.com/audio.mp3'),
          plugin: plugin,
          ctx: networkContext(),
        ).reject,
        HutatsuPluginReaderResponseReject.egressHostNotApproved,
      );
      // Tanpa networkFetch dinyatakan, URL di host entry
      // sendiri tetap ditolak; teks tanpa URL tetap boleh.
      expect(
        validateForRequest(
          request,
          ttsAudio('https://plugins.example.com/audio.mp3'),
        ).reject,
        HutatsuPluginReaderResponseReject.networkFetchNotApproved,
      );
      // networkFetch dinyatakan tetapi belum disetujui:
      // gate ulang yang menahan, dengan rincian gate.
      final unapproved = validateForRequest(
        request,
        ttsAudio('https://plugins.example.com/audio.mp3'),
        plugin: plugin,
      );
      expect(
        unapproved.reject,
        HutatsuPluginReaderResponseReject.gateNotAllowed,
      );
      expect(
        unapproved.gateResult!.decision,
        HutatsuPluginReaderGateDecision
            .sensitiveCapabilityNotApproved,
      );
      expect(unapproved.gateResult!.missingCapabilities, {
        HutatsuPluginCapability.networkFetch,
      });
    });

    test('H1: sourceUrl kamus terikat host yang sama', () {
      final plugin = networkPlugin(
        homepageUrl: 'https://home.example.com/reader',
      );
      final request =
          requestFor(HutatsuPluginReaderOperation.dictionary);
      HutatsuPluginReaderResponse dictionary(String? sourceUrl) {
        return HutatsuPluginReaderResponse(
          schemaVersion: 1,
          operation: HutatsuPluginReaderOperation.dictionary,
          term: 'fajar',
          definitions: const [
            HutatsuPluginReaderDefinition(
              definition: 'Cahaya kemerahan sebelum matahari terbit.',
            ),
          ],
          sourceUrl: sourceUrl,
        );
      }

      expect(
        validateForRequest(
          request,
          dictionary('https://cdn.example.com/kamus?kata=fajar'),
          plugin: plugin,
          ctx: networkContext(),
        ).isAllowed,
        isTrue,
      );
      for (final url in const [
        'https://example.com/kamus?kata=fajar',
        // Homepage hanya tautan tampil, bukan tujuan
        // egress yang disetujui.
        'https://home.example.com/kamus?kata=fajar',
      ]) {
        expect(
          validateForRequest(
            request,
            dictionary(url),
            plugin: plugin,
            ctx: networkContext(),
          ).reject,
          HutatsuPluginReaderResponseReject.egressHostNotApproved,
          reason: url,
        );
      }
      expect(
        validateForRequest(
          request,
          dictionary('https://plugins.example.com/kamus'),
        ).reject,
        HutatsuPluginReaderResponseReject.networkFetchNotApproved,
      );
      // Tanpa URL, kamus tanpa networkFetch tetap boleh.
      expect(
        validateForRequest(request, dictionary(null)).isAllowed,
        isTrue,
      );
    });

    test('H1: panjang URL/path/query + port dibatasi ketat', () {
      expect(hutatsuPluginReaderMaxUrlLength, lessThan(4096));
      expect(hutatsuPluginReaderMaxUrlPathLength, lessThan(4096));
      expect(hutatsuPluginReaderMaxUrlQueryLength, lessThan(4096));
      HutatsuPluginReaderResponseReject? audioReject(String url) {
        return hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': [
            {'text': 'Halo.'},
          ],
          'audioUrl': url,
          'audioMimeType': 'audio/mpeg',
        }).reject;
      }

      expect(
        audioReject(
          'https://plugins.example.com/${'a' * 260}.mp3',
        ),
        HutatsuPluginReaderResponseReject.badAudioUrl,
      );
      expect(
        audioReject('https://plugins.example.com:8443/a.mp3'),
        HutatsuPluginReaderResponseReject.badAudioUrl,
      );
      HutatsuPluginReaderResponseReject? sourceReject(String url) {
        return hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'dictionary',
          'term': 'fajar',
          'definitions': [
            {'definition': 'Cahaya pagi.'},
          ],
          'sourceUrl': url,
        }).reject;
      }

      expect(
        sourceReject('https://example.com/k?q=${'a' * 127}'),
        HutatsuPluginReaderResponseReject.badSourceUrl,
      );
      expect(
        sourceReject('https://example.com:8443/kamus'),
        HutatsuPluginReaderResponseReject.badSourceUrl,
      );
      // Total > 512 walau path/query masing-masing di
      // bawah cap-nya.
      expect(
        sourceReject(
          'https://${'a' * 60}.${'b' * 60}.example.com'
          '/${'c' * 249}?q=${'d' * 120}',
        ),
        HutatsuPluginReaderResponseReject.badSourceUrl,
      );
      // Query tepat di batas tetap sah secara sintaksis.
      expect(
        sourceReject('https://example.com/k?q=${'a' * 126}'),
        isNull,
      );
    });

    test('M1: format-control tak terlihat ditolak, yang sah lolos',
        () {
      const badRunes = [
        0x200e, // LRM
        0x200f, // RLM
        0x180e, // Mongolian vowel separator
        0x2800, // braille blank
        0xe0100, // VS-supplement awal
        0xe01ef, // VS-supplement akhir
        0xfe00, // VS1
        0xfe0d, // VS14
        0x0600, 0x06dd, 0x070f, 0x0890, 0x08e2, // format Arab/Syriac
        0x180b, 0x180f, // Mongolian FVS
        0x110bd, 0x13430, 0x1bca0, 0x1d173, // format lain
        0x17b4, 0xfffc, 0xfdd0, 0x1fffe, 0x2065,
      ];
      for (final rune in badRunes) {
        final text = 'teks${String.fromCharCode(rune)}tersamar';
        expect(
          hutatsuPluginReaderValidateRequest(
            requestFor(HutatsuPluginReaderOperation.tts, text: text),
          ),
          HutatsuPluginReaderRequestReject.badText,
          reason: 'U+${rune.toRadixString(16)}',
        );
      }
      // Respons juga: mode baca, segmen, definisi.
      expect(
        hutatsuPluginReaderValidateResponse(
          HutatsuPluginReaderResponse(
            schemaVersion: 1,
            operation: HutatsuPluginReaderOperation.readingMode,
            transformedText: 'teks\u200Etersamar',
          ),
        ),
        HutatsuPluginReaderResponseReject.badTransformedText,
      );
      expect(
        hutatsuPluginReaderValidateResponse(
          HutatsuPluginReaderResponse(
            schemaVersion: 1,
            operation: HutatsuPluginReaderOperation.tts,
            segments: const [
              HutatsuPluginReaderSegment(text: 'Halo\u{E0100}.'),
            ],
          ),
        ),
        HutatsuPluginReaderResponseReject.badSegments,
      );
      expect(
        hutatsuPluginReaderValidateResponse(
          HutatsuPluginReaderResponse(
            schemaVersion: 1,
            operation: HutatsuPluginReaderOperation.dictionary,
            term: 'fajar',
            definitions: const [
              HutatsuPluginReaderDefinition(
                definition: 'Cahaya\u2800pagi.',
              ),
            ],
          ),
        ),
        HutatsuPluginReaderResponseReject.badDefinitions,
      );
      // ZWJ/ZWNJ/ZWSP/VS-emoji/soft-hyphen tetap sah.
      for (final text in const [
        'Keluarga 👨‍👩‍👧 membaca.',
        'kata\u200Ckata dan kata\u200Bkata.',
        'Hati ❤️ dan teks\uFE0E biasa.',
        'kata\u00ADkata terpenggal.',
      ]) {
        expect(
          hutatsuPluginReaderValidateRequest(
            requestFor(HutatsuPluginReaderOperation.tts, text: text),
          ),
          isNull,
          reason: text,
        );
      }
    });

    test('M2: chapter/page/subtitle wajib persetujuan eksplisit',
        () {
      for (final capability in const [
        HutatsuPluginCapability.chapterProvide,
        HutatsuPluginCapability.pageProvide,
        HutatsuPluginCapability.subtitleProvide,
      ]) {
        final plugin = manifest(capabilities: [
          HutatsuPluginCapability.ttsProvide,
          capability,
        ]);
        final denied = gate(
          ctx: context(approved: const {
            HutatsuPluginCapability.ttsProvide,
          }),
          plugin: plugin,
        );
        expect(
          denied.decision,
          HutatsuPluginReaderGateDecision
              .sensitiveCapabilityNotApproved,
          reason: '$capability',
        );
        expect(denied.missingCapabilities, {capability});
        expect(
          gate(
            ctx: context(approved: {
              HutatsuPluginCapability.ttsProvide,
              capability,
            }),
            plugin: plugin,
          ).isAllowed,
          isTrue,
          reason: '$capability',
        );
      }
      final allThree = manifest(capabilities: const [
        HutatsuPluginCapability.ttsProvide,
        HutatsuPluginCapability.chapterProvide,
        HutatsuPluginCapability.pageProvide,
        HutatsuPluginCapability.subtitleProvide,
      ]);
      expect(
        gate(
          ctx: context(approved: const {
            HutatsuPluginCapability.ttsProvide,
          }),
          plugin: allThree,
        ).missingCapabilities,
        {
          HutatsuPluginCapability.chapterProvide,
          HutatsuPluginCapability.pageProvide,
          HutatsuPluginCapability.subtitleProvide,
        },
      );
    });

    test('M3: FromMap siklik/dalam/raksasa tidak crash', () {
      final cyclicRequest = requestJson();
      cyclicRequest['self'] = cyclicRequest;
      expect(
        hutatsuPluginReaderRequestFromMap(cyclicRequest).reject,
        HutatsuPluginReaderRequestReject.cyclicOrTooDeep,
      );
      final cyclicSegments = <Object?>[];
      cyclicSegments.add(cyclicSegments);
      expect(
        hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': cyclicSegments,
        }).reject,
        HutatsuPluginReaderResponseReject.cyclicOrTooDeep,
      );
      Map<String, dynamic> deep(int levels) {
        var current = <String, dynamic>{'daun': true};
        for (var i = 0; i < levels; i++) {
          current = <String, dynamic>{'meta': current};
        }
        return current;
      }

      expect(
        hutatsuPluginReaderRequestFromMap(
          requestJson(extra: {'meta': deep(100)}),
        ).reject,
        HutatsuPluginReaderRequestReject.cyclicOrTooDeep,
      );
      // JSON mentah bersarang sangat dalam juga ditolak
      // tanpa crash (scanner fondasi membatasi kedalaman).
      expect(
        hutatsuPluginParseReaderResponse(
          '{"schemaVersion":1,"operation":"tts","segments":'
          '${'[' * 5000}',
        ).reject,
        HutatsuPluginReaderResponseReject.notJsonObject,
      );
      // Sub-struktur dipakai bersama (DAG) bukan siklus.
      final shared = <String, dynamic>{
        'definition': 'Cahaya pagi.',
      };
      expect(
        hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'dictionary',
          'term': 'fajar',
          'definitions': [shared, shared],
        }).isOk,
        isTrue,
      );
      // Jumlah segmen/definisi dicek dari panjang list
      // sebelum list hasil dibangun; list raksasa
      // berhenti di cap node pemindaian.
      expect(
        hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': List.generate(
            500,
            (_) => {'text': 'Halo.'},
          ),
        }).reject,
        HutatsuPluginReaderResponseReject.badSegments,
      );
      expect(
        hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'dictionary',
          'term': 'fajar',
          'definitions': List.generate(
            500,
            (_) => {'definition': 'Cahaya pagi.'},
          ),
        }).reject,
        HutatsuPluginReaderResponseReject.badDefinitions,
      );
      expect(
        hutatsuPluginReaderResponseFromMap({
          'schemaVersion': 1,
          'operation': 'tts',
          'segments': List.generate(
            100000,
            (_) => {'text': 'Halo.'},
          ),
        }).reject,
        HutatsuPluginReaderResponseReject.cyclicOrTooDeep,
      );
    });

    test('LOW: kamus tidak membengkak relatif istilah', () {
      final request =
          requestFor(HutatsuPluginReaderOperation.dictionary);
      HutatsuPluginReaderResponse dictionary(int count, int length) {
        return HutatsuPluginReaderResponse(
          schemaVersion: 1,
          operation: HutatsuPluginReaderOperation.dictionary,
          term: 'fajar',
          definitions: List.generate(
            count,
            (_) => HutatsuPluginReaderDefinition(
              definition: 'a' * length,
            ),
          ),
        );
      }

      // 8 definisi maksimum absolut untuk istilah 5
      // karakter adalah bengkak, ditolak per-request.
      expect(
        hutatsuPluginReaderValidateResponse(dictionary(8, 1000)),
        isNull,
      );
      expect(
        validateForRequest(request, dictionary(8, 1000)).reject,
        HutatsuPluginReaderResponseReject.badDefinitions,
      );
      // Beberapa arti wajar tetap lolos.
      expect(
        validateForRequest(request, dictionary(4, 300)).isAllowed,
        isTrue,
      );
    });

    test('LOW: durasi audio terikat absolut + relatif segmen',
        () {
      expect(
        hutatsuPluginReaderMaxAudioDurationMs,
        20 * 60 * 1000,
      );
      expect(hutatsuPluginReaderMaxAudioBytes, 32 * 1024 * 1024);
      final plugin = networkPlugin();
      final request = requestFor(HutatsuPluginReaderOperation.tts);
      // 2 menit audio untuk segmen 31 karakter tidak wajar.
      expect(
        validateForRequest(
          request,
          ttsAudio(
            'https://plugins.example.com/audio.mp3',
            durationMs: 120000,
          ),
          plugin: plugin,
          ctx: networkContext(),
        ).reject,
        HutatsuPluginReaderResponseReject.badAudioDuration,
      );
      expect(
        validateForRequest(
          request,
          ttsAudio(
            'https://plugins.example.com/audio.mp3',
            durationMs: 30000,
          ),
          plugin: plugin,
          ctx: networkContext(),
        ).isAllowed,
        isTrue,
      );
      // Di atas cap absolut ditolak sejak sintaksis.
      expect(
        hutatsuPluginReaderValidateResponse(
          ttsAudio(
            'https://plugins.example.com/audio.mp3',
            durationMs: hutatsuPluginReaderMaxAudioDurationMs + 1,
          ),
        ),
        HutatsuPluginReaderResponseReject.badAudioDuration,
      );
    });

    test('LOW: konteks di-gate ulang sebelum respons tampil', () {
      final request = requestFor(HutatsuPluginReaderOperation.tts);
      final response = HutatsuPluginReaderResponse(
        schemaVersion: 1,
        operation: HutatsuPluginReaderOperation.tts,
        segments: const [
          HutatsuPluginReaderSegment(text: 'Bab satu dimulai.'),
        ],
      );
      expect(validateForRequest(request, response).isAllowed, isTrue);
      final kids = validateForRequest(
        request,
        response,
        ctx: context(isKids: true),
      );
      expect(
        kids.reject,
        HutatsuPluginReaderResponseReject.gateNotAllowed,
      );
      expect(
        kids.gateResult!.decision,
        HutatsuPluginReaderGateDecision.kidsProfile,
      );
      expect(
        validateForRequest(
          request,
          response,
          ctx: context(isIncognito: true),
        ).gateResult!.decision,
        HutatsuPluginReaderGateDecision.incognito,
      );
      // Persetujuan dicabut / binding hilang sesudah
      // request dikirim: respons ditahan.
      expect(
        validateForRequest(
          request,
          response,
          ctx: context(approved: const {}),
        ).gateResult!.decision,
        HutatsuPluginReaderGateDecision
            .sensitiveCapabilityNotApproved,
      );
      expect(
        validateForRequest(request, response, useBinding: false)
            .gateResult!
            .decision,
        HutatsuPluginReaderGateDecision.consentBindingMissing,
      );
    });
  });
}
