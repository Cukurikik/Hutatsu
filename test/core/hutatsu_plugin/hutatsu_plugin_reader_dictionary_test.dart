import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

List<int> artifact() => utf8.encode('artefak-kamus-1.0.0');

Map<String, dynamic> dictionaryMap({
  Map<String, dynamic> overrides = const {},
}) {
  return {
    'sourceLocale': 'id-ID',
    'targetLocale': 'en-US',
    'mode': 'offline',
    'maxDefinitionsPerLookup': 4,
    'entries': [
      {
        'term': 'fajar',
        'definitions': [
          {
            'definition': 'dawn; first light of day',
            'partOfSpeech': 'noun',
            'example': 'Fajar menyingsing di ufuk timur.',
          },
          {'definition': 'daybreak'},
        ],
      },
      {
        'term': 'matahari terbit',
        'definitions': [
          {'definition': 'sunrise', 'partOfSpeech': 'noun'},
        ],
      },
      {
        'term': 'café',
        'definitions': [
          {'definition': 'coffee shop', 'partOfSpeech': 'noun'},
        ],
      },
    ],
    ...overrides,
  };
}

List<int> entry({
  String id = 'contoh.kamus',
  String version = '1.0.0',
  String kind = 'reader',
  String runtime = 'declarative',
  List<String> hooks = const ['dictionaryProvide'],
  Map<String, dynamic>? dictionary,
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
      'dictionary': dictionary ?? dictionaryMap(),
      ...extra,
    }),
  );
}

HutatsuPluginManifest manifest({
  HutatsuPluginKind kind = HutatsuPluginKind.reader,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.dictionaryProvide,
  ],
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.kamus',
    name: 'Contoh Kamus',
    version: '1.0.0',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/kamus/entry.json',
    artifactUrl: 'https://cdn.example.com/kamus.zip',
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
    HutatsuPluginCapability.dictionaryProvide,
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

HutatsuReaderDictionaryPrepareResult prepare({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? manifestOverride,
  HutatsuReaderDictionaryPhase phase =
      HutatsuReaderDictionaryPhase.install,
  List<int>? entryBytes,
  String? entrySha256,
  bool omitBinding = false,
  bool enabledForProfile = false,
}) {
  final m = manifestOverride ?? manifest();
  final e = entryBytes ?? entry();
  return hutatsuPluginPrepareReaderDictionary(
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

HutatsuReaderDictionaryLexicon lexicon({
  HutatsuReaderDictionaryMode mode =
      HutatsuReaderDictionaryMode.offline,
  int maxDefinitionsPerLookup = 4,
  List<HutatsuReaderDictionaryEntry>? entries,
}) {
  return HutatsuReaderDictionaryLexicon(
    sourceLocale: 'id-ID',
    targetLocale: 'en-US',
    mode: mode,
    maxDefinitionsPerLookup: maxDefinitionsPerLookup,
    entries: entries ??
        [
          HutatsuReaderDictionaryEntry(
            term: 'fajar',
            definitions: const [
              HutatsuReaderDictionaryDefinition(
                definition: 'dawn',
                partOfSpeech: 'noun',
              ),
              HutatsuReaderDictionaryDefinition(
                definition: 'daybreak',
              ),
              HutatsuReaderDictionaryDefinition(
                definition: 'first light',
              ),
            ],
          ),
          HutatsuReaderDictionaryEntry(
            term: 'matahari terbit',
            definitions: const [
              HutatsuReaderDictionaryDefinition(
                definition: 'sunrise',
              ),
            ],
          ),
          HutatsuReaderDictionaryEntry(
            term: 'café',
            definitions: const [
              HutatsuReaderDictionaryDefinition(
                definition: 'coffee shop',
              ),
            ],
          ),
        ],
  );
}

HutatsuReaderDictionaryLookup lookup({
  HutatsuPluginGateContext? ctx,
  HutatsuReaderDictionaryLexicon? lexiconOverride,
  bool optedInForProfile = true,
  bool textApproved = true,
  bool isAdultContent = false,
  String locale = 'id-ID',
  String selectedText = 'fajar',
  HutatsuPluginReaderSourceKind sourceKind =
      HutatsuPluginReaderSourceKind.chapter,
  int userMaxDefinitions = 8,
  bool allowOnlineLookup = false,
}) {
  return hutatsuPluginLookupReaderDictionary(
    ctx ?? context(),
    lexiconOverride ?? lexicon(),
    optedInForProfile: optedInForProfile,
    textApproved: textApproved,
    isAdultContent: isAdultContent,
    locale: locale,
    selectedText: selectedText,
    sourceKind: sourceKind,
    userLimits: HutatsuReaderDictionaryUserLimits(
      maxDefinitionsPerLookup: userMaxDefinitions,
    ),
    allowOnlineLookup: allowOnlineLookup,
  );
}

void main() {
  group('parse entry leksikon', () {
    test('entry offline sah menghasilkan leksikon persis', () {
      final result = hutatsuPluginParseReaderDictionaryEntry(
        entry(),
        manifest(),
      );
      expect(result.isOk, isTrue);
      expect(result.lexicon!.sourceLocale, 'id-ID');
      expect(result.lexicon!.targetLocale, 'en-US');
      expect(
        result.lexicon!.mode,
        HutatsuReaderDictionaryMode.offline,
      );
      expect(result.lexicon!.entries.length, 3);
      expect(
        result.lexicon!.entries.first.definitions.first.definition,
        'dawn; first light of day',
      );
    });

    test('runtime bukan declarative ditolak', () {
      for (final runtime in ['dart', 'js', 'native', '']) {
        final result = hutatsuPluginParseReaderDictionaryEntry(
          entry(runtime: runtime),
          manifest(),
        );
        expect(
          result.reject,
          HutatsuReaderDictionaryReject.badRuntime,
          reason: runtime,
        );
      }
    });

    test('identitas entry beda manifest ditolak', () {
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(id: 'lain.kamus'),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.identityMismatch,
      );
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(version: '2.0.0'),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.identityMismatch,
      );
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(kind: 'player'),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.identityMismatch,
      );
    });

    test('hooks wajib persis dictionaryProvide', () {
      for (final hooks in [
        <String>[],
        ['ttsProvide'],
        ['dictionaryProvide', 'ttsProvide'],
        ['dictionaryProvide', 'dictionaryProvide'],
        ['networkFetch'],
      ]) {
        final result = hutatsuPluginParseReaderDictionaryEntry(
          entry(hooks: hooks),
          manifest(
            capabilities: const [
              HutatsuPluginCapability.dictionaryProvide,
              HutatsuPluginCapability.ttsProvide,
            ],
          ),
        );
        expect(
          result.reject,
          HutatsuReaderDictionaryReject.badHooks,
          reason: '$hooks',
        );
      }
    });

    test('field tak dikenal dan kredensial ditolak', () {
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(extra: {'sourceUrl': 'https://x.example.com'}),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.unknownField,
      );
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: dictionaryMap(
              overrides: {'apiKey': 'rahasia'},
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.credentialField,
      );
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: dictionaryMap(
              overrides: {
                'entries': [
                  {
                    'term': 'fajar',
                    'definitions': [
                      {
                        'definition': 'dawn',
                        'token': 'rahasia',
                      },
                    ],
                  },
                ],
              },
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.credentialField,
      );
    });

    test('kunci ganda, BOM, dan bukan objek ditolak', () {
      final duplicate = utf8.encode(
        '{"schemaVersion":1,"schemaVersion":1}',
      );
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          duplicate,
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.duplicateKey,
      );
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          [0xef, 0xbb, 0xbf, ...entry()],
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.invalidBytes,
      );
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          utf8.encode('[1,2]'),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.notJsonObject,
      );
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          List.filled(
            hutatsuReaderDictionaryEntryMaxBytes + 1,
            0x20,
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.tooLarge,
      );
    });

    test('mode dan koherensi entri ditegakkan', () {
      // Online tidak boleh membawa leksikon.
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: dictionaryMap(
              overrides: {'mode': 'online'},
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.incoherent,
      );
      // Offline wajib leksikon nyata.
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: dictionaryMap(
              overrides: {'entries': <dynamic>[]},
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.outOfRange,
      );
      // Online dengan entri kosong sah.
      final online = hutatsuPluginParseReaderDictionaryEntry(
        entry(
          dictionary: dictionaryMap(
            overrides: {
              'mode': 'online',
              'entries': <dynamic>[],
            },
          ),
        ),
        manifest(),
      );
      expect(online.isOk, isTrue);
      // Mode tak dikenal ditolak.
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: dictionaryMap(
              overrides: {'mode': 'hybrid'},
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.badLexicon,
      );
    });

    test('istilah ganda termasuk lipatan ditolak', () {
      for (final terms in [
        ['fajar', 'fajar'],
        ['Fajar', 'fajar'],
        ['café', 'cafe'],
      ]) {
        final result = hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: dictionaryMap(
              overrides: {
                'entries': [
                  for (final term in terms)
                    {
                      'term': term,
                      'definitions': [
                        {'definition': 'arti $term'},
                      ],
                    },
                ],
              },
            ),
          ),
          manifest(),
        );
        expect(
          result.reject,
          HutatsuReaderDictionaryReject.incoherent,
          reason: '$terms',
        );
      }
    });

    test('definisi tidak sah ditolak', () {
      Map<String, dynamic> withDefinitions(
        List<dynamic> definitions,
      ) {
        return dictionaryMap(
          overrides: {
            'entries': [
              {'term': 'fajar', 'definitions': definitions},
            ],
          },
        );
      }

      // Kelas kata di luar enum tertutup.
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: withDefinitions([
              {'definition': 'dawn', 'partOfSpeech': 'kata'},
            ]),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.badLexicon,
      );
      // Definisi multi-baris.
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: withDefinitions([
              {'definition': 'dawn\nsecond line'},
            ]),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.badLexicon,
      );
      // Bidi override menyamarkan tampilan.
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: withDefinitions([
              {'definition': 'dawn\u202Eevil'},
            ]),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.badLexicon,
      );
      // Definisi ganda persis dalam satu entri.
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: withDefinitions([
              {'definition': 'dawn'},
              {'definition': 'dawn'},
            ]),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.incoherent,
      );
      // Terlalu banyak definisi per entri.
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: withDefinitions([
              for (var i = 0; i < 9; i++)
                {'definition': 'arti $i'},
            ]),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.badLexicon,
      );
    });

    test('tipe persis dan rentang cap ditegakkan', () {
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: dictionaryMap(
              overrides: {'maxDefinitionsPerLookup': 4.0},
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.badLexicon,
      );
      for (final cap in [0, 9, -1]) {
        expect(
          hutatsuPluginParseReaderDictionaryEntry(
            entry(
              dictionary: dictionaryMap(
                overrides: {'maxDefinitionsPerLookup': cap},
              ),
            ),
            manifest(),
          ).reject,
          HutatsuReaderDictionaryReject.outOfRange,
          reason: '$cap',
        );
      }
      expect(
        hutatsuPluginParseReaderDictionaryEntry(
          entry(
            dictionary: dictionaryMap(
              overrides: {'sourceLocale': 'id_ID'},
            ),
          ),
          manifest(),
        ).reject,
        HutatsuReaderDictionaryReject.incoherent,
      );
    });
  });

  group('prepare dua fase', () {
    test('install offline sah menghasilkan rencana', () {
      final result = prepare();
      expect(result.isOk, isTrue);
      expect(result.plan!.pluginId, 'contoh.kamus');
      expect(result.plan!.lexicon.entries.length, 3);
    });

    test('konteks incognito/identitas fail-closed, umur via gate fondasi', () {
      expect(
        prepare(ctx: context(identityLoaded: false)).reject,
        HutatsuReaderDictionaryPrepareReject.identityNotLoaded,
      );
      expect(
        prepare(ctx: context(isKids: true)).reject,
        HutatsuReaderDictionaryPrepareReject.gateRejected,
      );
      expect(
        prepare(ctx: context(isIncognito: true)).reject,
        HutatsuReaderDictionaryPrepareReject.incognito,
      );
    });

    test('kind dan kemampuan ditegakkan', () {
      expect(
        prepare(
          manifestOverride: manifest(
            kind: HutatsuPluginKind.player,
            capabilities: const [
              HutatsuPluginCapability.dictionaryProvide,
            ],
          ),
        ).reject,
        HutatsuReaderDictionaryPrepareReject.notReaderKind,
      );
      expect(
        prepare(
          manifestOverride: manifest(
            capabilities: const [
              HutatsuPluginCapability.ttsProvide,
            ],
          ),
        ).reject,
        HutatsuReaderDictionaryPrepareReject.capabilityMissing,
      );
      for (final forbidden in [
        HutatsuPluginCapability.ownStorage,
        HutatsuPluginCapability.downloadWrite,
        HutatsuPluginCapability.notificationShow,
        HutatsuPluginCapability.chapterProvide,
        HutatsuPluginCapability.pageProvide,
        HutatsuPluginCapability.subtitleProvide,
      ]) {
        expect(
          prepare(
            manifestOverride: manifest(
              capabilities: [
                HutatsuPluginCapability.dictionaryProvide,
                forbidden,
              ],
            ),
            ctx: context(
              approved: {
                HutatsuPluginCapability.dictionaryProvide,
                forbidden,
              },
            ),
          ).reject,
          HutatsuReaderDictionaryPrepareReject.forbiddenCapability,
          reason: '$forbidden',
        );
      }
    });

    test('mode offline menolak networkFetch, online mewajibkan',
        () {
      // Klaim offline jujur: networkFetch terlarang.
      expect(
        prepare(
          manifestOverride: manifest(
            capabilities: const [
              HutatsuPluginCapability.dictionaryProvide,
              HutatsuPluginCapability.networkFetch,
            ],
          ),
          ctx: context(
            approved: const {
              HutatsuPluginCapability.dictionaryProvide,
              HutatsuPluginCapability.networkFetch,
            },
          ),
        ).reject,
        HutatsuReaderDictionaryPrepareReject.forbiddenCapability,
      );
      final onlineEntry = entry(
        dictionary: dictionaryMap(
          overrides: {
            'mode': 'online',
            'entries': <dynamic>[],
          },
        ),
      );
      // Online tanpa networkFetch dinyatakan: ditolak.
      expect(
        prepare(entryBytes: onlineEntry).reject,
        HutatsuReaderDictionaryPrepareReject
            .onlineCapabilityMissing,
      );
      // Online dengan networkFetch dinyatakan tetapi
      // belum disetujui: gate fondasi menolak.
      final onlineManifest = manifest(
        capabilities: const [
          HutatsuPluginCapability.dictionaryProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      expect(
        prepare(
          entryBytes: onlineEntry,
          manifestOverride: onlineManifest,
        ).reject,
        HutatsuReaderDictionaryPrepareReject.gateRejected,
      );
      // Online dengan persetujuan penuh: sah.
      expect(
        prepare(
          entryBytes: onlineEntry,
          manifestOverride: onlineManifest,
          ctx: context(
            approved: const {
              HutatsuPluginCapability.dictionaryProvide,
              HutatsuPluginCapability.networkFetch,
            },
          ),
        ).isOk,
        isTrue,
      );
    });

    test('pin entry dan binding ditegakkan sebelum parse', () {
      expect(
        prepare(entrySha256: 'bukan-hash').reject,
        HutatsuReaderDictionaryPrepareReject.entryPinMalformed,
      );
      expect(
        prepare(
          entrySha256: hutatsuPluginSha256Hex(
            utf8.encode('lain'),
          ),
        ).reject,
        HutatsuReaderDictionaryPrepareReject.entryPinMismatch,
      );
      expect(
        prepare(omitBinding: true).reject,
        HutatsuReaderDictionaryPrepareReject
            .consentBindingMissing,
      );
      expect(
        prepare(entryBytes: const []).reject,
        HutatsuReaderDictionaryPrepareReject.entryEmpty,
      );
    });

    test('load mewajibkan opt-in per profil', () {
      expect(
        prepare(phase: HutatsuReaderDictionaryPhase.load).reject,
        HutatsuReaderDictionaryPrepareReject
            .notEnabledForProfile,
      );
      expect(
        prepare(
          phase: HutatsuReaderDictionaryPhase.load,
          enabledForProfile: true,
        ).isOk,
        isTrue,
      );
    });

    test('manifest NSFW hanya lolos dengan toggle 18+', () {
      expect(
        prepare(manifestOverride: manifest(nsfw: true)).reject,
        HutatsuReaderDictionaryPrepareReject.gateRejected,
      );
      expect(
        prepare(
          manifestOverride: manifest(nsfw: true),
          ctx: context(adultToggle18: true),
        ).isOk,
        isTrue,
      );
    });

    test('offlineFirst network belum disetujui: gate menolak',
        () {
      final hybridEntry = entry(
        dictionary: dictionaryMap(
          overrides: {'mode': 'offlineFirst'},
        ),
      );
      final hybridManifest = manifest(
        capabilities: const [
          HutatsuPluginCapability.dictionaryProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      expect(
        prepare(
          entryBytes: hybridEntry,
          manifestOverride: hybridManifest,
        ).reject,
        HutatsuReaderDictionaryPrepareReject.gateRejected,
      );
      expect(
        prepare(
          entryBytes: hybridEntry,
          manifestOverride: hybridManifest,
          ctx: context(
            approved: const {
              HutatsuPluginCapability.dictionaryProvide,
              HutatsuPluginCapability.networkFetch,
            },
          ),
        ).isOk,
        isTrue,
      );
    });

    test('sideload tanpa pengakuan: gate menolak', () {
      final m = manifest();
      final e = entry();
      final result = hutatsuPluginPrepareReaderDictionary(
        context(),
        m,
        phase: HutatsuReaderDictionaryPhase.install,
        artifactBytes: artifact(),
        entryBytes: e,
        entrySha256: hutatsuPluginSha256Hex(e),
        consentBinding:
            HutatsuPluginConsentBinding.fromManifest(m),
        source: HutatsuPluginSource.manualSideload,
      );
      expect(
        result.reject,
        HutatsuReaderDictionaryPrepareReject.gateRejected,
      );
    });

    test('persetujuan dictionaryProvide dicabut: gate menolak',
        () {
      expect(
        prepare(ctx: context(approved: const {})).reject,
        HutatsuReaderDictionaryPrepareReject.gateRejected,
      );
    });
  });

  group('lookup host', () {
    test('kecocokan persis kata dan frasa', () {
      final word = lookup();
      expect(
        word.status,
        HutatsuReaderDictionaryLookupStatus.found,
      );
      expect(
        word.matchKind,
        HutatsuReaderDictionaryMatchKind.exact,
      );
      expect(word.matchedTerm, 'fajar');
      expect(word.definitions.length, 3);
      expect(word.requiresNetwork, isFalse);

      final phrase = lookup(
        selectedText: 'matahari terbit',
        sourceKind: HutatsuPluginReaderSourceKind.page,
      );
      expect(phrase.matchedTerm, 'matahari terbit');
      expect(
        phrase.sourceKind,
        HutatsuPluginReaderSourceKind.page,
      );
    });

    test('tanda baca tepi pilihan dibuang jujur', () {
      final result = lookup(selectedText: '“fajar,”');
      expect(result.queryTerm, 'fajar');
      expect(result.matchedTerm, 'fajar');
      // Spasi/tab tepi pilihan bacaan dibuang; frasa
      // ber-tab dalam dilipat satu spasi.
      expect(
        lookup(selectedText: '  fajar  ').matchedTerm,
        'fajar',
      );
      expect(
        lookup(selectedText: 'matahari\tterbit').matchedTerm,
        'matahari terbit',
      );
      // Baris baru tepi tetap ditolak, bukan dilipat.
      expect(
        lookup(selectedText: '\nfajar').block,
        HutatsuReaderDictionaryLookupBlock.invalidText,
      );
    });

    test('beda huruf dan lipatan diakritik dilaporkan', () {
      final cased = lookup(selectedText: 'FAJAR');
      expect(
        cased.matchKind,
        HutatsuReaderDictionaryMatchKind.caseInsensitive,
      );
      final folded = lookup(selectedText: 'cafe');
      expect(
        folded.matchKind,
        HutatsuReaderDictionaryMatchKind.diacriticFolded,
      );
      expect(folded.matchedTerm, 'café');
      final decomposed = lookup(selectedText: 'cafe\u0301');
      expect(decomposed.matchedTerm, 'café');
    });

    test('tidak ketemu offline jujur tanpa network', () {
      final result = lookup(selectedText: 'senja');
      expect(
        result.status,
        HutatsuReaderDictionaryLookupStatus.notFound,
      );
      expect(result.definitions, isEmpty);
      expect(result.requiresNetwork, isFalse);
    });

    test('cap definisi minimum plugin dan pengguna', () {
      // Plugin cap 4, pengguna cap 2: tampil 2, sisa 1.
      final userTight = lookup(userMaxDefinitions: 2);
      expect(userTight.definitions.length, 2);
      expect(userTight.hiddenDefinitionCount, 1);
      // Plugin cap 1 tidak bisa dilonggarkan pengguna.
      final pluginTight = lookup(
        lexiconOverride: lexicon(maxDefinitionsPerLookup: 1),
        userMaxDefinitions: 8,
      );
      expect(pluginTight.definitions.length, 1);
      expect(pluginTight.hiddenDefinitionCount, 2);
    });

    test('gate lookup fail-closed tanpa bocoran istilah', () {
      final cases = <HutatsuReaderDictionaryLookup, Object>{
        lookup(ctx: context(identityLoaded: false)):
            HutatsuReaderDictionaryLookupBlock.identityNotLoaded,
        lookup(ctx: context(isIncognito: true)):
            HutatsuReaderDictionaryLookupBlock.incognito,
        lookup(optedInForProfile: false):
            HutatsuReaderDictionaryLookupBlock.notOptedIn,
        lookup(textApproved: false):
            HutatsuReaderDictionaryLookupBlock.textNotApproved,
        lookup(isAdultContent: true):
            HutatsuReaderDictionaryLookupBlock.adultNotAllowed,
        lookup(locale: 'en-US'):
            HutatsuReaderDictionaryLookupBlock.localeNotSupported,
        lookup(locale: 'id_ID'):
            HutatsuReaderDictionaryLookupBlock.invalidLocale,
        lookup(userMaxDefinitions: 0):
            HutatsuReaderDictionaryLookupBlock.invalidUserLimits,
        lookup(selectedText: 'fajar\nsenja'):
            HutatsuReaderDictionaryLookupBlock.invalidText,
        lookup(selectedText: '!!!'):
            HutatsuReaderDictionaryLookupBlock.invalidText,
        lookup(selectedText: 'a' * 129):
            HutatsuReaderDictionaryLookupBlock.invalidText,
      };
      expect(
        lookup(ctx: context(isKids: true)).isBlocked,
        isFalse,
      );
      cases.forEach((result, block) {
        expect(result.block, block);
        expect(result.queryTerm, isEmpty);
        expect(result.definitions, isEmpty);
        expect(result.matchedTerm, isNull);
      });
      // Konten dewasa dengan toggle 18+ boleh.
      expect(
        lookup(
          isAdultContent: true,
          ctx: context(adultToggle18: true),
        ).status,
        HutatsuReaderDictionaryLookupStatus.found,
      );
    });

    test('leksikon manual rusak divalidasi ulang', () {
      final result = lookup(
        lexiconOverride: lexicon(
          entries: [
            HutatsuReaderDictionaryEntry(
              term: 'fajar\u202E',
              definitions: const [
                HutatsuReaderDictionaryDefinition(
                  definition: 'dawn',
                ),
              ],
            ),
          ],
        ),
      );
      expect(
        result.block,
        HutatsuReaderDictionaryLookupBlock.invalidLexicon,
      );
    });

    test('online murni hanya rencana atas izin eksplisit', () {
      final onlineLexicon = lexicon(
        mode: HutatsuReaderDictionaryMode.online,
        entries: const [],
      );
      // Tanpa izin online per lookup: terblokir jujur.
      expect(
        lookup(lexiconOverride: onlineLexicon).block,
        HutatsuReaderDictionaryLookupBlock.onlineNotAllowed,
      );
      // Izin ada tetapi persetujuan networkFetch tidak:
      // terblokir.
      expect(
        lookup(
          lexiconOverride: onlineLexicon,
          allowOnlineLookup: true,
        ).block,
        HutatsuReaderDictionaryLookupBlock.onlineNotApproved,
      );
      // Izin + persetujuan penuh: rencana saja, definisi
      // kosong, requiresNetwork jujur.
      final planned = lookup(
        lexiconOverride: onlineLexicon,
        allowOnlineLookup: true,
        ctx: context(
          approved: const {
            HutatsuPluginCapability.dictionaryProvide,
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      expect(
        planned.status,
        HutatsuReaderDictionaryLookupStatus.onlinePlanned,
      );
      expect(planned.definitions, isEmpty);
      expect(planned.requiresNetwork, isTrue);
      expect(planned.queryTerm, 'fajar');
    });

    test('offlineFirst: offline dulu, online hanya atas izin',
        () {
      final hybrid = lexicon(
        mode: HutatsuReaderDictionaryMode.offlineFirst,
      );
      // Ketemu offline: tidak ada rencana network walau
      // izin online diberikan.
      final found = lookup(
        lexiconOverride: hybrid,
        allowOnlineLookup: true,
        ctx: context(
          approved: const {
            HutatsuPluginCapability.dictionaryProvide,
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      expect(
        found.status,
        HutatsuReaderDictionaryLookupStatus.found,
      );
      expect(found.requiresNetwork, isFalse);
      // Tidak ketemu tanpa izin online: notFound jujur.
      expect(
        lookup(
          lexiconOverride: hybrid,
          selectedText: 'senja',
        ).status,
        HutatsuReaderDictionaryLookupStatus.notFound,
      );
      // Tidak ketemu dengan izin + persetujuan: rencana.
      final planned = lookup(
        lexiconOverride: hybrid,
        selectedText: 'senja',
        allowOnlineLookup: true,
        ctx: context(
          approved: const {
            HutatsuPluginCapability.dictionaryProvide,
            HutatsuPluginCapability.networkFetch,
          },
        ),
      );
      expect(
        planned.status,
        HutatsuReaderDictionaryLookupStatus.onlinePlanned,
      );
    });

    test('hasil lookup immutable', () {
      final result = lookup();
      expect(
        () => result.definitions.add(
          const HutatsuReaderDictionaryDefinition(
            definition: 'suntikan',
          ),
        ),
        throwsUnsupportedError,
      );
      final parsed = hutatsuPluginParseReaderDictionaryEntry(
        entry(),
        manifest(),
      );
      expect(
        () => parsed.lexicon!.entries.clear(),
        throwsUnsupportedError,
      );
    });
  });
}
