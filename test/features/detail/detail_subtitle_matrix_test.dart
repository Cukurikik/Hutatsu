import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_subtitle_matrix.dart';
import 'package:hutatsu/features/detail/detail_episode_rows.dart';
import 'package:hutatsu/features/detail/detail_subtitle_section.dart';
import 'package:hutatsu/features/detail/detail_tv_episode_list.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

String _code(String? lang, {String? label}) =>
    normaliseDetailSubtitleLanguage(lang, label: label).code;

DetailSubtitleMatrix _matrix({
  String? favourite,
  Map<String, List<DetailSubtitleTrackRef>> known = const {},
}) => buildDetailSubtitleMatrix(
  episodeKeys: const ['e1', 'e2', 'e3'],
  knownTracksByKey: known,
  favouriteCode: favourite,
);

Widget _app(Widget child, {Locale locale = const Locale('id')}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: locale,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

class _ProfileStore implements ViewerProfileStore {
  _ProfileStore({required this.loaded, required this.kids});

  final bool loaded;
  final bool kids;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  bool get isLoadedForCurrentUser => loaded;

  @override
  ViewerProfile get activeProfile =>
      ViewerProfile(id: const EntityId('p1'), name: 'P1', isKids: kids);

  @override
  String get ownerKey => 'owner-a';

  @override
  ProfileId get dataProfileId => const ProfileId('p1');
}

class _CountingDownloadManager implements DownloadManager {
  int queries = 0;
  DownloadRecord? record;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  DownloadRecord? recordFor(
    SourceId sourceId,
    ShowId showId,
    EpisodeId episodeId,
  ) {
    queries++;
    // Like the real manager: a record only answers for its episode.
    return record?.episodeId == episodeId ? record : null;
  }
}

class _CountingPrefs extends PlaybackPrefs {
  int favouriteReads = 0;

  @override
  String detailSubtitleFavouriteFor(String? identity) {
    favouriteReads++;
    return super.detailSubtitleFavouriteFor(identity);
  }
}

void _noop() {}

void main() {
  group('normaliseDetailSubtitleLanguage', () {
    test('Indonesian spellings all merge to id', () {
      for (final raw in [
        'id',
        'ind',
        'ina',
        'in',
        'ID',
        'id-ID',
        'Indonesian',
        'Indonesia',
        'Indo',
        'Bahasa Indonesia',
      ]) {
        expect(_code(raw), 'id', reason: raw);
      }
    });

    test('English and Japanese spellings merge', () {
      for (final raw in ['en', 'eng', 'en-US', 'English', 'English (SDH)']) {
        expect(_code(raw), 'en', reason: raw);
      }
      for (final raw in ['ja', 'jpn', 'Japanese']) {
        expect(_code(raw), 'ja', reason: raw);
      }
    });

    test('ISO-2 bibliographic and terminology variants merge', () {
      expect(_code('fre'), 'fr');
      expect(_code('fra'), 'fr');
      expect(_code('ger'), 'de');
      expect(_code('deu'), 'de');
      expect(_code('chi'), 'zh');
      expect(_code('zho'), 'zh');
      expect(_code('yue'), 'zh');
      expect(_code('per'), 'fa');
      expect(_code('fas'), 'fa');
    });

    test('Malay and Filipino are not folded into neighbours', () {
      expect(_code('ms'), 'ms');
      expect(_code('may'), 'ms');
      expect(_code('msa'), 'ms');
      expect(_code('Bahasa Melayu'), 'ms');
      expect(_code('ms-MY'), 'ms');
      // `mal` is Malayalam (ISO), not Malay.
      expect(_code('mal'), 'ml');
      expect(_code('fil'), 'fil');
      expect(_code('tl'), 'fil');
      expect(_code('Tagalog'), 'fil');
    });

    test('regional variants merge to the base language', () {
      expect(_code('pt-BR'), 'pt');
      expect(_code('es-419'), 'es');
      expect(_code('zh-Hans'), 'zh');
      expect(_code('zh-TW'), 'zh');
      expect(_code('Brazilian'), 'pt');
      expect(_code('Latino'), 'es');
    });

    test('junk and missing languages stay unknown, never guessed', () {
      for (final raw in [
        null,
        '',
        '  ',
        'unknown',
        'und',
        'n/a',
        'sub',
        'cc',
        'sdh',
        'default',
        'multi',
        'Bahasa',
      ]) {
        expect(_code(raw), 'unknown', reason: '$raw');
      }
    });

    test('a plausible unnamed code keeps its code', () {
      final language = normaliseDetailSubtitleLanguage('prs');
      expect(language.code, 'prs');
      expect(language.name, isNull);
      expect(language.displayLabel, 'PRS');
    });

    test('label is only a fallback and hosts never name a language', () {
      expect(_code('', label: 'English'), 'en');
      expect(_code('und', label: 'Indonesia'), 'id');
      expect(_code('ja', label: 'English'), 'ja');
      expect(_code('', label: 'English · SomeProvider'), 'en');
      expect(_code('', label: 'subs.example.com'), 'unknown');
      expect(_code('', label: 'https://example.com/en'), 'unknown');
    });

    test('short codes never match inside unrelated words', () {
      expect(_code('Bengali'), 'bn');
      expect(_code('Hindi'), 'hi');
    });
  });

  group('buildDetailSubtitleMatrix', () {
    test('unchecked is unknown, checked-empty is known-none', () {
      final matrix = _matrix(
        known: {
          'e1': const [DetailSubtitleTrackRef(lang: 'ina')],
          'e2': const [],
        },
      );
      expect(matrix.knownCount, 2);
      expect(matrix.unknownCount, 1);
      expect(matrix.rowFor('e1')!.known, isTrue);
      expect(matrix.rowFor('e2')!.knownNone, isTrue);
      expect(matrix.rowFor('e3')!.known, isFalse);
      expect(matrix.rowFor('e3')!.knownNone, isFalse);
    });

    test('duplicates merge, favourite first, then alphabetical', () {
      final matrix = _matrix(
        favourite: 'id',
        known: {
          'e1': const [
            DetailSubtitleTrackRef(lang: 'eng'),
            DetailSubtitleTrackRef(lang: 'en-US'),
            DetailSubtitleTrackRef(lang: 'ina'),
            DetailSubtitleTrackRef(lang: 'jpn'),
            DetailSubtitleTrackRef(lang: 'und'),
          ],
          'e2': const [
            DetailSubtitleTrackRef(lang: 'en'),
            DetailSubtitleTrackRef(lang: 'id'),
          ],
        },
      );
      expect(
        matrix.rowFor('e1')!.languages.map((l) => l.code),
        ['id', 'en', 'ja', 'unknown'],
      );
      expect(
        matrix.summary.map((e) => (e.language.code, e.episodeCount)),
        [('id', 2), ('en', 2), ('ja', 1), ('unknown', 1)],
      );
      expect(matrix.favouriteCount, 2);
    });

    test('without a favourite the order is alphabetical, unknown last', () {
      final matrix = _matrix(
        known: {
          'e1': const [
            DetailSubtitleTrackRef(lang: 'ja'),
            DetailSubtitleTrackRef(lang: 'und'),
            DetailSubtitleTrackRef(lang: 'ar'),
            DetailSubtitleTrackRef(lang: 'en'),
          ],
        },
      );
      expect(
        matrix.rowFor('e1')!.languages.map((l) => l.code),
        ['ar', 'en', 'ja', 'unknown'],
      );
    });

    test('tracks of sources drop a label that repeats the provider', () {
      final refs = detailSubtitleTracksOfSources([
        VideoSource(
          url: const WebUrl('https://vid.example/e1'),
          subtitles: const [
            Subtitle(
              url: WebUrl('https://vid.example/en.vtt'),
              lang: '',
              label: 'IndoServer',
              providerName: 'IndoServer',
            ),
            Subtitle(
              url: WebUrl('https://vid.example/id.vtt'),
              lang: 'ina',
              providerName: 'IndoServer',
            ),
          ],
        ),
      ]);
      expect(refs.first.label, isNull);
      final matrix = _matrix(known: {'e1': refs});
      // The provider name must not invent Indonesian for track one;
      // only the real `ina` track names a language.
      expect(
        matrix.rowFor('e1')!.languages.map((l) => l.code),
        ['id', 'unknown'],
      );
    });

    test('favourite filter keeps only known favourite episodes', () {
      final matrix = _matrix(
        favourite: 'id',
        known: {
          'e1': const [DetailSubtitleTrackRef(lang: 'id')],
          'e2': const [DetailSubtitleTrackRef(lang: 'en')],
        },
      );
      bool keeps(String key, {bool only = true}) => detailSubtitleRowKeeps(
        matrix.rowFor(key),
        favouriteCode: 'id',
        onlyFavourite: only,
      );
      expect(keeps('e1'), isTrue);
      expect(keeps('e2'), isFalse);
      expect(keeps('e3'), isFalse); // unknown is hidden by the filter
      expect(keeps('e3', only: false), isTrue);
      expect(
        detailSubtitleRowKeeps(
          matrix.rowFor('e2'),
          favouriteCode: null,
          onlyFavourite: true,
        ),
        isTrue,
      );
    });

    test('picker candidates include defaults and known languages', () {
      final matrix = _matrix(
        favourite: 'ms',
        known: {
          'e1': const [
            DetailSubtitleTrackRef(lang: 'ms'),
            DetailSubtitleTrackRef(lang: 'ko'),
            DetailSubtitleTrackRef(lang: 'und'),
          ],
        },
      );
      expect(
        detailSubtitleFavouriteCandidates(matrix).map((l) => l.code),
        ['ms', 'en', 'id', 'ja', 'ko'],
      );
    });
  });

  group('detailSubtitleGateBlock', () {
    DetailSubtitleGateBlock gate({
      bool incognito = false,
      bool profileLoaded = true,
      bool itemIsAdult = false,
      bool detailIsAdult = false,
      List<String> genres = const ['Action'],
      String? ageRating,
      bool nsfwAllowed = false,
      bool isReading = false,
    }) => detailSubtitleGateBlock(
      incognito: incognito,
      profileLoaded: profileLoaded,
      itemIsAdult: itemIsAdult,
      detailIsAdult: detailIsAdult,
      genres: genres,
      ageRating: ageRating,
      nsfwAllowed: nsfwAllowed,
      isReading: isReading,
    );

    test('ordinary title opens; reading and incognito block', () {
      expect(gate(), DetailSubtitleGateBlock.none);
      expect(gate(isReading: true), DetailSubtitleGateBlock.reading);
      expect(gate(incognito: true), DetailSubtitleGateBlock.incognito);
    });

    test('unloaded profile blocks fail-closed', () {
      expect(
        gate(profileLoaded: false),
        DetailSubtitleGateBlock.profileNotLoaded,
      );
      expect(
        gate(profileLoaded: false, incognito: true),
        DetailSubtitleGateBlock.incognito,
      );
    });

    test('no age/Kids gate: unknown stands, adult needs NSFW switch', () {
      expect(gate(), DetailSubtitleGateBlock.none);
      expect(
        gate(itemIsAdult: true, nsfwAllowed: true),
        DetailSubtitleGateBlock.none,
      );
      expect(
        gate(genres: const ['Ecchi'], nsfwAllowed: true),
        DetailSubtitleGateBlock.none,
      );
      expect(gate(genres: const []), DetailSubtitleGateBlock.none);
      expect(
        gate(ageRating: 'TV-MA', nsfwAllowed: true),
        DetailSubtitleGateBlock.none,
      );
      expect(
        gate(itemIsAdult: true),
        DetailSubtitleGateBlock.adultNsfwOff,
      );
    });

    test('adult title needs the NSFW switch, safe title does not', () {
      expect(
        gate(detailIsAdult: true),
        DetailSubtitleGateBlock.adultNsfwOff,
      );
      expect(
        gate(genres: const ['Hentai']),
        DetailSubtitleGateBlock.adultNsfwOff,
      );
      expect(
        gate(detailIsAdult: true, nsfwAllowed: true),
        DetailSubtitleGateBlock.none,
      );
      expect(gate(nsfwAllowed: false), DetailSubtitleGateBlock.none);
    });
  });

  group('favourite storage per identity', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('subtitle_fav_test');
      Hive.init(dir.path);
      await PlaybackPrefs.init();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('one profile never reads another profile favourite', () async {
      final prefs = PlaybackPrefs();
      await prefs.setDetailSubtitleFavouriteFor('owner-a:p1', 'id');
      expect(prefs.detailSubtitleFavouriteFor('owner-a:p1'), 'id');
      expect(prefs.detailSubtitleFavouriteFor('owner-a:p2'), '');
      expect(prefs.detailSubtitleFavouriteFor('owner-b:p1'), '');
      await prefs.setDetailSubtitleFavouriteFor('owner-a:p1', '');
      expect(prefs.detailSubtitleFavouriteFor('owner-a:p1'), '');
    });

    test('malformed identity reads and writes nothing', () async {
      final prefs = PlaybackPrefs();
      await prefs.setDetailSubtitleFavouriteFor(null, 'id');
      await prefs.setDetailSubtitleFavouriteFor('', 'id');
      await prefs.setDetailSubtitleFavouriteFor('nocolon', 'id');
      await prefs.setDetailSubtitleFavouriteFor(':p1', 'id');
      expect(prefs.detailSubtitleFavouriteFor(null), '');
      expect(prefs.detailSubtitleFavouriteFor('nocolon'), '');
      expect(prefs.detailSubtitleFavouriteFor(':p1'), '');
    });
  });

  group('DetailSubtitleSection widget', () {
    testWidgets('phone section shows summary, chips and picker', (
      tester,
    ) async {
      String? picked = 'unset';
      var toggled = false;
      final matrix = _matrix(
        favourite: 'id',
        known: {
          'e1': const [
            DetailSubtitleTrackRef(lang: 'ina'),
            DetailSubtitleTrackRef(lang: 'eng'),
          ],
          'e2': const [],
        },
      );
      await tester.pumpWidget(
        _app(
          DetailSubtitleSection(
            matrix: matrix,
            onlyFavourite: false,
            onSelectFavourite: (code) => picked = code,
            onToggleOnlyFavourite: () => toggled = true,
          ),
        ),
      );
      expect(find.text('Bahasa subtitle'), findsOneWidget);
      expect(find.text('2 dari 3 episode sudah dicek'), findsOneWidget);
      expect(find.textContaining('ID · Indonesian'), findsWidgets);
      await tester.tap(
        find.byKey(const ValueKey('detail-subtitle-favourite-en')),
      );
      expect(picked, 'en');
      await tester.tap(
        find.byKey(const ValueKey('detail-subtitle-only-favourite')),
      );
      expect(toggled, isTrue);
      // Picker chips keep a 48dp touch target.
      final chip = tester.getSize(
        find.byKey(const ValueKey('detail-subtitle-favourite-en')),
      );
      expect(chip.height, greaterThanOrEqualTo(48));
    });

    testWidgets('episode chips: known, known-none and unknown', (
      tester,
    ) async {
      final matrix = _matrix(
        favourite: 'id',
        known: {
          'e1': const [DetailSubtitleTrackRef(lang: 'ina')],
          'e2': const [],
        },
      );
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              DetailSubtitleEpisodeChips(
                row: matrix.rowFor('e1'),
                favouriteCode: 'id',
              ),
              DetailSubtitleEpisodeChips(
                row: matrix.rowFor('e2'),
                favouriteCode: 'id',
              ),
              DetailSubtitleEpisodeChips(
                row: matrix.rowFor('e3'),
                favouriteCode: 'id',
              ),
            ],
          ),
        ),
      );
      expect(find.text('ID · Indonesian'), findsOneWidget);
      expect(
        find.text('Tidak ada track subtitle pada sumber yang sudah dicek'),
        findsOneWidget,
      );
    });

    testWidgets('TV section pills are focusable and selectable', (
      tester,
    ) async {
      String? picked;
      final matrix = _matrix(
        known: {
          'e1': const [DetailSubtitleTrackRef(lang: 'ina')],
        },
      );
      await tester.pumpWidget(
        _app(
          DetailSubtitleSection(
            matrix: matrix,
            onlyFavourite: false,
            isTv: true,
            onSelectFavourite: (code) => picked = code,
            onToggleOnlyFavourite: () {},
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('detail-subtitle-matrix-summary')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('tv-subtitle-favourite-id')),
      );
      await tester.pump();
      expect(picked, 'id');
    });
  });

  group('detailSubtitleVisitData gate wiring', () {
    setUp(() async {
      await sl.reset();
      IncognitoMode.notifier.value = false;
    });

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      await sl.reset();
    });

    DetailSubtitleVisitData data({bool adult = false}) =>
        detailSubtitleVisitData(
          inputs: DetailSubtitleGateInputs(
            itemIsAdult: adult,
            detailIsAdult: false,
            genres: const ['Action'],
            ageRating: null,
            effectiveSourceId: 'test',
            titleIsMetadata: false,
            isReading: false,
          ),
          episodes: const [
            Episode(
              id: EntityId('e1'),
              title: 'Episode 1',
              url: WebUrl('/e1'),
              number: 1,
            ),
          ],
          knownTracksByKey: const {
            '/e1': [DetailSubtitleTrackRef(lang: 'ina')],
          },
          category: 'sub',
          sourceId: const SourceId('test'),
          showId: const ShowId('show'),
          favouriteCode: null,
        );

    test('no profile store blocks and builds no matrix', () {
      final result = data();
      expect(result.block, DetailSubtitleGateBlock.profileNotLoaded);
      expect(result.matrix, isNull);
      expect(result.identity, isNull);
    });

    test('loaded non-Kids profile opens with identity', () {
      sl.registerSingleton<ViewerProfileStore>(
        _ProfileStore(loaded: true, kids: false),
      );
      final result = data();
      expect(result.block, DetailSubtitleGateBlock.none);
      expect(result.identity, 'owner-a:p1');
      expect(result.matrix!.knownCount, 1);
    });

    test('incognito flip blocks live', () {
      sl.registerSingleton<ViewerProfileStore>(
        _ProfileStore(loaded: true, kids: false),
      );
      expect(data().gateOpen, isTrue);
      IncognitoMode.notifier.value = true;
      final result = data();
      expect(result.block, DetailSubtitleGateBlock.incognito);
      expect(result.matrix, isNull);
    });

    test('adult title with NSFW off blocks', () {
      sl.registerSingleton<ViewerProfileStore>(
        _ProfileStore(loaded: true, kids: false),
      );
      expect(data(adult: true).block, DetailSubtitleGateBlock.adultNsfwOff);
    });
  });

  group('review fix 18:45 — invented languages', () {
    test('host-shaped lang/label never names a language, any TLD', () {
      for (final raw in [
        'stream.id',
        'vid.id',
        'example.en',
        'animeindo.to',
        'subs.example.xyz',
        'en.example.com',
      ]) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
      }
    });

    test('provider name inside lang/label never invents a language', () {
      String code(String? lang, {String? label, String? provider}) =>
          normaliseDetailSubtitleLanguage(
            lang,
            label: label,
            providerName: provider,
          ).code;
      expect(
        code('', label: 'IndoServer HD', provider: 'IndoServer'),
        'unknown',
      );
      expect(
        code('', label: 'EnglishServer', provider: 'EnglishServer'),
        'unknown',
      );
      expect(code('IndoServer', provider: 'IndoServer'), 'unknown');
      expect(code('stream.id', provider: 'Stream'), 'unknown');
      // Even without provider context, a language name glued inside a
      // larger word is not a language label.
      expect(_code('', label: 'IndoServer HD'), 'unknown');
      expect(_code('', label: 'EnglishServer'), 'unknown');
      expect(_code('IndoServer'), 'unknown');
      expect(_code('', label: 'AnimeIndo'), 'unknown');
      // Through the source-track path, provider carried as veto.
      final refs = detailSubtitleTracksOfSources([
        VideoSource(
          url: const WebUrl('https://vid.example/e1'),
          subtitles: const [
            Subtitle(
              url: WebUrl('https://vid.example/a.vtt'),
              lang: 'IndoServer',
              label: 'IndoServer HD',
              providerName: 'IndoServer',
            ),
            Subtitle(
              url: WebUrl('https://vid.example/b.vtt'),
              lang: '',
              label: 'EnglishServer',
              providerName: 'EnglishServer',
            ),
          ],
        ),
      ]);
      final matrix = _matrix(known: {'e1': refs});
      expect(matrix.rowFor('e1')!.languages.map((l) => l.code), ['unknown']);
    });

    test('decorated real labels still resolve', () {
      expect(_code('', label: 'Indonesia (SDH)'), 'id');
      expect(_code('', label: 'English [CC]'), 'en');
      expect(_code('', label: 'English (U.S.)'), 'en');
      expect(_code('', label: 'Bahasa Melayu (SDH)'), 'ms');
      expect(_code('', label: 'Tagalog [CC]'), 'fil');
      expect(_code('', label: 'English HD'), 'en');
      expect(
        normaliseDetailSubtitleLanguage(
          '',
          label: 'English · IndoServer',
          providerName: 'IndoServer',
        ).code,
        'en',
      );
    });

    test('format/quality junk and unknown 2-letter codes stay unknown', () {
      for (final raw in [
        'hd',
        'sd',
        'fhd',
        'uhd',
        '720p',
        '1080p',
        'srt',
        'ass',
        'vtt',
        'vid',
        'sub',
        'cc',
        'sdh',
        'forced',
        'xx',
        'xx-yy',
      ]) {
        expect(_code(raw), 'unknown', reason: raw);
        expect(
          detailSubtitleLanguageForCode(raw),
          isNull,
          reason: 'favourite $raw',
        );
      }
      // A known ISO 2-letter code and an unnamed 3-letter code keep
      // their code; neither is junk.
      expect(_code('az'), 'az');
      expect(_code('prs'), 'prs');
      expect(detailSubtitleLanguageForCode('prs')?.code, 'prs');
      expect(detailSubtitleLanguageForCode('az')?.code, 'az');
    });

    test('yue/cmn fold to zh (conscious decision, locked)', () {
      expect(_code('yue'), 'zh');
      expect(_code('cmn'), 'zh');
      expect(_code('Cantonese'), 'zh');
      expect(_code('Mandarin'), 'zh');
    });
  });

  group('review fix 18:45 — gate, sidecars, write veto', () {
    setUp(() async {
      await sl.reset();
      IncognitoMode.notifier.value = false;
    });

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      await sl.reset();
    });

    DetailSubtitleVisitData data() => detailSubtitleVisitData(
      inputs: const DetailSubtitleGateInputs(
        itemIsAdult: false,
        detailIsAdult: false,
        genres: ['Action'],
        ageRating: null,
        effectiveSourceId: 'test',
        titleIsMetadata: false,
        isReading: false,
      ),
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          url: WebUrl('/e1'),
          number: 1,
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          url: WebUrl('/e2'),
          number: 2,
        ),
      ],
      knownTracksByKey: const {
        '/e1': [DetailSubtitleTrackRef(lang: 'eng')],
      },
      category: 'sub',
      sourceId: const SourceId('test'),
      showId: const ShowId('show'),
      favouriteCode: null,
    );

    DownloadRecord doneRecord() => const DownloadRecord(
      id: EntityId('d2'),
      sourceId: SourceId('test'),
      showId: ShowId('show'),
      showTitle: 'Show',
      showUrl: ShowUrl('/show'),
      episodeId: EpisodeId('e2'),
      episodeUrl: EpisodeUrl('/e2'),
      episodeTitle: 'Episode 2',
      category: 'sub',
      quality: '1080p',
      status: DownloadStatus.done,
      subtitles: [
        OfflineSubtitle(lang: 'ina', path: '/tmp/e2.id.srt'),
        OfflineSubtitle(lang: 'eng', path: '/tmp/e2.en.srt'),
      ],
      createdAt: 0,
    );

    test('download sidecars merge into the matrix', () {
      sl.registerSingleton<ViewerProfileStore>(
        _ProfileStore(loaded: true, kids: false),
      );
      final downloads = _CountingDownloadManager()..record = doneRecord();
      sl.registerSingleton<DownloadManager>(downloads);
      final result = data();
      expect(result.gateOpen, isTrue);
      // e1 from prefetch, e2 only from its finished download sidecars.
      expect(
        result.matrix!.rowFor('/e1')!.languages.map((l) => l.code),
        ['en'],
      );
      expect(
        result.matrix!.rowFor('/e2')!.languages.map((l) => l.code),
        ['en', 'id'],
      );
      expect(result.matrix!.knownCount, 2);
    });

    test('blocked gate queries no downloads and reads no favourite', () {
      sl.registerSingleton<ViewerProfileStore>(
        _ProfileStore(loaded: true, kids: false),
      );
      final downloads = _CountingDownloadManager()..record = doneRecord();
      sl.registerSingleton<DownloadManager>(downloads);
      final prefs = _CountingPrefs();
      sl.registerSingleton<PlaybackPrefs>(prefs);
      IncognitoMode.notifier.value = true;
      final result = data();
      expect(result.block, DetailSubtitleGateBlock.incognito);
      expect(result.matrix, isNull);
      final visit = DetailSubtitleVisit()
        ..onlyFavourite = true
        ..sync(identity: result.identity, gateOpen: result.gateOpen);
      expect(visit.onlyFavourite, isFalse);
      expect(downloads.queries, 0);
      expect(prefs.favouriteReads, 0);
    });

    test('favourite write is vetoed when the gate closed after tap',
        () async {
      final dir = await Directory.systemTemp.createTemp('subtitle_veto');
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
      Hive.init(dir.path);
      await PlaybackPrefs.init();
      final prefs = PlaybackPrefs();
      sl.registerSingleton<PlaybackPrefs>(prefs);
      final visit = DetailSubtitleVisit()
        ..sync(identity: 'owner-a:p1', gateOpen: true);
      var changed = 0;
      // Gate closed between tap and write: nothing lands.
      await visit.setFavourite(
        'id',
        stillActive: () => true,
        gateStillOpen: () => false,
        onChanged: () => changed++,
      );
      expect(prefs.detailSubtitleFavouriteFor('owner-a:p1'), '');
      expect(changed, 0);
      // Incognito flipped on: also nothing lands, even if the
      // caller's gate closure is stale.
      IncognitoMode.notifier.value = true;
      await visit.setFavourite(
        'id',
        stillActive: () => true,
        gateStillOpen: () => true,
        onChanged: () => changed++,
      );
      expect(prefs.detailSubtitleFavouriteFor('owner-a:p1'), '');
      expect(changed, 0);
      // Gate open again: the write lands.
      IncognitoMode.notifier.value = false;
      await visit.setFavourite(
        'id',
        stillActive: () => true,
        gateStillOpen: () => true,
        onChanged: () => changed++,
      );
      expect(prefs.detailSubtitleFavouriteFor('owner-a:p1'), 'id');
      expect(changed, 1);
    });
  });

  group('review fix 18:45 — TV section D-pad and disabled pill', () {
    testWidgets('D-pad moves and OK selects; only-favourite disabled '
        'without a favourite', (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? picked = 'unset';
      var toggled = false;
      final matrix = _matrix(
        known: {
          'e1': const [DetailSubtitleTrackRef(lang: 'ina')],
        },
      );
      await tester.pumpWidget(
        _app(
          DetailSubtitleSection(
            matrix: matrix,
            onlyFavourite: false,
            isTv: true,
            onSelectFavourite: (code) => picked = code,
            onToggleOnlyFavourite: () => toggled = true,
          ),
        ),
      );
      // Disabled pill: the key lands on the disabled pill itself
      // (exactly one widget), with no Focus/TvFocusable inside it —
      // the D-pad provably cannot land on it — and semantics
      // honestly disabled.
      final onlyPill = find.byKey(
        const ValueKey('tv-subtitle-only-favourite'),
      );
      expect(onlyPill, findsOneWidget);
      expect(tester.widget<Semantics>(onlyPill).properties.enabled, isFalse);
      expect(
        find.descendant(of: onlyPill, matching: find.byType(Focus)),
        findsNothing,
      );
      expect(
        find.descendant(of: onlyPill, matching: find.byType(TvFocusable)),
        findsNothing,
      );
      final semanticsHandle = tester.ensureSemantics();
      await tester.pump();
      final semantics = tester.getSemantics(
        find.bySemanticsLabel('Hanya episode dengan bahasa favorit saya'),
      );
      expect(semantics.flagsCollection.isEnabled, Tristate.isFalse);
      // D-pad: focus the first pill, arrow right, OK.
      final firstPillText = find.descendant(
        of: find.byKey(const ValueKey('tv-subtitle-favourite-none')),
        matching: find.byType(Text),
      );
      Focus.of(tester.element(firstPillText.first)).requestFocus();
      await tester.pump();
      // Candidates are alphabetical without a favourite: en, id, ja.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(picked, 'id');
      expect(toggled, isFalse);
      semanticsHandle.dispose();
    });

    testWidgets('grid star semantics name the favourite language', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 80,
            height: 70,
            child: EpisodeGridTile(
              number: 1,
              isWatched: false,
              isInProgress: false,
              isResume: false,
              isFiller: false,
              highlight: false,
              fraction: 0,
              hasFavouriteSubtitle: true,
              favouriteSubtitleLabel: 'ID · Indonesian',
              onTap: _noop,
            ),
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(RegExp('Indonesian')),
        findsOneWidget,
      );
    });
  });

  group('review fix 18:45 — TV list filter resets and live flip', () {
    late Directory dir;

    setUp(() async {
      await sl.reset();
      IncognitoMode.notifier.value = false;
      dir = await Directory.systemTemp.createTemp('subtitle_tv_list');
      Hive.init(dir.path);
      await PlaybackPrefs.init();
      await ResumeStore.init();
      final prefs = PlaybackPrefs();
      await prefs.setDetailSubtitleFavouriteFor('owner-a:p1', 'id');
      sl.registerSingleton<PlaybackPrefs>(prefs);
      sl.registerSingleton<ViewerProfileStore>(
        _ProfileStore(loaded: true, kids: false),
      );
      sl.registerSingleton<ResumeStore>(ResumeStore());
    });

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      await sl.reset();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Widget harness({int season = 1, String effectiveSource = 'test'}) {
      const eps = [
        Episode(
          id: EntityId('e1'),
          title: 'First',
          url: WebUrl('/e1'),
          number: 1,
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Second',
          url: WebUrl('/e2'),
          number: 2,
        ),
      ];
      return MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('id'),
        home: Scaffold(
          body: TvEpisodeList(
            eps: eps,
            seasonEps: eps,
            fillerEps: const {},
            hasMultipleSeasons: true,
            seasonSet: const {1, 2},
            currentSeason: season,
            onSelectSeason: (_) {},
            sourceId: const SourceId('test'),
            showId: const ShowId('show'),
            showUrl: const ShowUrl('/show'),
            coverUrl: const ImageUrl(''),
            coverHeaders: null,
            hasAnyMark: false,
            resumeIndex: (_) => 0,
            onOpen: (_) {},
            onDownload: (_) {},
            subtitleKnownTracks: const {
              '/e1': [DetailSubtitleTrackRef(lang: 'ina')],
              '/e2': [DetailSubtitleTrackRef(lang: 'eng')],
            },
            subtitleGateInputs: DetailSubtitleGateInputs(
              itemIsAdult: false,
              detailIsAdult: false,
              genres: const ['Action'],
              ageRating: null,
              effectiveSourceId: effectiveSource,
              titleIsMetadata: false,
              isReading: false,
            ),
          ),
        ),
      );
    }

    Future<void> pumpList(
      WidgetTester tester, {
      int season = 1,
      String effectiveSource = 'test',
    }) async {
      tester.view.physicalSize = const Size(2200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        harness(season: season, effectiveSource: effectiveSource),
      );
      await tester.pump();
    }

    testWidgets('only-favourite resets on season and effective-source '
        'change', (tester) async {
      await pumpList(tester);
      expect(find.byKey(const ValueKey('tv-ep-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-1')), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('tv-subtitle-only-favourite')),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('tv-ep-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-1')), findsNothing);
      // Season change resets the filter.
      await pumpList(tester, season: 2);
      expect(find.byKey(const ValueKey('tv-ep-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-1')), findsOneWidget);
      // Filter again, then an in-page effective-source change (the
      // widget sourceId never changes) resets it too. (Pump past
      // TvFocusable's 250ms activation dedupe first.)
      // TvFocusable dedupes activations within 250ms of REAL time
      // (DateTime.now is not faked), so wait it out for real.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.tap(
        find.byKey(const ValueKey('tv-subtitle-only-favourite')),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('tv-ep-1')), findsNothing);
      await pumpList(tester, season: 2, effectiveSource: 'other');
      expect(find.byKey(const ValueKey('tv-ep-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-1')), findsOneWidget);
    });

    testWidgets('live incognito flip pulls the matrix UI at once', (
      tester,
    ) async {
      await pumpList(tester);
      expect(
        find.byKey(const ValueKey('detail-subtitle-matrix-summary')),
        findsOneWidget,
      );
      IncognitoMode.notifier.value = true;
      await tester.pump();
      expect(
        find.byKey(const ValueKey('detail-subtitle-matrix-summary')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('tv-ep-1')), findsOneWidget);
      IncognitoMode.notifier.value = false;
      await tester.pump();
      expect(
        find.byKey(const ValueKey('detail-subtitle-matrix-summary')),
        findsOneWidget,
      );
    });
  });

  group('re-review fix2 — host/provider slugs without provider context', () {
    // No providerName anywhere below: this is the download-sidecar
    // path, where nothing vetoes a label that merely repeats the
    // provider. The vocabulary/shape itself must fail closed.
    test('host/provider slug lang values stay unknown', () {
      for (final raw in [
        'stream-id',
        'stream_id',
        'example-en',
        'vid-id',
        'animeindo-id',
        'en-server',
        'id-server',
        'www-stream-id',
        'stream .id',
        'stream. id',
        'id_cdn',
        'cdn-id',
        'mirror-en',
        'server2-id',
        'id-node',
        'node-en',
        'edge-id',
        'play-en',
        'watch-id',
        'host-en',
        'indo-stream',
        'stream-indo',
        'english-indoserver',
        // Slug with a non-language word, either side of the code.
        'foo-id',
        'en-foo',
        // Unknown slug base is not a locale tag (bare prs still is
        // a plausible code; prs-x vouches for nothing).
        'prs-x',
        // Bare code with a spaced unknown companion is the same
        // host slug with the hyphen taken out; spaced locale
        // (`en us`) is not accepted either — `en-US` is the tag.
        'foo id',
        'vidio en',
        'en us',
        'Indo Server',
      ]) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
      }
    });

    test('provider-shaped labels stay unknown without a provider', () {
      for (final label in [
        'Indo Server HD',
        'English Server',
        'Indo-Server HD',
        'English-Server',
        'Indo Mirror',
        'Server Indonesia',
        'Indonesia Server',
        'English Node',
        'Indo Host',
        'Anime Indo',
        'Indo Provider HD',
        // A separator does not rescue host vocabulary.
        'English - Server',
      ]) {
        expect(_code('', label: label), 'unknown', reason: label);
      }
      // Through the matrix, sidecar-shaped refs included.
      final matrix = _matrix(
        known: {
          'e1': const [
            DetailSubtitleTrackRef(
              lang: 'stream-id',
              label: 'Indo Server HD',
            ),
            DetailSubtitleTrackRef(lang: 'id_cdn', label: 'English Server'),
          ],
        },
      );
      expect(matrix.rowFor('e1')!.languages.map((l) => l.code), ['unknown']);
    });

    test('digit-glued names and codes stay unknown', () {
      for (final raw in [
        'English123',
        'Indo123',
        'English1',
        '123English',
        'indo2',
        'eng1',
        'ina2',
        'id2',
        'en01',
      ]) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
      }
      // Decoration/version tokens next to a name are not glue.
      expect(_code('', label: 'English 1080p'), 'en');
      expect(_code('', label: 'English V2'), 'en');
    });

    test('decorated labels and locale tags still resolve', () {
      final cases = <String, String>{
        'Indonesia (SDH)': 'id',
        'English [CC]': 'en',
        'English (U.S.)': 'en',
        'Bahasa Melayu (SDH)': 'ms',
        'English HD': 'en',
        'Indo HD': 'id',
        'English (US)': 'en',
        'Portuguese (Brazil)': 'pt',
        'British English': 'en',
        // Locale tags are not host slugs.
        'id-ID': 'id',
        'en-US': 'en',
        'zh-TW': 'zh',
        'pt-BR': 'pt',
        'es-419': 'es',
        'zh-Hans': 'zh',
        'ms-MY': 'ms',
        'fil-ph': 'fil',
        'en-US-HD': 'en',
        // Language+decoration and hyphenated phrases are not slugs
        // naming a source.
        'english-sdh': 'en',
        'en-cc': 'en',
        'bahasa-indonesia': 'id',
        'bahasa_melayu': 'ms',
        'bahasa-indonesia-sdh': 'id',
        'bahasa_indonesia': 'id',
        'latin-american': 'es',
        'latin-american-hd': 'es',
        'en_US': 'en',
        'id_ID': 'id',
        'zh_TW': 'zh',
        'english_sdh': 'en',
        'indo_sub': 'id',
        // Decision: a full language name standing as its own phrase
        // before a spaced separator names the language, exactly
        // like `English · IndoServer`; the slug form above does not.
        'English - IndoServer': 'en',
        'Indonesia - IndoServer': 'id',
      };
      for (final entry in cases.entries) {
        expect(
          _code(entry.key),
          entry.value,
          reason: 'lang ${entry.key}',
        );
        expect(
          _code('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
      expect(_code('', label: 'English · IndoServer'), 'en');
    });
  });

  group('re-review fix2 — phone/TV filter reset decision', () {
    // The phone episode tab is private to its screen part-file, so
    // no widget test can pump it without the whole DetailScreen
    // (cubit, ~20 store fakes, an effective source derived inside
    // the screen that a test cannot flip). Phone and TV therefore
    // share this one reset decision; the TV widget tests above pin
    // the wiring, these pin the decision itself for both.
    DetailSubtitleVisit visit() {
      final v = DetailSubtitleVisit()
        ..favouriteCode = 'id'
        ..onlyFavourite = true;
      return v;
    }

    bool reset(
      DetailSubtitleVisit v, {
      bool titleOrSource = false,
      bool category = false,
      bool effectiveSource = false,
      bool season = false,
    }) => v.resetFilterForContextChange(
      titleOrSourceChanged: titleOrSource,
      categoryChanged: category,
      effectiveSourceChanged: effectiveSource,
      seasonChanged: season,
    );

    test('season and effective-source changes reset the filter', () {
      final bySeason = visit();
      expect(reset(bySeason, season: true), isTrue);
      expect(bySeason.onlyFavourite, isFalse);
      expect(bySeason.favouriteCode, 'id');

      final bySource = visit();
      expect(reset(bySource, effectiveSource: true), isTrue);
      expect(bySource.onlyFavourite, isFalse);
      expect(bySource.favouriteCode, 'id');
    });

    test('title/source and category changes reset; no change keeps', () {
      final byTitle = visit();
      expect(reset(byTitle, titleOrSource: true), isTrue);
      expect(byTitle.onlyFavourite, isFalse);

      final byCategory = visit();
      expect(reset(byCategory, category: true), isTrue);
      expect(byCategory.onlyFavourite, isFalse);

      final unchanged = visit();
      expect(reset(unchanged), isFalse);
      expect(unchanged.onlyFavourite, isTrue);
    });

    test('live gate flip (incognito) drops the filter at once', () {
      final v = visit();
      v.sync(identity: 'owner-a:p1', gateOpen: true);
      v.onlyFavourite = true;
      // Incognito/Kids/NSFW flip: the phone tab rebuilds from its
      // notifier listener and syncs with a closed gate.
      v.sync(identity: 'owner-a:p1', gateOpen: false);
      expect(v.onlyFavourite, isFalse);
      // Reopening does not resurrect the filter.
      v.sync(identity: 'owner-a:p1', gateOpen: true);
      expect(v.onlyFavourite, isFalse);
    });
  });

  group('re-review2 fix3 — locale+decoration, host words, dual, native', () {
    List<String> codes(String? lang, {String? label}) =>
        normaliseDetailSubtitleLanguages(lang, label: label)
            .map((l) => l.code)
            .toList();

    test('M1 locale tag + decoration resolves, lang and label', () {
      final cases = <String, String>{
        'en-US (SDH)': 'en',
        'en-GB [CC]': 'en',
        'en-US SDH': 'en',
        'en-US HD': 'en',
        'zh-TW (SDH)': 'zh',
        'zh-CN [CC]': 'zh',
        'zh-Hans (SDH)': 'zh',
        'zh-Hant [CC]': 'zh',
        'fil-PH (SDH)': 'fil',
        'ja-JP (SDH)': 'ja',
        'ms-MY (SDH)': 'ms',
        'en (US)': 'en',
        'zh (TW)': 'zh',
        // Same class, extra-table two-letter base: no canonical
        // token path exists for `ms`, decoration or parentheses.
        'ms (MY)': 'ms',
        'fil (PH)': 'fil',
        'latin-american (SDH)': 'es',
        'SDH en-US': 'en',
        'en_US (SDH)': 'en',
      };
      for (final entry in cases.entries) {
        expect(_code(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          _code('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
        // Exactly one language: the region/script segment is not
        // read as a second language (ms-MY is not Malay+Burmese).
        expect(codes(entry.key), [entry.value], reason: 'plural ${entry.key}');
      }
      // Decoration stripping does not launder a foreign companion
      // or a host slug, and spaced locale stays unaccepted.
      for (final raw in [
        'en-US (foo)',
        'en-US blah',
        'en (foo)',
        'foo (ID)',
        'en us',
        'foo id SDH',
        'stream-id (SDH)',
        'English Server HD',
      ]) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
      }
    });

    test('M2 distant/standalone host words stay unknown', () {
      for (final raw in [
        'English Hub',
        'Indo Hub',
        'Indonesia Hub',
        'Hub English',
        'English Files',
        'English File',
        'English Storage',
        'English Network',
        'English Upload',
        'English Drive',
        'English Cache',
        'English Delivery',
        'English Broadcast',
        'English Box',
        'English Tube',
        'English Zone',
        'English Vault',
        'Indo Files',
        // Plurals are the same host vocabulary.
        'English Hubs',
        'English Networks',
        'English Boxes',
        'English Vaults',
        'Indo Drives',
        // Standalone: not a language, not a favourite.
        'hub',
        'net',
        'box',
      ]) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
      }
      for (final raw in ['hub', 'net', 'box']) {
        expect(
          detailSubtitleLanguageForCode(raw),
          isNull,
          reason: 'favourite $raw',
        );
      }
      // Through the matrix, sidecar-shaped refs included.
      final matrix = _matrix(
        known: {
          'e1': const [
            DetailSubtitleTrackRef(lang: 'English Hub'),
            DetailSubtitleTrackRef(lang: '', label: 'Indo Files'),
          ],
        },
      );
      expect(matrix.rowFor('e1')!.languages.map((l) => l.code), ['unknown']);
    });

    test('L1 dual-language track contributes both languages', () {
      expect(codes('en-id'), ['en', 'id']);
      expect(codes('id-en'), ['id', 'en']);
      expect(codes('en/id'), ['en', 'id']);
      expect(codes('English/Indonesian'), ['en', 'id']);
      expect(codes('', label: 'en-id'), ['en', 'id']);
      expect(codes('', label: 'English/Indonesian'), ['en', 'id']);
      expect(codes('und', label: 'en/id'), ['en', 'id']);
      // Singular reading is the first-listed (primary) language.
      expect(_code('en-id'), 'en');
      expect(_code('id-en'), 'id');
      // Lang still wins over label; a dual lang is not diluted.
      expect(codes('en-id', label: 'Japanese'), ['en', 'id']);
      expect(codes('ja', label: 'English/Indonesian'), ['ja']);
      // Capitalised region = locale tag, single language; an
      // unnamed region code never becomes a second language.
      expect(codes('en-ID'), ['en']);
      expect(codes('ms-MY'), ['ms']);
      expect(codes('pt-BR'), ['pt']);
      expect(codes('pt-br'), ['pt']);
      expect(codes('en-US'), ['en']);
      expect(codes('zh-TW'), ['zh']);
      // Name phrases do not split on their own hyphen.
      expect(codes('latin-american'), ['es']);
      expect(codes('bahasa-indonesia'), ['id']);
      // A host side kills the pair; invented sides vouch nothing.
      for (final raw in ['English/Server', 'en/server', 'English/Hub', 'and/or']) {
        expect(codes(raw), ['unknown'], reason: raw);
      }
      // Matrix: one dual track fills both chips, summary counts
      // both, and the favourite filter keeps the episode for id.
      final matrix = _matrix(
        favourite: 'id',
        known: {
          'e1': const [DetailSubtitleTrackRef(lang: 'en-id')],
          'e2': const [DetailSubtitleTrackRef(lang: 'eng')],
        },
      );
      expect(matrix.rowFor('e1')!.languages.map((l) => l.code), ['id', 'en']);
      expect(matrix.rowFor('e1')!.hasLanguage('id'), isTrue);
      expect(matrix.favouriteCount, 1);
      expect(
        matrix.summary.map((e) => '${e.language.code}:${e.episodeCount}'),
        ['id:1', 'en:2'],
      );
    });

    test('L2 native Chinese names resolve, glued inventions do not', () {
      for (final raw in ['中文 (SDH)', '中文 [CC]', '简体中文', '繁體中文']) {
        expect(_code(raw), 'zh', reason: 'lang $raw');
        expect(_code('', label: raw), 'zh', reason: 'label $raw');
      }
      for (final raw in ['中文服务器', '假中文', '简体中文服务器']) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
      }
    });

    test('regression: old mandatory tables, compact', () {
      for (final raw in [
        'stream-id',
        'foo-id',
        'en-foo',
        'English Server',
        'Indo Server HD',
        'English123',
        'id2',
        'en us',
        'prs-x',
        'stream.id',
        'IndoServer HD',
      ]) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
      }
      final cases = <String, String>{
        'English (SDH)': 'en',
        'Indonesia (SDH)': 'id',
        'en-US': 'en',
        'pt-BR': 'pt',
        'latin-american': 'es',
        'bahasa-indonesia': 'id',
        'English - IndoServer': 'en',
        'prs': 'prs',
        'yue': 'zh',
      };
      for (final entry in cases.entries) {
        expect(_code(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          _code('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    });
  });

  group('re-review3 fix4 — plural host veto, multi separators', () {
    List<String> codes(String? lang, {String? label}) =>
        normaliseDetailSubtitleLanguages(lang, label: label)
            .map((l) => l.code)
            .toList();

    test('M plural/numbered old host words stay unknown', () {
      // Every old host word, pluralised: the singular stem veto
      // (s/es/ies, digits either end) covers the whole table,
      // not a plural patch list.
      for (final plural in [
        'Servers', 'Streams', 'Mirrors', 'Videos', 'Hosts',
        'Players', 'Domains', 'Sites', 'Links', 'Clouds',
        'Downloads', 'Sources', 'Providers', 'Portals',
        'Gateways', 'Proxies', 'Relays', 'Backups', 'Apps',
        'Embeds', 'Nodes', 'Edges', 'Websites', 'APIs', 'CDNs',
        'TVs', 'Origins', 'Upstreams', 'Streamings', 'Hostings',
        'Medias',
        // Junk plurals stem to junk the same way; the decoration
        // whitelist is exact (`subs` passes below, `dubs`/`hds`
        // do not).
        'Audios', 'Others', 'Unknowns', 'Multis', 'Dubs', 'HDs',
      ]) {
        for (final raw in ['English $plural', plural]) {
          expect(_code(raw), 'unknown', reason: 'lang $raw');
          expect(_code('', label: raw), 'unknown', reason: 'label $raw');
        }
        expect(
          detailSubtitleLanguageForCode(plural.toLowerCase()),
          isNull,
          reason: 'favourite $plural',
        );
      }
      for (final raw in [
        'Servers English',
        'Indonesian Servers',
        'Latin American Servers',
        'English (SDH) Servers',
        'English/Indonesian Servers',
        'English Servers2',
        'English 2Servers',
        'English 2Servers2',
        'English Server2s',
        'tvs',
        'TVs',
      ]) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
        expect(codes(raw), ['unknown'], reason: 'plural $raw');
      }
      expect(detailSubtitleLanguageForCode('tvs'), isNull);
      // Through the matrix, sidecar-shaped refs included.
      final matrix = _matrix(
        known: {
          'e1': const [
            DetailSubtitleTrackRef(lang: 'English Servers'),
            DetailSubtitleTrackRef(lang: '', label: 'Indonesian Servers'),
          ],
        },
      );
      expect(matrix.rowFor('e1')!.languages.map((l) => l.code), ['unknown']);
    });

    test('regression: legit s-ending labels still resolve', () {
      // Singularisation only feeds the veto lookup: names and
      // companions ending in `s` whose stem is in neither veto
      // table survive, exact decoration spellings included.
      final cases = <String, String>{
        'Bahasa Indonesia': 'id',
        'Bahasa Melayu (SDH)': 'ms',
        'Nederlands': 'nl',
        'Français': 'fr',
        'Português': 'pt',
        'English Subs': 'en',
        'English Subtitles': 'en',
        'English Series': 'en',
        'English Movies': 'en',
        'English Glass': 'en',
        'English (SDH)': 'en',
        'Indonesia (SDH)': 'id',
        'en-US': 'en',
        'pt-BR': 'pt',
        'latin-american': 'es',
        'bahasa-indonesia': 'id',
        'English - IndoServer': 'en',
        'prs': 'prs',
        'es': 'es',
        'ms': 'ms',
        'yue': 'zh',
      };
      for (final entry in cases.entries) {
        expect(_code(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          _code('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
      for (final raw in ['es', 'ms', 'prs']) {
        expect(detailSubtitleLanguageForCode(raw)?.code, raw, reason: raw);
      }
      for (final raw in [
        'stream-id',
        'foo-id',
        'en-foo',
        'English Server',
        'English123',
        'id2',
        'en us',
        'prs-x',
        'stream.id',
      ]) {
        expect(_code(raw), 'unknown', reason: 'lang $raw');
        expect(_code('', label: raw), 'unknown', reason: 'label $raw');
      }
    });

    test('L multi separators contribute every language', () {
      expect(codes('en+id'), ['en', 'id']);
      expect(codes('English + Indonesian'), ['en', 'id']);
      expect(codes('English+Indonesian'), ['en', 'id']);
      expect(codes('English, Indonesian'), ['en', 'id']);
      expect(codes('en, id'), ['en', 'id']);
      expect(codes('en,id'), ['en', 'id']);
      expect(codes('en-id-ja'), ['en', 'id', 'ja']);
      expect(codes('English-Indonesian-Japanese'), ['en', 'id', 'ja']);
      expect(codes('en+id+ja'), ['en', 'id', 'ja']);
      expect(codes('English, Indonesian, Japanese'), ['en', 'id', 'ja']);
      expect(codes('English - Indonesian'), ['en', 'id']);
      expect(codes('en - id'), ['en', 'id']);
      expect(codes('', label: 'English + Indonesian'), ['en', 'id']);
      expect(codes('', label: 'en, id'), ['en', 'id']);
      expect(codes('', label: 'en-id-ja'), ['en', 'id', 'ja']);
      // Locale tags and name phrases stay single; a host side
      // still kills the whole claim.
      expect(codes('en-ID'), ['en']);
      expect(codes('en-ID-ja'), ['en']);
      expect(codes('ms-MY'), ['ms']);
      expect(codes('pt-BR'), ['pt']);
      expect(codes('zh-Hans-CN'), ['zh']);
      expect(codes('latin-american'), ['es']);
      expect(codes('bahasa-indonesia'), ['id']);
      expect(codes('English - IndoServer'), ['en']);
      for (final raw in [
        'English/Server',
        'English + Server',
        'English, Servers',
        'en+servers',
        'English-Indonesian-Servers',
        'English - Server',
      ]) {
        expect(codes(raw), ['unknown'], reason: raw);
      }
      // Matrix: one multi track fills every chip it claims.
      final matrix = _matrix(
        favourite: 'id',
        known: {
          'e1': const [DetailSubtitleTrackRef(lang: 'en+id')],
          'e2': const [
            DetailSubtitleTrackRef(lang: '', label: 'English, Indonesian'),
          ],
        },
      );
      expect(matrix.rowFor('e1')!.languages.map((l) => l.code), ['id', 'en']);
      expect(matrix.rowFor('e2')!.languages.map((l) => l.code), ['id', 'en']);
      expect(matrix.favouriteCount, 2);
    });
  });

  group('re-review4 fix5 — locale region/script unit, separators', () {
    List<String> codes(String? lang, {String? label}) =>
        normaliseDetailSubtitleLanguages(lang, label: label)
            .map((l) => l.code)
            .toList();

    test('M locale unit in hyphen chain: region/script never second', () {
      final cases = <String, List<String>>{
        'en-CA-Japanese': ['en', 'ja'],
        'ms-MY-English': ['ms', 'en'],
        'en-IN-Japanese': ['en', 'ja'],
        'fr-CA-English': ['fr', 'en'],
        'English-ms-MY': ['en', 'ms'],
        'English-en-CA': ['en'],
        'pt-BR-English': ['pt', 'en'],
        'en-GB-English': ['en'],
        'zh-Hans-English': ['zh', 'en'],
        'en-US-Indonesian': ['en', 'id'],
        'ja-JP-English': ['ja', 'en'],
        // Same unit rule, script+region and numeric region.
        'zh-Hans-CN-English': ['zh', 'en'],
        'sr-Latn-English': ['sr', 'en'],
        'es-419-English': ['es', 'en'],
        // Region after a name is a region, not Catalan/Burmese.
        'English-CA': ['en'],
        'French-CA': ['fr'],
        'Malay-MY': ['ms'],
      };
      for (final entry in cases.entries) {
        expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          codes('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    });

    test('M locale unit beside strong separator, raw case intact', () {
      final cases = <String, List<String>>{
        'en-CA+Japanese': ['en', 'ja'],
        'en-ID+Japanese': ['en', 'ja'],
        'en-ID, Japanese': ['en', 'ja'],
        'ms-MY, en': ['ms', 'en'],
        'English+ms-MY': ['en', 'ms'],
        'zh-Hans+en': ['zh', 'en'],
        'en-CA/Japanese': ['en', 'ja'],
      };
      for (final entry in cases.entries) {
        expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          codes('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    });

    test('M matrix: favourite ca does not pass en-CA-Japanese', () {
      final matrix = _matrix(
        favourite: 'ca',
        known: {
          'e1': const [DetailSubtitleTrackRef(lang: 'en-CA-Japanese')],
          'e2': const [DetailSubtitleTrackRef(lang: 'en-CA')],
        },
      );
      expect(matrix.rowFor('e1')!.languages.map((l) => l.code), [
        'en',
        'ja',
      ]);
      expect(matrix.rowFor('e1')!.hasLanguage('ca'), isFalse);
      expect(matrix.rowFor('e1')!.hasLanguage('en'), isTrue);
      expect(matrix.rowFor('e1')!.hasLanguage('ja'), isTrue);
      expect(matrix.favouriteCount, 0);
      expect(
        matrix.summary.map((e) => '${e.language.code}:${e.episodeCount}'),
        ['en:2', 'ja:1'],
      );
    });

    test('L separators ; | & en/em dash and SDH hyphen segment', () {
      final cases = <String, List<String>>{
        'en;id': ['en', 'id'],
        'en|id': ['en', 'id'],
        'en&id': ['en', 'id'],
        'English & Indonesian': ['en', 'id'],
        'English; Indonesian': ['en', 'id'],
        'English | Indonesian': ['en', 'id'],
        'English – Indonesian': ['en', 'id'],
        'English—Indonesian': ['en', 'id'],
        'en;id;ja': ['en', 'id', 'ja'],
        'en|id|ja': ['en', 'id', 'ja'],
        'English & Indonesian & Japanese': ['en', 'id', 'ja'],
        'en;id+ja': ['en', 'id', 'ja'],
        'en-SDH-id': ['en', 'id'],
        'English-SDH-Indonesian': ['en', 'id'],
      };
      for (final entry in cases.entries) {
        expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          codes('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    });

    test('guard host/locale + regression plural/decoration/hub/zh', () {
      for (final raw in [
        'English/Server',
        'English;Server',
        'English & Server',
        'en;server',
        'English - Server',
        'English Servers',
        'English Hub',
      ]) {
        expect(codes(raw), ['unknown'], reason: 'lang $raw');
        expect(codes('', label: raw), ['unknown'], reason: 'label $raw');
      }
      final cases = <String, List<String>>{
        'en-ID': ['en'],
        'en-ID-ja': ['en'],
        'English - IndoServer': ['en'],
        'en-US (SDH)': ['en'],
        'zh-Hans (SDH)': ['zh'],
        '简体中文': ['zh'],
        '中文 (SDH)': ['zh'],
        'latin-american': ['es'],
        'bahasa-indonesia': ['id'],
        'pt-br': ['pt'],
        'en-id-ja': ['en', 'id', 'ja'],
        'English+Indonesian': ['en', 'id'],
      };
      for (final entry in cases.entries) {
        expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          codes('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    });
  });

  group('re-review5 fix6 — region never replaces locale base', () {
    List<String> codes(String? lang, {String? label, String? provider}) =>
        normaliseDetailSubtitleLanguages(
          lang,
          label: label,
          providerName: provider,
        ).map((l) => l.code).toList();

    void table(Map<String, List<String>> cases) {
      for (final entry in cases.entries) {
        expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          codes('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    }

    test('M canonical region does not replace the base, single', () {
      // Every region here is itself a canonical-table language
      // listed before (or instead of) the base: token matching
      // returned the region for all of these. The base is the
      // claim; the region only says where that language is from.
      table({
        'ca-ES': ['ca'],
        'eu-ES': ['eu'],
        'gl-ES': ['gl'],
        'ar-ES': ['ar'],
        'ro-ES': ['ro'],
        'ms-ID': ['ms'],
        'fil-ID': ['fil'],
        'nl-ID': ['nl'],
        'uk-PL': ['uk'],
        'uk-RU': ['uk'],
        'my-TH': ['my'],
        'lo-TH': ['lo'],
        'ms-TH': ['ms'],
        'da-DE': ['da'],
        'cs-DE': ['cs'],
        'id-DE': ['id'],
        'id-ES': ['id'],
        'sl-IT': ['sl'],
        'eu-FR': ['eu'],
        'ca-FR': ['ca'],
        'gl-PT': ['gl'],
        'pl-NL': ['pl'],
        'ms-BN': ['ms'],
        'pt-AR': ['pt'],
        // Underscore, parenthesised and decorated unit shapes.
        'ca_ES': ['ca'],
        'ms_ID': ['ms'],
        'ca (ES)': ['ca'],
        'ms (ID)': ['ms'],
        'ca-ES (SDH)': ['ca'],
        'ms-ID [CC]': ['ms'],
        'sr-Latn-DE': ['sr'],
        // Same class with a name base.
        'Catalan-ES': ['ca'],
        'Malay-ID': ['ms'],
        'Catalan (ES)': ['ca'],
        'Malay (Indonesia)': ['ms'],
        'ca (Spain)': ['ca'],
      });
    });

    test('M locale unit in multi spelling resolves its base', () {
      table({
        'ca-ES-English': ['ca', 'en'],
        'ms-ID, English': ['ms', 'en'],
        'ms_ID-English': ['ms', 'en'],
        'ca-ES+English': ['ca', 'en'],
        'ms-ID+English': ['ms', 'en'],
        'sr-Latn-DE+English': ['sr', 'en'],
      });
    });

    test('M matrix favourite both directions: base passes, region not', () {
      final known = {
        'e1': const [DetailSubtitleTrackRef(lang: 'ca-ES-English')],
        'e2': const [DetailSubtitleTrackRef(lang: 'ms_ID-English')],
        'e3': const [DetailSubtitleTrackRef(lang: 'ms-ID, English')],
      };
      final caFav = _matrix(favourite: 'ca', known: known);
      expect(caFav.rowFor('e1')!.languages.map((l) => l.code), ['ca', 'en']);
      expect(caFav.rowFor('e1')!.hasLanguage('ca'), isTrue);
      expect(caFav.rowFor('e1')!.hasLanguage('es'), isFalse);
      expect(caFav.favouriteCount, 1);
      final esFav = _matrix(favourite: 'es', known: known);
      expect(esFav.rowFor('e1')!.hasLanguage('es'), isFalse);
      expect(esFav.favouriteCount, 0);
      final msFav = _matrix(favourite: 'ms', known: known);
      expect(msFav.rowFor('e2')!.languages.map((l) => l.code), ['ms', 'en']);
      expect(msFav.rowFor('e3')!.hasLanguage('ms'), isTrue);
      expect(msFav.favouriteCount, 2);
      final idFav = _matrix(favourite: 'id', known: known);
      expect(idFav.rowFor('e2')!.hasLanguage('id'), isFalse);
      expect(idFav.rowFor('e3')!.hasLanguage('id'), isFalse);
      expect(idFav.favouriteCount, 0);
      expect(
        msFav.summary.map((e) => '${e.language.code}:${e.episodeCount}'),
        ['ms:2', 'ca:1', 'en:3'],
      );
    });

    test('L1 hyphenated name phrase beside a separator is multi', () {
      table({
        'latin-american+en': ['es', 'en'],
        'latin-american;ja': ['es', 'ja'],
        'latin-american+en-CA': ['es', 'en'],
        'latin-american': ['es'],
      });
    });

    test('L2 provider echo segment does not veto the own claim', () {
      expect(
        codes('', label: 'English - IndoServer', provider: 'IndoServer'),
        ['en'],
      );
      expect(
        codes('', label: 'en-CA - IndoServer', provider: 'IndoServer'),
        ['en'],
      );
      // A locale unit beside an unknown companion claims its base
      // even without provider context, like a full name does.
      table({
        'en-CA - IndoServer': ['en'],
        'ca-ES - Foo': ['ca'],
        'English - IndoServer': ['en'],
      });
      // Glued echo and host companions stay vetoed.
      for (final raw in ['IndoServer', 'IndoServer HD', 'English IndoServer']) {
        expect(
          codes('', label: raw, provider: 'IndoServer'),
          ['unknown'],
          reason: 'label+provider $raw',
        );
      }
      table({
        'English - Server': ['unknown'],
        'en-CA - Server': ['unknown'],
        'en - IndoServer': ['unknown'],
      });
    });

    test('L3 name/code + parenthesised region beside a separator', () {
      table({
        'English (US) + Spanish (ES)': ['en', 'es'],
        'Portuguese (BR)+English': ['pt', 'en'],
        'Japanese (Japan)+English': ['ja', 'en'],
        'en (Canada)+Japanese': ['en', 'ja'],
        '(en-CA)+Japanese': ['en', 'ja'],
        'English (US)': ['en'],
        'en (Canada)': ['en'],
        'en (canada)': ['en'],
        '(en-CA)': ['en'],
        // A lowercase unknown parenthesis is not a region.
        'en (foo)': ['unknown'],
        'foo (ID)': ['unknown'],
        'en-US (foo)': ['unknown'],
      });
    });

    test('L4 uppercase CODE-REGION after a name is a locale unit', () {
      table({
        'Japanese-EN-CA': ['ja', 'en'],
        'English-JA-JP': ['en', 'ja'],
        'Indonesian-MS-MY': ['id', 'ms'],
        // Ambiguity, locked: a SINGLE uppercase segment after a
        // name is its region, not a second language. Only the
        // two-segment CODE-REGION shape above reads as a unit.
        'Japanese-EN': ['ja'],
        'English-JA': ['en'],
        'Indonesian-MS': ['id'],
      });
    });

    test('guard old tables stay intact', () {
      table({
        'en-CA-Japanese': ['en', 'ja'],
        'English/Server': ['unknown'],
        'en-ID': ['en'],
        'en-ID-ja': ['en'],
        'English Servers': ['unknown'],
        'English Hub': ['unknown'],
        '简体中文': ['zh'],
        '中文 (SDH)': ['zh'],
        'en-US (SDH)': ['en'],
        'zh-Hans (SDH)': ['zh'],
        'pt-br': ['pt'],
        'en-id-ja': ['en', 'id', 'ja'],
        'stream-id': ['unknown'],
        'foo-ID': ['unknown'],
        'en-foo': ['unknown'],
      });
    });
  });

  group('re-review6 fix7 — provider echo, space companion, BCP47 tail', () {
    List<String> codes(String? lang, {String? label, String? provider}) =>
        normaliseDetailSubtitleLanguages(
          lang,
          label: label,
          providerName: provider,
        ).map((l) => l.code).toList();

    void table(Map<String, List<String>> cases) {
      for (final entry in cases.entries) {
        expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          codes('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    }

    test('HIGH provider echo never splits the locale unit', () {
      // Removing the echo segment used to split the unit at its
      // internal hyphen and rejoin with a spaced dash, so
      // `ca-ES - IndoServer` became `ca - ES`: the region then
      // replaced the base (es/id/pl/de/...) or vetoed it to
      // unknown (es-MX, de-AT, ja-JP, ...). The unit is never
      // split and the original separator is preserved, so the
      // base survives in every separator shape.
      const units = {
        'ca-ES': 'ca',
        'ms-ID': 'ms',
        'uk-PL': 'uk',
        'da-DE': 'da',
        'id-ES': 'id',
        'eu-ES': 'eu',
        'gl-ES': 'gl',
        'fil-ID': 'fil',
        'my-TH': 'my',
        'sl-IT': 'sl',
        'pl-NL': 'pl',
        'pt-AR': 'pt',
        'es-MX': 'es',
        'de-AT': 'de',
        'ja-JP': 'ja',
        'zh-TW': 'zh',
        'ar-EG': 'ar',
        'vi-VN': 'vi',
        'sv-FI': 'sv',
        'sr-Latn-DE': 'sr',
        'en-CA': 'en',
      };
      for (final entry in units.entries) {
        final unit = entry.key;
        final base = [entry.value];
        expect(
          codes('$unit - IndoServer', provider: 'IndoServer'),
          base,
          reason: 'lang echo $unit',
        );
        expect(
          codes('', label: '$unit - IndoServer', provider: 'IndoServer'),
          base,
          reason: 'label echo $unit',
        );
        expect(
          codes('$unit-IndoServer', provider: 'IndoServer'),
          base,
          reason: 'glued echo $unit',
        );
        expect(
          codes('$unit/IndoServer', provider: 'IndoServer'),
          base,
          reason: 'slash echo $unit',
        );
        expect(
          codes('IndoServer - $unit', provider: 'IndoServer'),
          base,
          reason: 'echo first $unit',
        );
      }
      // Phrase hyphens survive echo removal too.
      expect(
        codes('latin-american - IndoServer', provider: 'IndoServer'),
        ['es'],
      );
      expect(
        codes('bahasa-indonesia - IndoServer', provider: 'IndoServer'),
        ['id'],
      );
      expect(
        codes('English - Indo - Server', provider: 'IndoServer'),
        ['en'],
      );
    });

    test('HIGH matrix favourite: echo base passes, region does not', () {
      final known = {
        'e1': const [
          DetailSubtitleTrackRef(
            lang: 'ca-ES - IndoServer',
            providerName: 'IndoServer',
          ),
        ],
        'e2': const [
          DetailSubtitleTrackRef(
            lang: '',
            label: 'ms-ID - IndoServer',
            providerName: 'IndoServer',
          ),
        ],
        'e3': const [
          DetailSubtitleTrackRef(
            lang: 'es-MX - IndoServer',
            providerName: 'IndoServer',
          ),
        ],
      };
      final caFav = _matrix(favourite: 'ca', known: known);
      expect(caFav.rowFor('e1')!.languages.map((l) => l.code), ['ca']);
      expect(caFav.favouriteCount, 1);
      final esFav = _matrix(favourite: 'es', known: known);
      expect(esFav.rowFor('e1')!.hasLanguage('es'), isFalse);
      // Only the real Spanish track (e3) counts for es.
      expect(esFav.favouriteCount, 1);
      final msFav = _matrix(favourite: 'ms', known: known);
      expect(msFav.rowFor('e2')!.languages.map((l) => l.code), ['ms']);
      expect(msFav.favouriteCount, 1);
      final idFav = _matrix(favourite: 'id', known: known);
      expect(idFav.rowFor('e2')!.hasLanguage('id'), isFalse);
      expect(idFav.favouriteCount, 0);
    });

    test('MEDIUM space/bracket companion beside a locale unit is multi', () {
      table({
        'ms-ID English': ['ms', 'en'],
        'ca-ES English': ['ca', 'en'],
        '[ca-ES] English': ['ca', 'en'],
        '(ca-ES) English': ['ca', 'en'],
        'en-CA Japanese': ['en', 'ja'],
        'ja-JP English': ['ja', 'en'],
        'ca-ES Japanese': ['ca', 'ja'],
        'ca-ES [English]': ['ca', 'en'],
        'ca-ES (English)': ['ca', 'en'],
        'English ms-ID': ['en', 'ms'],
        'English [ca-ES]': ['en', 'ca'],
        '[English] ca-ES': ['en', 'ca'],
        '(English) ca-ES': ['en', 'ca'],
        'ms-ID [English] (SDH)': ['ms', 'en'],
        'ca-ES English (SDH)': ['ca', 'en'],
        'English (US) Japanese': ['en', 'ja'],
        'ca-ES[English]': ['ca', 'en'],
        '[ca-ES]English': ['ca', 'en'],
        // The region is never invented as a language: ca-ES
        // beside English is Catalan+English, never Spanish.
        'ca-ES English Japanese': ['ca', 'en', 'ja'],
      });
    });

    test('LOW name-region, ISO639-3 base and BCP47 tail claim the base', () {
      table({
        'Spanish-MX': ['es'],
        'German-AT': ['de'],
        'English-US': ['en'],
        'Japanese-JP': ['ja'],
        'Ukrainian-UA': ['uk'],
        'Filipino-PH': ['fil'],
        'Danish-DK': ['da'],
        'prs-AF': ['prs'],
        'nan-TW': ['nan'],
        'hak-TW': ['hak'],
        'ca-valencia': ['ca'],
        'sl-rozaj': ['sl'],
        'en-US-x-private': ['en'],
        'es-ES-u-co-trad': ['es'],
        'ca-valencia-English': ['ca', 'en'],
        'en-US-x-private+Japanese': ['en', 'ja'],
        'es-ES-u-co-trad+English': ['es', 'en'],
        'Spanish-MX+English': ['es', 'en'],
        'Spanish-MX-English': ['es', 'en'],
        'de-1996': ['de'],
        'Catalan-valencia': ['ca'],
      });
    });

    test('guard old tables stay intact', () {
      table({
        'English - IndoServer': ['en'],
        'en-CA-Japanese': ['en', 'ja'],
        'English/Server': ['unknown'],
        'en-ID': ['en'],
        'English Servers': ['unknown'],
        'English Hub': ['unknown'],
        'stream-id': ['unknown'],
        'foo-ID': ['unknown'],
        'en-foo': ['unknown'],
        'prs-x': ['unknown'],
        'en-foobar': ['unknown'],
        'foo-valencia': ['unknown'],
        'English - Server': ['unknown'],
        'en-CA - Server': ['unknown'],
        'english-indoserver': ['unknown'],
        'Japanese-EN': ['ja'],
        'pt-br': ['pt'],
        'en-id-ja': ['en', 'id', 'ja'],
        'en (foo)': ['unknown'],
        'foo (ID)': ['unknown'],
        'en-US blah': ['unknown'],
        'en us': ['unknown'],
        'ca-ES Foo': ['unknown'],
        'Bahasa Melayu': ['ms'],
        'Bahasa Indonesia': ['id'],
        'Latin American': ['es'],
        'English (SDH)': ['en'],
        'SDH en-US': ['en'],
        'ca-ES - Foo': ['ca'],
        'ca-ES - English': ['ca', 'en'],
      });
      // Glued echo still vetoed with provider context.
      for (final raw in ['IndoServer', 'IndoServer HD', 'English IndoServer']) {
        expect(
          codes('', label: raw, provider: 'IndoServer'),
          ['unknown'],
          reason: 'label+provider $raw',
        );
      }
    });
  });

  group('re-review7 fix8 — echo + companion in one segment', () {
    List<String> codes(String? lang, {String? label, String? provider}) =>
        normaliseDetailSubtitleLanguages(
          lang,
          label: label,
          providerName: provider,
        ).map((l) => l.code).toList();

    // Every case carries the provider context the echo needs,
    // in both the lang and the label spelling.
    void table(Map<String, List<String>> cases) {
      for (final entry in cases.entries) {
        expect(
          codes(entry.key, provider: 'IndoServer'),
          entry.value,
          reason: 'lang ${entry.key}',
        );
        expect(
          codes('', label: entry.key, provider: 'IndoServer'),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    }

    test('MEDIUM echo + vouched companion in one segment is multi', () {
      // The companion used to be lost (`ca-ES - IndoServer
      // English` claimed only ca, the locale-unit reduction
      // dropping the whole segment) or veto the claim
      // (`ca-ES English - IndoServer Japanese`, the glued
      // `ca-ES-IndoServer English`). Stripping only the echo
      // token and keeping the companion with its original
      // separator claims base + companion in every shape.
      table({
        'ca-ES - IndoServer English': ['ca', 'en'],
        'ca-ES - IndoServer Japanese': ['ca', 'ja'],
        'ca-ES - IndoServer (English)': ['ca', 'en'],
        'ca-ES - IndoServer [English]': ['ca', 'en'],
        'ca-ES/IndoServer English': ['ca', 'en'],
        'ca-ES | IndoServer English': ['ca', 'en'],
        'ms-ID - IndoServer English': ['ms', 'en'],
        'sr-Latn-DE - IndoServer English': ['sr', 'en'],
        'prs-AF - IndoServer English': ['prs', 'en'],
        'ca-valencia - IndoServer English': ['ca', 'en'],
        'Spanish-MX - IndoServer English': ['es', 'en'],
        'en-US-x-private - IndoServer Japanese': ['en', 'ja'],
        'ca-ES-IndoServer English': ['ca', 'en'],
        'ca-ES-IndoServer (English)': ['ca', 'en'],
        'ca-ES-IndoServer [English]': ['ca', 'en'],
        'ca-ES English - IndoServer Japanese': ['ca', 'en', 'ja'],
        // Segment ends with the echo, and echo-first segment.
        'ca-ES - English IndoServer': ['ca', 'en'],
        'English IndoServer - ca-ES': ['en', 'ca'],
        'IndoServer English - ca-ES': ['en', 'ca'],
        // Companion vouches as multi, unit, code, phrase,
        // region unit and native name alike.
        'ca-ES - IndoServer English Japanese': ['ca', 'en', 'ja'],
        'ca-ES - IndoServer ms-ID': ['ca', 'ms'],
        'ca-ES - IndoServer en': ['ca', 'en'],
        'ca-ES - IndoServer Latin American': ['ca', 'es'],
        'ca-ES - IndoServer ms (MY)': ['ca', 'ms'],
        'ca-ES - IndoServer 简体中文': ['ca', 'zh'],
        // Spaced echo spelling, decoration and bracketed echo.
        'ca-ES - Indo Server English': ['ca', 'en'],
        'ca-ES - IndoServer HD English': ['ca', 'en'],
        'ca-ES - HD IndoServer English': ['ca', 'en'],
        'ca-ES - [IndoServer] English': ['ca', 'en'],
        'ca-ES - English [IndoServer]': ['ca', 'en'],
        'ca-ES - IndoServer(English)': ['ca', 'en'],
        'ca-ES - (English)IndoServer': ['ca', 'en'],
      });
    });

    test('LOW doubled echo removal iterates until stable', () {
      table({
        'ca-ES English - IndoServer - IndoServer': ['ca', 'en'],
        'ca-ES English - IndoServer/IndoServer': ['ca', 'en'],
        'ca-ES - IndoServer - IndoServer English': ['ca', 'en'],
        'ca-ES - IndoServer English - IndoServer': ['ca', 'en'],
        'ca-ES - IndoServer IndoServer English': ['ca', 'en'],
        'ca-ES - IndoServer English IndoServer': ['ca', 'en'],
      });
    });

    test('unvouched companion is never laundered by stripping', () {
      table({
        'ca-ES Foo - IndoServer': ['unknown'],
        'ca-ES English Hub - IndoServer': ['unknown'],
        'ca-ES Servers - IndoServer': ['unknown'],
        'English Hub - IndoServer': ['unknown'],
        'English Servers - IndoServer': ['unknown'],
        'ca-ES - IndoServer English Hub': ['unknown'],
        'ca-ES - IndoServer Servers': ['unknown'],
        // A locale unit beside an unknown non-host companion
        // still claims only its base, exactly like
        // `ca-ES - Foo`: the companion earns nothing.
        'ca-ES - IndoServer Foo': ['ca'],
        'ca-ES - IndoServer English Foo': ['ca'],
        // Echo glued by spaces with no separator delimiting
        // its segment stays vetoed, unit/phrase hyphens
        // included: they are internal, not separators.
        'IndoServer ca-ES English': ['unknown'],
        'IndoServer latin-american English': ['unknown'],
        'IndoServer Spanish-MX English': ['unknown'],
        'ca-ES English IndoServer': ['unknown'],
        'English IndoServer': ['unknown'],
        'IndoServer English': ['unknown'],
        'IndoServer': ['unknown'],
      });
      // Without provider context the echo name is not stripped:
      // the segment is an unknown companion, not a claim.
      expect(codes('ca-ES - IndoServer English'), ['ca']);
    });

    test('matrix favourite: base + companion pass, region does not', () {
      final known = {
        'e1': const [
          DetailSubtitleTrackRef(
            lang: 'ca-ES - IndoServer English',
            providerName: 'IndoServer',
          ),
        ],
        'e2': const [
          DetailSubtitleTrackRef(
            lang: '',
            label: 'ms-ID - IndoServer English',
            providerName: 'IndoServer',
          ),
        ],
        'e3': const [
          DetailSubtitleTrackRef(
            lang: 'ca-ES English - IndoServer - IndoServer',
            providerName: 'IndoServer',
          ),
        ],
      };
      final caFav = _matrix(favourite: 'ca', known: known);
      expect(caFav.rowFor('e1')!.hasLanguage('ca'), isTrue);
      expect(caFav.rowFor('e1')!.hasLanguage('en'), isTrue);
      expect(caFav.favouriteCount, 2);
      final enFav = _matrix(favourite: 'en', known: known);
      expect(enFav.favouriteCount, 3);
      // The region ES is never a language: no Spanish track.
      final esFav = _matrix(favourite: 'es', known: known);
      expect(esFav.rowFor('e1')!.hasLanguage('es'), isFalse);
      expect(esFav.favouriteCount, 0);
      final msFav = _matrix(favourite: 'ms', known: known);
      expect(msFav.favouriteCount, 1);
      final idFav = _matrix(favourite: 'id', known: known);
      expect(idFav.rowFor('e2')!.hasLanguage('id'), isFalse);
      expect(idFav.favouriteCount, 0);
    });

    test('guard HIGH echo base, companion, plural/hub/zh intact', () {
      table({
        'ca-ES - IndoServer': ['ca'],
        'ms-ID - IndoServer': ['ms'],
        'English - IndoServer': ['en'],
        'ca-ES English': ['ca', 'en'],
        'ms-ID English': ['ms', 'en'],
        'ca-ES - English Japanese': ['ca', 'en', 'ja'],
        'English Servers': ['unknown'],
        'English Hub': ['unknown'],
        '简体中文': ['zh'],
        '中文 (SDH)': ['zh'],
        'en-CA-Japanese': ['en', 'ja'],
        'en-ID': ['en'],
        'latin-american - IndoServer': ['es'],
        'bahasa-indonesia - IndoServer': ['id'],
      });
    });
  });

  group('re-review8 fix9 — middle dot, cross-separator echo, nested', () {
    List<String> codes(String? lang, {String? label, String? provider}) =>
        normaliseDetailSubtitleLanguages(
          lang,
          label: label,
          providerName: provider,
        ).map((l) => l.code).toList();

    // Every case carries the provider context the echo needs,
    // in both the lang and the label spelling.
    void table(Map<String, List<String>> cases) {
      for (final entry in cases.entries) {
        expect(
          codes(entry.key, provider: 'IndoServer'),
          entry.value,
          reason: 'lang ${entry.key}',
        );
        expect(
          codes('', label: entry.key, provider: 'IndoServer'),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    }

    test('HIGH middle dot is a strong separator in lang and label', () {
      // `·` was missing from the strong separators, so the
      // companion won or the region leaked: `ca-ES · IndoServer
      // Japanese` claimed es, `ca-ES · English` only en. It now
      // splits like `/`/`|` everywhere, label included.
      table({
        'ca-ES · IndoServer Japanese': ['ca', 'ja'],
        'ca-ES · IndoServer English': ['ca', 'en'],
        'ms-ID · IndoServer English': ['ms', 'en'],
        'ca-ES · English': ['ca', 'en'],
        'English · Japanese': ['en', 'ja'],
        'English · IndoServer': ['en'],
        'ca-ES · Indo-Server English': ['ca', 'en'],
      });
      // No provider context needed for the plain multi, and
      // the display label form stays English either way.
      expect(codes('ca-ES · English'), ['ca', 'en']);
      expect(codes('English · Japanese'), ['en', 'ja']);
      expect(codes('', label: 'English · IndoServer'), ['en']);
      expect(
        codes('', label: 'English · IndoServer', provider: 'IndoServer'),
        ['en'],
      );
      expect(codes('English · IndoServer'), ['en']);
      // Without provider context the echo is not stripped:
      // the unit claims only its base.
      expect(codes('ca-ES · IndoServer English'), ['ca']);
    });

    test('MEDIUM echo across a separator plus companion is multi', () {
      // The provider spelling split by a separator used to
      // veto on `server` however vouched the companion sharing
      // its segment was. Every separator spelling, companion
      // before or after the echo, claims base + companion.
      table({
        'ca-ES - Indo-Server English': ['ca', 'en'],
        'ca-ES - Indo/Server English': ['ca', 'en'],
        'ca-ES - Indo|Server English': ['ca', 'en'],
        'ca-ES - Indo;Server English': ['ca', 'en'],
        'ca-ES - Indo,Server English': ['ca', 'en'],
        'ca-ES - Indo+Server English': ['ca', 'en'],
        'ca-ES - Indo&Server English': ['ca', 'en'],
        'ca-ES - Indo—Server English': ['ca', 'en'],
        'ca-ES - Indo–Server English': ['ca', 'en'],
        'ca-ES - Indo - Server English': ['ca', 'en'],
        'ca-ES - Indo·Server English': ['ca', 'en'],
        // Companion before the echo, and echo-first.
        'ca-ES - English Indo-Server': ['ca', 'en'],
        'Indo-Server English - ca-ES': ['en', 'ca'],
        'English Indo-Server - ca-ES': ['en', 'ca'],
        'ca-ES English - Indo-Server Japanese': ['ca', 'en', 'ja'],
        'ca-ES - Indo-Server Japanese': ['ca', 'ja'],
        'ms-ID - Indo-Server English': ['ms', 'en'],
        // Companion vouches as multi, unit and native name.
        'ca-ES - Indo-Server English Japanese': ['ca', 'en', 'ja'],
        'ca-ES - Indo-Server ms-ID': ['ca', 'ms'],
        'ca-ES - Indo-Server 简体中文': ['ca', 'zh'],
        'sr-Latn-DE - Indo-Server English': ['sr', 'en'],
        'prs-AF - Indo-Server English': ['prs', 'en'],
      });
      // Without provider context nothing is stripped and the
      // host word vetoes, exactly like the one-segment echo.
      expect(codes('ca-ES - Indo-Server English'), ['unknown']);
    });

    test('LOW decoration and nested-bracket companions vouch', () {
      table({
        'ca-ES - [HD] IndoServer [English]': ['ca', 'en'],
        'ca-ES - IndoServer (English (US))': ['ca', 'en'],
        'ca-ES - IndoServer [[English]]': ['ca', 'en'],
        'ca-ES - IndoServer [(English)]': ['ca', 'en'],
        'ca-ES - IndoServer (ms (MY))': ['ca', 'ms'],
        'ca-ES [[English]]': ['ca', 'en'],
        'ca-ES (English (US))': ['ca', 'en'],
      });
    });

    test('guard echo companion plural/hub/zh laundering intact', () {
      table({
        // Unvouched companions are never laundered by
        // stripping a cross-separator or nested echo.
        'ca-ES - Indo-Server English Hub': ['unknown'],
        'ca-ES - Indo-Server Servers': ['unknown'],
        'ca-ES - Indo-Server English Servers': ['unknown'],
        'ca-ES - English Hub Indo-Server': ['unknown'],
        'ca-ES - IndoServer (English Hub)': ['unknown'],
        'ca-ES - IndoServer [[Servers]]': ['unknown'],
        'ca-ES - [HD] IndoServer [English Hub]': ['unknown'],
        // Glued zh inventions stay unknown; the vouched
        // native name above is the only zh claim.
        'ca-ES - Indo-Server 中文服务器': ['unknown'],
        'ca-ES - Indo-Server 简体中文服务器': ['unknown'],
        'ca-ES - 中文服务器 Indo-Server': ['unknown'],
        // No claim segment outside the echo span: the
        // separator inside the provider spelling does not
        // delimit a space-glued companion.
        'Indo-Server English': ['unknown'],
        'English Indo-Server': ['unknown'],
        'IndoServer ca-ES English': ['unknown'],
        // Middle dot does not launder host vocabulary.
        'ca-ES · English Hub': ['unknown'],
        'ca-ES · Servers': ['unknown'],
        'English · Server': ['unknown'],
        // Guards from earlier rounds, untouched.
        'ca-ES - IndoServer English': ['ca', 'en'],
        'English Servers': ['unknown'],
        'English Hub': ['unknown'],
        '简体中文': ['zh'],
        'en-ID': ['en'],
      });
    });

    test('matrix favourite: middle-dot base passes, region does not', () {
      final known = {
        'e1': const [
          DetailSubtitleTrackRef(
            lang: 'ca-ES · IndoServer Japanese',
            providerName: 'IndoServer',
          ),
        ],
        'e2': const [
          DetailSubtitleTrackRef(
            lang: '',
            label: 'ms-ID - Indo-Server English',
            providerName: 'IndoServer',
          ),
        ],
        'e3': const [
          DetailSubtitleTrackRef(
            lang: 'ca-ES - [HD] IndoServer [English]',
            providerName: 'IndoServer',
          ),
        ],
      };
      final caFav = _matrix(favourite: 'ca', known: known);
      expect(caFav.rowFor('e1')!.hasLanguage('ja'), isTrue);
      expect(caFav.favouriteCount, 2);
      // The region ES is never a language: no Spanish track.
      final esFav = _matrix(favourite: 'es', known: known);
      expect(esFav.rowFor('e1')!.hasLanguage('es'), isFalse);
      expect(esFav.favouriteCount, 0);
      final enFav = _matrix(favourite: 'en', known: known);
      expect(enFav.favouriteCount, 2);
      final msFav = _matrix(favourite: 'ms', known: known);
      expect(msFav.favouriteCount, 1);
      final idFav = _matrix(favourite: 'id', known: known);
      expect(idFav.rowFor('e2')!.hasLanguage('id'), isFalse);
      expect(idFav.favouriteCount, 0);
    });
  });

  group('re-review9 fix10 — CJK companion, bullet/colon, separators', () {
    List<String> codes(String? lang, {String? label, String? provider}) =>
        normaliseDetailSubtitleLanguages(
          lang,
          label: label,
          providerName: provider,
        ).map((l) => l.code).toList();

    void table(Map<String, List<String>> cases) {
      for (final entry in cases.entries) {
        expect(
          codes(entry.key, provider: 'IndoServer'),
          entry.value,
          reason: 'lang+provider ${entry.key}',
        );
        expect(
          codes('', label: entry.key, provider: 'IndoServer'),
          entry.value,
          reason: 'label+provider ${entry.key}',
        );
      }
    }

    void tablePlain(Map<String, List<String>> cases) {
      for (final entry in cases.entries) {
        expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
        expect(
          codes('', label: entry.key),
          entry.value,
          reason: 'label ${entry.key}',
        );
      }
    }

    test('HIGH unvouched CJK companion is unknown, region never leaks', () {
      // The companion used to be invisible to the ASCII token
      // checks: the region won (`es`/`id`) or the unit reduction
      // dropped it and claimed the base alone. Like a Hub
      // companion, it now vetoes the whole value in every
      // separator spelling, provider echo included.
      tablePlain({
        'ca-ES · 中文服务器': ['unknown'],
        'ms-ID · 中文服务器': ['unknown'],
        'ca-ES · 简体中文服务器': ['unknown'],
        'ca-ES · 繁體中文伺服器': ['unknown'],
        'ca-ES · 服务器': ['unknown'],
        'ca-ES · 日本語サーバー': ['unknown'],
        'ca-ES · 한국어서버': ['unknown'],
        'ca-ES 中文服务器': ['unknown'],
        'ca-ES - 中文服务器': ['unknown'],
        'ca-ES / 中文服务器': ['unknown'],
        'ca-ES | 中文服务器': ['unknown'],
        'ca-ES • 中文服务器': ['unknown'],
        '中文服务器 · ca-ES': ['unknown'],
        'English · 中文服务器': ['unknown'],
        'ca-ES中文服务器': ['unknown'],
        'ca-ES中文': ['unknown'],
        // Vouched native names and the ASCII unknown companion
        // keep their established readings.
        'ca-ES · 中文': ['ca', 'zh'],
        'ca-ES · 日本語': ['ca', 'ja'],
        'ca-ES · 한국어': ['ca', 'ko'],
        'ca-ES · Foo': ['ca'],
        'Foo · ca-ES': ['ca'],
      });
      table({
        'ca-ES - IndoServer 中文服务器': ['unknown'],
        'ca-ES · IndoServer 中文服务器': ['unknown'],
        'ca-ES - IndoServer 简体中文服务器': ['unknown'],
        'ca-ES - IndoServer 中文': ['ca', 'zh'],
      });
    });

    test('MEDIUM bullet and colon echo and plain multi', () {
      table({
        'ca-ES • IndoServer Japanese': ['ca', 'ja'],
        'ms-ID • IndoServer English': ['ms', 'en'],
        'English • IndoServer': ['en'],
        'Japanese • IndoServer': ['ja'],
        'IndoServer • Japanese': ['ja'],
        'IndoServer Japanese • ca-ES': ['ja', 'ca'],
        'ca-ES • Indo-Server English': ['ca', 'en'],
        'ca-ES: IndoServer Japanese': ['ca', 'ja'],
        'English: IndoServer': ['en'],
        'ca-ES: English': ['ca', 'en'],
      });
      tablePlain({
        'ca-ES • English': ['ca', 'en'],
        'English • Japanese': ['en', 'ja'],
        'ca-ES: English': ['ca', 'en'],
        'English: Japanese': ['en', 'ja'],
        // Colon never opens a host or a time into a language.
        'https://example.com/en': ['unknown'],
        'English: https://example.com': ['unknown'],
        'ca-ES: https://example.com/en': ['unknown'],
        'example.com:8080/en': ['unknown'],
        '12:30': ['unknown'],
        'ca-ES: 12:30': ['ca'],
        'English 12:30': ['en'],
      });
    });

    test('LOW dot variants, tilde, equals, backslash, underscore', () {
      // Every separator works like `·` for the plain multi, the
      // echo segment, the echo+companion segment and the
      // cross-separator echo, glued or spaced.
      for (final sep in ['‧', '⋅', '・', '･', '~', '=', '\\', '/', '_', '•', ':']) {
        table({
          'ca-ES${sep}English': ['ca', 'en'],
          'ca-ES $sep English': ['ca', 'en'],
          'ca-ES${sep}IndoServer Japanese': ['ca', 'ja'],
          'ca-ES $sep IndoServer Japanese': ['ca', 'ja'],
          'English${sep}IndoServer': ['en'],
          'IndoServer${sep}Japanese': ['ja'],
          'IndoServer Japanese${sep}ca-ES': ['ja', 'ca'],
          'ca-ES - Indo${sep}Server English': ['ca', 'en'],
        });
        tablePlain({
          'English${sep}Japanese': ['en', 'ja'],
          'ca-ES${sep}English': ['ca', 'en'],
        });
      }
      // An underscore inside a unit or phrase never splits it.
      tablePlain({
        'ms_id': ['ms'],
        'ca_es': ['ca'],
        'en_us': ['en'],
        'ms_ID English': ['ms', 'en'],
        'bahasa_melayu': ['ms'],
        'Spanish_MX': ['es'],
        'english_sdh': ['en'],
      });
    });

    test('LOW doubled, edge and extra separators fail closed', () {
      // Without provider context the unknown segment earns no
      // reduction past a doubled/edge separator or as an extra
      // segment, and the region does not leak in its place.
      tablePlain({
        'ca-ES··IndoServer Japanese': ['unknown'],
        '· ca-ES · IndoServer Japanese ·': ['unknown'],
        'ca-ES · IndoServer · Japanese': ['unknown'],
        'ca-ES··Foo': ['unknown'],
        'English - Foo - Japanese': ['unknown'],
        // Plain vouched claims wearing the same separators, and
        // the one-companion shape, keep claiming honestly.
        'English··Japanese': ['en', 'ja'],
        '· English · Japanese ·': ['en', 'ja'],
        'ca-ES · IndoServer Japanese': ['ca'],
        'ca-ES·': ['ca'],
      });
      // With provider context the echo segment is removed and
      // the extra-separator form claims base + companion.
      table({
        'ca-ES · IndoServer · Japanese': ['ca', 'ja'],
      });
    });

    test('guard hub, plural, glued zh and favourite intact', () {
      table({
        'ca-ES • English Hub': ['unknown'],
        'ca-ES: English Servers': ['unknown'],
        'ca-ES~Servers': ['unknown'],
        'ca-ES • IndoServer English Hub': ['unknown'],
        '简体中文服务器': ['unknown'],
        '简体中文': ['zh'],
        'ca-ES · 简体中文': ['ca', 'zh'],
        'English Hub': ['unknown'],
        'English Servers': ['unknown'],
        'en-ID': ['en'],
      });
      final known = {
        'e1': const [
          DetailSubtitleTrackRef(
            lang: 'ca-ES · 中文服务器',
            providerName: 'IndoServer',
          ),
        ],
        'e2': const [
          DetailSubtitleTrackRef(
            lang: 'ca-ES • IndoServer Japanese',
            providerName: 'IndoServer',
          ),
        ],
        'e3': const [
          DetailSubtitleTrackRef(
            lang: '',
            label: 'ms-ID: IndoServer English',
            providerName: 'IndoServer',
          ),
        ],
      };
      final caFav = _matrix(favourite: 'ca', known: known);
      expect(caFav.rowFor('e1')!.languages.map((l) => l.code), ['unknown']);
      expect(caFav.favouriteCount, 1);
      // The region ES is never a language: no Spanish track.
      final esFav = _matrix(favourite: 'es', known: known);
      expect(esFav.favouriteCount, 0);
      final jaFav = _matrix(favourite: 'ja', known: known);
      expect(jaFav.favouriteCount, 1);
      final msFav = _matrix(favourite: 'ms', known: known);
      expect(msFav.favouriteCount, 1);
      final idFav = _matrix(favourite: 'id', known: known);
      expect(idFav.favouriteCount, 0);
    });
  });

group('re-review10 fix11 — fullwidth, CJK brackets, rare bullets', () {
List<String> codes(String? lang, {String? label, String? provider}) =>
normaliseDetailSubtitleLanguages(
lang,
label: label,
providerName: provider,
).map((l) => l.code).toList();

void table(Map<String, List<String>> cases) {
for (final entry in cases.entries) {
expect(
codes(entry.key, provider: 'IndoServer'),
entry.value,
reason: 'lang+provider ${entry.key}',
);
expect(
codes('', label: entry.key, provider: 'IndoServer'),
entry.value,
reason: 'label+provider ${entry.key}',
);
}
}

void tablePlain(Map<String, List<String>> cases) {
for (final entry in cases.entries) {
expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
expect(
codes('', label: entry.key),
entry.value,
reason: 'label ${entry.key}',
);
}
}

test('MEDIUM fullwidth colon glued plain and echo multi', () {
tablePlain({
'ca-ES：English': ['ca', 'en'],
'ca-ES：中文': ['ca', 'zh'],
'中文：ca-ES': ['zh', 'ca'],
'English：Japanese': ['en', 'ja'],
'ca－ES': ['ca'],
// A fullwidth colon never opens a host, URL or time.
'https：／／example.com/en': ['unknown'],
'ca-ES：https：／／example.com/en': ['unknown'],
'example.com：8080/en': ['unknown'],
'ca-ES：12：30': ['ca'],
});
table({
'ca-ES：IndoServer Japanese': ['ca', 'ja'],
'IndoServer：Japanese': ['ja'],
'ca-ES：IndoServer': ['ca'],
'English：IndoServer': ['en'],
});
});

test('MEDIUM fullwidth and CJK separators glued like ASCII', () {
// Every fullwidth/CJK separator folds before parsing, so
// the plain multi, the echo segment, the echo-first form
// and the cross-separator echo read exactly like `·`.
for (final sep in ['；', '｜', '／', '－', '～', '＝', '＼', '、', '。']) {
table({
'ca-ES${sep}IndoServer Japanese': ['ca', 'ja'],
'IndoServer${sep}Japanese': ['ja'],
'ca-ES - Indo${sep}Server English': ['ca', 'en'],
});
tablePlain({
'ca-ES${sep}English': ['ca', 'en'],
'ca-ES$sep中文': ['ca', 'zh'],
'English${sep}Japanese': ['en', 'ja'],
});
}
});

test('MEDIUM bracketed CJK companion and native qualifier unit', () {
tablePlain({
'ca-ES · [中文]': ['ca', 'zh'],
'ca-ES · （中文）': ['ca', 'zh'],
'ca-ES · 「中文」': ['ca', 'zh'],
//, written with escapes so the brackets survive.
'ca-ES · \u3010中文\u3011': ['ca', 'zh'],
'ca-ES · ［中文］': ['ca', 'zh'],
'ca-ES · ｛中文｝': ['ca', 'zh'],
'ca-ES · （日本語）': ['ca', 'ja'],
'ca-ES · \u3010한국어\u3011': ['ca', 'ko'],
'[中文]': ['zh'],
'（中文）': ['zh'],
'「中文」': ['zh'],
'\u3010中文\u3011': ['zh'],
'ca-ES [中文]': ['ca', 'zh'],
'ca-ES（中文）': ['ca', 'zh'],
'ca-ES「中文」': ['ca', 'zh'],
'ca-ES\u3010中文\u3011': ['ca', 'zh'],
// A bracketed script/track qualifier rides on the
// native base name, alone and beside a companion.
'中文（简体）': ['zh'],
'中文(简体)': ['zh'],
'中文\u3010简体\u3011': ['zh'],
'ca-ES · 中文（繁體）': ['ca', 'zh'],
'ca-ES 中文（繁體）': ['ca', 'zh'],
'ca-ES · 日本語（字幕）': ['ca', 'ja'],
'日本語（字幕）': ['ja'],
});
table({
'ca-ES · IndoServer [中文]': ['ca', 'zh'],
'ca-ES · IndoServer \u3010中文\u3011': ['ca', 'zh'],
});
});

test('LOW rare bullets glued like the middle dot', () {
for (final sep in ['‣', '◦', '▪', '●', '¦', '∕']) {
table({
'ca-ES${sep}IndoServer Japanese': ['ca', 'ja'],
'IndoServer${sep}Japanese': ['ja'],
'ca-ES - Indo${sep}Server English': ['ca', 'en'],
});
tablePlain({
'ca-ES${sep}English': ['ca', 'en'],
'ca-ES$sep中文': ['ca', 'zh'],
'English${sep}Japanese': ['en', 'ja'],
});
}
});

test('guard CJK server, hub, plural and favourite intact', () {
// Folding never launders a veto: the unvouched CJK
// companion, Hub and plural companions stay unknown in
// every new separator/bracket spelling, region included.
table({
'ca-ES：中文服务器': ['unknown'],
'ca-ES：English Hub': ['unknown'],
'ca-ES：English Servers': ['unknown'],
'ca-ES · [中文服务器]': ['unknown'],
'ca-ES · \u3010中文服务器\u3011': ['unknown'],
'中文（服务器）': ['unknown'],
'ca-ES · 中文（服务器）': ['unknown'],
'ca-ES · 简体': ['unknown'],
'ca-ES‣中文服务器': ['unknown'],
'ca-ES‣English Hub': ['unknown'],
'ca-ES。English Servers': ['unknown'],
'en-ID': ['en'],
});
final known = {
'e1': const [
DetailSubtitleTrackRef(
lang: 'ca-ES：中文服务器',
providerName: 'IndoServer',
),
],
'e2': const [
DetailSubtitleTrackRef(
lang: 'ca-ES：IndoServer Japanese',
providerName: 'IndoServer',
),
],
'e3': const [
DetailSubtitleTrackRef(
lang: '',
label: 'ca-ES · \u3010中文\u3011',
providerName: 'IndoServer',
),
],
};
final caFav = _matrix(favourite: 'ca', known: known);
expect(caFav.rowFor('e1')!.languages.map((l) => l.code), ['unknown']);
expect(caFav.favouriteCount, 2);
// The region ES is never a language: no Spanish track.
final esFav = _matrix(favourite: 'es', known: known);
expect(esFav.favouriteCount, 0);
final jaFav = _matrix(favourite: 'ja', known: known);
expect(jaFav.favouriteCount, 1);
final zhFav = _matrix(favourite: 'zh', known: known);
expect(zhFav.favouriteCount, 1);
});
});

group('re-review11 fix12 — unit tail, wave dash, brackets, glued seps', () {
List<String> codes(String? lang, {String? label, String? provider}) =>
normaliseDetailSubtitleLanguages(
lang,
label: label,
providerName: provider,
).map((l) => l.code).toList();

void table(Map<String, List<String>> cases) {
for (final entry in cases.entries) {
expect(
codes(entry.key, provider: 'IndoServer'),
entry.value,
reason: 'lang+provider ${entry.key}',
);
expect(
codes('', label: entry.key, provider: 'IndoServer'),
entry.value,
reason: 'label+provider ${entry.key}',
);
}
}

void tablePlain(Map<String, List<String>> cases) {
for (final entry in cases.entries) {
expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
expect(
codes('', label: entry.key),
entry.value,
reason: 'label ${entry.key}',
);
}
}

test('HIGH qualifier/region-paren tail claims base alone like SDH', () {
// The tail rides on the unit: the region segment must
// never be re-read as a second language (es/id/ca leak).
tablePlain({
'ca-ES（字幕）': ['ca'],
'ms-ID（字幕）': ['ms'],
'en-CA（字幕）': ['en'],
'ca-ES（简体）': ['ca'],
'ca-ES（繁體）': ['ca'],
'ca-ES[字幕]': ['ca'],
'ca-ES「字幕」': ['ca'],
'ca-ES': ['ca'],
'ca-ES (US)': ['ca'],
'ca-ES (ES)': ['ca'],
'ca-ES (SDH)': ['ca'],
'ms-ID (ID)': ['ms'],
'en-CA (CA)': ['en'],
'ca-ES（ 字幕 ）': ['ca'],
// A bracketed language name is still a companion.
'ca-ES (English)': ['ca', 'en'],
'ca-ES（中文）': ['ca', 'zh'],
'Malay (Indonesia)': ['ms'],
'Japanese (Japan)': ['ja'],
});
table({
'ca-ES（字幕）': ['ca'],
'ms-ID (ID)': ['ms'],
});
});

test('MEDIUM wave dash and halfwidth ideographic separators', () {
for (final sep in ['〜', '｡', '､']) {
table({
'ca-ES${sep}IndoServer Japanese': ['ca', 'ja'],
'IndoServer${sep}Japanese': ['ja'],
'ca-ES - Indo${sep}Server English': ['ca', 'en'],
});
tablePlain({
'ca-ES${sep}English': ['ca', 'en'],
'ca-ES$sep中文': ['ca', 'zh'],
'English${sep}Japanese': ['en', 'ja'],
});
}
});

test('MEDIUM bracket companion shapes companion and glued', () {
for (final pair in [
('｢', '｣'),
('｟', '｠'),
('〖', '〗'),
('〘', '〙'),
('〚', '〛'),
('⟨', '⟩'),
('⟦', '⟧'),
('〝', '〞'),
]) {
tablePlain({
'ca-ES · ${pair.$1}中文${pair.$2}': ['ca', 'zh'],
'ca-ES${pair.$1}中文${pair.$2}': ['ca', 'zh'],
'ca-ES · ${pair.$1}中文服务器${pair.$2}': ['unknown'],
'ca-ES${pair.$1}中文服务器${pair.$2}': ['unknown'],
});
}
table({
'ca-ES · IndoServer ｢中文｣': ['ca', 'zh'],
'ca-ES · IndoServer ⟨中文⟩': ['ca', 'zh'],
});
});

test('LOW glued decorative separators like the middle dot', () {
for (final sep in [
'»', '«', '›', '‹', '⁃', '★', '◆', '■', '○', '→',
'﹣', '−', '‒', '―', '⁄', '⧵', '╱',
]) {
table({
'ca-ES${sep}IndoServer Japanese': ['ca', 'ja'],
'IndoServer${sep}Japanese': ['ja'],
'ca-ES - Indo${sep}Server English': ['ca', 'en'],
});
tablePlain({
'ca-ES${sep}English': ['ca', 'en'],
'ca-ES$sep中文': ['ca', 'zh'],
'English${sep}Japanese': ['en', 'ja'],
});
}
});

test('LOW CJK track qualifier and spaced bracket qualifier', () {
tablePlain({
'한국어（자막）': ['ko'],
'日本語（吹替）': ['ja'],
'中文（配音）': ['zh'],
'中文（ 简体 ）': ['zh'],
'ca-ES · 한국어（자막）': ['ca', 'ko'],
'ca-ES · 日本語（吹替）': ['ca', 'ja'],
'ca-ES · 中文（配音）': ['ca', 'zh'],
'中文（服务器）': ['unknown'],
'ca-ES · 简体': ['unknown'],
});
});

test('guard fullwidth/CJK/hub/plural and favourite intact', () {
table({
'ca-ES〜中文服务器': ['unknown'],
'ca-ES｡English Hub': ['unknown'],
'ca-ES､English Servers': ['unknown'],
'ca-ES»中文服务器': ['unknown'],
'ca-ES★English Hub': ['unknown'],
'ca-ES · ｢中文服务器｣': ['unknown'],
'ca-ES（服务器）': ['unknown'],
'en-ID': ['en'],
});
final known = {
'e1': const [
DetailSubtitleTrackRef(
lang: 'ca-ES（字幕）',
providerName: 'IndoServer',
),
],
'e2': const [
DetailSubtitleTrackRef(
lang: 'ms-ID (ID)',
providerName: 'IndoServer',
),
],
'e3': const [
DetailSubtitleTrackRef(
lang: '',
label: 'ca-ES〜IndoServer Japanese',
providerName: 'IndoServer',
),
],
};
// Base alone: ca/ms favourites pass, region es/id never.
expect(_matrix(favourite: 'ca', known: known).favouriteCount, 2);
expect(_matrix(favourite: 'ms', known: known).favouriteCount, 1);
expect(_matrix(favourite: 'es', known: known).favouriteCount, 0);
expect(_matrix(favourite: 'id', known: known).favouriteCount, 0);
expect(_matrix(favourite: 'ja', known: known).favouriteCount, 1);
});
});

group('re-review12 fix13 — CJK qualifier, ISO3, fullwidth, quotes, dot', () {
  List<String> codes(String? lang, {String? label, String? provider}) =>
      normaliseDetailSubtitleLanguages(
        lang,
        label: label,
        providerName: provider,
      ).map((l) => l.code).toList();

  void table(Map<String, List<String>> cases) {
    for (final entry in cases.entries) {
      expect(
        codes(entry.key, provider: 'IndoServer'),
        entry.value,
        reason: 'lang+provider ${entry.key}',
      );
      expect(
        codes('', label: entry.key, provider: 'IndoServer'),
        entry.value,
        reason: 'label+provider ${entry.key}',
      );
    }
  }

  void tablePlain(Map<String, List<String>> cases) {
    for (final entry in cases.entries) {
      expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
      expect(
        codes('', label: entry.key),
        entry.value,
        reason: 'label ${entry.key}',
      );
    }
  }

  test('M1 CJK subtitle-version qualifier claims base alone', () {
    tablePlain({
      'ca-ES\uff08\u5b57\u5e55\u7248\uff09': ['ca'],
      'ca-ES\uff08\u7b80\u4f53\u5b57\u5e55\uff09': ['ca'],
      'ca-ES\uff08\u7e41\u9ad4\u5b57\u5e55\uff09': ['ca'],
      'ca-ES [\u5b57\u5e55\u7248]': ['ca'],
      '\u7e41\u9ad4\u5b57\u5e55': ['zh'],
      '\u7b80\u4f53\u5b57\u5e55': ['zh'],
      '\u4e2d\u6587\uff08\u7b80\u4f53\u5b57\u5e55\uff09': ['zh'],
      '\u4e2d\u6587(\u5b57\u5e55\u7248)': ['zh'],
      '\u65e5\u672c\u8a9e\u3010\u5b57\u5e55\u7248\u3011': ['ja'],
      '\ud55c\uad6d\uc5b4\uff08\uc790\ub9c9\ud310\uff09': ['ko'],
      'ca-ES \u7e41\u9ad4\u5b57\u5e55': ['ca', 'zh'],
      // A server version is no qualifier; a bare qualifier
      // and a bare script beside a claim vouch nothing.
      '\u4e2d\u6587\uff08\u670d\u52a1\u5668\u7248\uff09': ['unknown'],
      'ca-ES\uff08\u670d\u52a1\u5668\u7248\uff09': ['unknown'],
      '\u5b57\u5e55\u7248': ['unknown'],
      'ca-ES \u00b7 \u7b80\u4f53': ['unknown'],
    });
  });

  test('M2 bracketed ISO3 companion claims both', () {
    tablePlain({
      'ca-ES (eng)': ['ca', 'en'],
      'ca-ES (jpn)': ['ca', 'ja'],
      'ca-ES (ind)': ['ca', 'id'],
      '(eng)': ['en'],
      '(jpn)': ['ja'],
      '(ind)': ['id'],
      'ca-ES (cat)': ['ca'],
      // A country bracket and a two-letter region stay tails;
      // an unknown or host bracket vouches nothing.
      'ca-ES (USA)': ['ca'],
      'en-CA (CA)': ['en'],
      'ca-ES (foo)': ['unknown'],
      'ca-ES (hub)': ['unknown'],
    });
  });

  test('M3 fullwidth letters and digits fold like ASCII', () {
    tablePlain({
      '\uff45\uff4e': ['en'],
      '\uff25\uff4e\uff47\uff4c\uff49\uff53\uff48': ['en'],
      '\uff43\uff41\uff0d\uff25\uff33': ['ca'],
      '\uff43\uff41-\uff25\uff33\uff08\u5b57\u5e55\uff09': ['ca'],
      '\uff4d\uff53-\uff29\uff24': ['ms'],
      'ca-ES\uff08\uff35\uff33\uff09': ['ca'],
      '\uff43\uff41-\uff25\uff33 English': ['ca', 'en'],
      '\uff11\uff10\uff18\uff10\uff50 English': ['en'],
      // Folding never launders a host word or a digit glue.
      '\uff28\uff55\uff42': ['unknown'],
      '\uff33\uff45\uff52\uff56\uff45\uff52\uff53': ['unknown'],
      'ca-ES \uff28\uff55\uff42': ['unknown'],
      'English \uff33\uff45\uff52\uff56\uff45\uff52\uff53': ['unknown'],
      '\uff45\uff4e\uff11\uff12\uff13': ['unknown'],
    });
  });

  test('M4 curly quote guillemet tail and companion', () {
    tablePlain({
      'ca-ES {US}': ['ca'],
      'ca-ES {\u5b57\u5e55}': ['ca'],
      'ca-ES \u00abUS\u00bb': ['ca'],
      'ca-ES \u2039US\u203a': ['ca'],
      'ca-ES \u00ab\u5b57\u5e55\u00bb': ['ca'],
      'ca-ES \u201cUS\u201d': ['ca'],
      'ca-ES{US}': ['ca'],
      'ca-ES\u00abUS\u00bb': ['ca'],
      'ca-ES \u201cEnglish\u201d': ['ca', 'en'],
      'ca-ES \u2018English\u2019': ['ca', 'en'],
      'ca-ES \u201c\u4e2d\u6587\u201d': ['ca', 'zh'],
      'ca-ES\u201cEnglish\u201d': ['ca', 'en'],
      'ca-ES {English}': ['ca', 'en'],
      'ca-ES {\u4e2d\u6587}': ['ca', 'zh'],
      'ca-ES {eng}': ['ca', 'en'],
      'ca-ES \u201ceng\u201d': ['ca', 'en'],
      'ca-ES {Hub}': ['unknown'],
      'ca-ES \u201cHub\u201d': ['unknown'],
      'ca-ES \u00abHub\u00bb': ['unknown'],
      'ca-ES {Servers}': ['unknown'],
    });
  });

  test('LOW glued decorative separators like the middle dot', () {
    for (final sep in [
      '\u25b6', '\u25b8', '\u2606', '\u25c7',
      '\u21d2', '\u279c', '\u2726', '\u2026',
    ]) {
      table({
        'ca-ES${sep}IndoServer Japanese': ['ca', 'ja'],
        'IndoServer${sep}Japanese': ['ja'],
        'ca-ES - Indo${sep}Server English': ['ca', 'en'],
      });
      tablePlain({
        'ca-ES${sep}English': ['ca', 'en'],
        'ca-ES$sep\u4e2d\u6587': ['ca', 'zh'],
        'English${sep}Japanese': ['en', 'ja'],
        'ca-ES$sep\u4e2d\u6587\u670d\u52a1\u5668': ['unknown'],
      });
    }
  });

  test('LOW dot separator never opens a host', () {
    tablePlain({
      'ca-ES.English': ['ca', 'en'],
      'ca-ES. English': ['ca', 'en'],
      'English.Japanese': ['en', 'ja'],
      'ca-ES.\u4e2d\u6587': ['ca', 'zh'],
      'example.com': ['unknown'],
      'ca-ES.example.com': ['unknown'],
      'en.id': ['unknown'],
      'English.id': ['unknown'],
      'ca-ES.English Hub': ['unknown'],
      'ca-ES.\u4e2d\u6587\u670d\u52a1\u5668': ['unknown'],
    });
    table({
      'ca-ES.IndoServer Japanese': ['ca', 'ja'],
      'IndoServer.Japanese': ['ja'],
      'ca-ES.IndoServer': ['ca'],
    });
  });

  test('LOW parenthesised region and decoration tails', () {
    tablePlain({
      'ca-ES (U.S.A.)': ['ca'],
      'English (U.S.A.)': ['en'],
      'en-CA (C.A.)': ['en'],
      'ca-ES (Espa\u00f1a)': ['ca'],
      'ca-ES (Signs & Songs)': ['ca'],
      'English (Signs & Songs)': ['en'],
      'ca-ES ((US))': ['ca'],
      'ca-ES (ca-ES)': ['ca'],
      'ca-ES (US)': ['ca'],
      '(ca-ES)': ['ca'],
      'ca-ES ((English))': ['ca', 'en'],
      '((US))': ['unknown'],
      '(US)': ['unknown'],
      'ca-ES ((Hub))': ['unknown'],
    });
  });

  test('guard region favourite hub plural zh server intact', () {
    table({
      'ca-ES\u25b6\u4e2d\u6587\u670d\u52a1\u5668': ['unknown'],
      'ca-ES \u201c\u4e2d\u6587\u670d\u52a1\u5668\u201d': ['unknown'],
      'ca-ES {Servers}': ['unknown'],
      'en-ID': ['en'],
    });
    expect(detailSubtitleLanguageForCode('\uff45\uff53')?.code, 'es');
    expect(detailSubtitleLanguageForCode('\uff49\uff44')?.code, 'id');
    expect(detailSubtitleLanguageForCode('\uff45\uff4e')?.code, 'en');
    expect(detailSubtitleLanguageForCode('\uff28\uff55\uff42'), isNull);
    expect(
      detailSubtitleLanguageForCode(
        '\uff33\uff45\uff52\uff56\uff45\uff52\uff53',
      ),
      isNull,
    );
    final known = {
      'e1': const [
        DetailSubtitleTrackRef(
          lang: 'ca-ES\uff08\u5b57\u5e55\u7248\uff09',
          providerName: 'IndoServer',
        ),
      ],
      'e2': const [
        DetailSubtitleTrackRef(
          lang: 'ms-ID (ID)',
          providerName: 'IndoServer',
        ),
      ],
      'e3': const [
        DetailSubtitleTrackRef(
          lang: '',
          label: '\uff43\uff41-\uff25\uff33 English',
          providerName: 'IndoServer',
        ),
      ],
    };
    // Base alone: ca/ms favourites pass, region es/id never.
    expect(_matrix(favourite: 'ca', known: known).favouriteCount, 2);
    expect(_matrix(favourite: 'ms', known: known).favouriteCount, 1);
    expect(_matrix(favourite: 'es', known: known).favouriteCount, 0);
    expect(_matrix(favourite: 'id', known: known).favouriteCount, 0);
    expect(_matrix(favourite: 'en', known: known).favouriteCount, 1);
  });
});
group('re-review13 fix14 — ISO3 caps, script qualifier, version, quotes', () {
  List<String> codes(String? lang, {String? label, String? provider}) =>
      normaliseDetailSubtitleLanguages(
        lang,
        label: label,
        providerName: provider,
      ).map((l) => l.code).toList();

  void table(Map<String, List<String>> cases) {
    for (final entry in cases.entries) {
      expect(
        codes(entry.key, provider: 'IndoServer'),
        entry.value,
        reason: 'lang+provider ${entry.key}',
      );
      expect(
        codes('', label: entry.key, provider: 'IndoServer'),
        entry.value,
        reason: 'label+provider ${entry.key}',
      );
    }
  }

  void tablePlain(Map<String, List<String>> cases) {
    for (final entry in cases.entries) {
      expect(codes(entry.key), entry.value, reason: 'lang ${entry.key}');
      expect(
        codes('', label: entry.key),
        entry.value,
        reason: 'label ${entry.key}',
      );
    }
  }

  test('M1 capitalised ISO3 companion claims both', () {
    tablePlain({
      'ca-ES (ENG)': ['ca', 'en'],
      'ca-ES (Eng)': ['ca', 'en'],
      'ca-ES [ENG]': ['ca', 'en'],
      'ca-ES {ENG}': ['ca', 'en'],
      'ca-ES \u201cENG\u201d': ['ca', 'en'],
      'ca-ES (JPN)': ['ca', 'ja'],
      'ca-ES (IND)': ['ca', 'id'],
      'ca-ES (SPA)': ['ca', 'es'],
      'ca-ES \uff08\uff25\uff2e\uff27\uff09': ['ca', 'en'],
      'ms-ID (IND)': ['ms', 'id'],
      '(Eng)': ['en'],
      '[ENG]': ['en'],
      '{ENG}': ['en'],
      // A country code and a two-letter region stay tails;
      // an unknown or host bracket vouches nothing.
      'ca-ES (USA)': ['ca'],
      'en-CA (CA)': ['en'],
      'ca-ES (foo)': ['unknown'],
      'ca-ES (hub)': ['unknown'],
      'ca-ES (HUB)': ['unknown'],
    });
  });

  test('M2 script-version qualifier and glued script claims', () {
    tablePlain({
      'ca-ES\uff08\u7b80\u4f53\u7248\uff09': ['ca'],
      'ca-ES\uff08\u7e41\u4f53\u7248\uff09': ['ca'],
      'ca-ES\uff08\u7e41\u9ad4\u7248\uff09': ['ca'],
      '\u4e2d\u6587\uff08\u7b80\u4f53\u7248\uff09': ['zh'],
      '\u4e2d\u6587\uff08\u7e41\u9ad4\u7248\uff09': ['zh'],
      '\u7e41\u4f53\u4e2d\u6587': ['zh'],
      '\u7c21\u9ad4\u4e2d\u6587': ['zh'],
      '\u4e2d\u6587\u7b80\u4f53': ['zh'],
      '\u4e2d\u6587\u7e41\u4f53\u5b57\u5e55': ['zh'],
      '\u4e2d\u6587\u7b80\u4f53\u5b57\u5e55\u7248': ['zh'],
      '\u7e41\u4f53\u4e2d\u6587\uff08\u5b57\u5e55\u7248\uff09': ['zh'],
      // A server version is no qualifier, a bare script
      // version vouches nothing, and a host bracket neither.
      'ca-ES\uff08\u670d\u52a1\u5668\u7248\uff09': ['unknown'],
      '\u4e2d\u6587\uff08\u670d\u52a1\u5668\u7248\uff09': ['unknown'],
      '\u7b80\u4f53\u7248': ['unknown'],
      'ca-ES \u00b7 \u7b80\u4f53\u7248': ['unknown'],
      'ca-ES\uff08hub\uff09': ['unknown'],
    });
    table({
      'ca-ES\uff08\u7b80\u4f53\u7248\uff09': ['ca'],
      'ms-ID\uff08\u7e41\u4f53\u7248\uff09': ['ms'],
    });
  });

  test('M3 subtitle version and subtitled claim base alone', () {
    tablePlain({
      'ca-ES (subtitle version)': ['ca'],
      'ca-ES (subtitled)': ['ca'],
      'ca-ES (subtitled version)': ['ca'],
      'ms-ID (subtitle version)': ['ms'],
      'ca-ES subtitle version': ['ca'],
      // A server version and a bare version vouch nothing.
      'ca-ES (server version)': ['unknown'],
      'ca-ES (subtitle server)': ['unknown'],
      'ca-ES (version)': ['unknown'],
      'ca-ES (hub)': ['unknown'],
    });
    table({
      'ca-ES (subtitle version)': ['ca'],
      'ms-ID (subtitled)': ['ms'],
    });
  });

  test('LOW low quote and prime companion claims both', () {
    tablePlain({
      'ca-ES \u201aEnglish\u2018': ['ca', 'en'],
      'ca-ES \u2033English\u2033': ['ca', 'en'],
      '\u201aEnglish\u2018': ['en'],
      '\u2033English\u2033': ['en'],
      'ca-ES \u201aHub\u2018': ['unknown'],
      'ca-ES \u2033Servers\u2033': ['unknown'],
    });
  });

  test('LOW unpaired bracket fails closed to unknown', () {
    // Decision: unknown, consistently — never the region
    // beside the base (ca+es) and never a guessed companion
    // (ca+en) from a bracket shape nobody can vouch for.
    tablePlain({
      'ca-ES (English]': ['unknown'],
      'ca-ES [English)': ['unknown'],
      'ca-ES (English': ['unknown'],
      'ca-ES English]': ['unknown'],
      'ms-ID [English)': ['unknown'],
      'English (SDH': ['unknown'],
      '(English': ['unknown'],
    });
    table({
      'ca-ES (English]': ['unknown'],
      'ca-ES [English)': ['unknown'],
    });
  });

  test('guard qualifier server hub favourite es id zero', () {
    final known = {
      'e1': const [
        DetailSubtitleTrackRef(
          lang: 'ca-ES\uff08\u7b80\u4f53\u7248\uff09',
          providerName: 'IndoServer',
        ),
      ],
      'e2': const [
        DetailSubtitleTrackRef(
          lang: 'ms-ID (subtitle version)',
          providerName: 'IndoServer',
        ),
      ],
      'e3': const [
        DetailSubtitleTrackRef(
          lang: '',
          label: 'ca-ES \u201aEnglish\u2018',
          providerName: 'IndoServer',
        ),
        DetailSubtitleTrackRef(
          lang: 'ms-ID\uff08\u7e41\u4f53\u7248\uff09',
          providerName: 'IndoServer',
        ),
      ],
    };
    // Qualifier tracks claim their base alone: ca/ms/en
    // favourites pass, region es/id and script zh never.
    expect(_matrix(favourite: 'ca', known: known).favouriteCount, 2);
    expect(_matrix(favourite: 'ms', known: known).favouriteCount, 2);
    expect(_matrix(favourite: 'en', known: known).favouriteCount, 1);
    expect(_matrix(favourite: 'es', known: known).favouriteCount, 0);
    expect(_matrix(favourite: 'id', known: known).favouriteCount, 0);
    expect(_matrix(favourite: 'zh', known: known).favouriteCount, 0);
    // A capitalised ISO3 companion is a real second claim,
    // so its language passes as a favourite on its own.
    final companion = {
      'e1': const [
        DetailSubtitleTrackRef(
          lang: 'ms-ID (IND)',
          providerName: 'IndoServer',
        ),
      ],
      'e2': const [
        DetailSubtitleTrackRef(
          lang: 'ca-ES (SPA)',
          providerName: 'IndoServer',
        ),
      ],
    };
    expect(_matrix(favourite: 'id', known: companion).favouriteCount, 1);
    expect(_matrix(favourite: 'es', known: companion).favouriteCount, 1);
    expect(_matrix(favourite: 'ms', known: companion).favouriteCount, 1);
    expect(_matrix(favourite: 'ca', known: companion).favouriteCount, 1);
  });
});

}
