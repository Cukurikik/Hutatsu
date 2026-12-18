import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_subtitle_matrix.dart';
import 'package:hutatsu/features/detail/detail_subtitle_section.dart';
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
      bool isKids = false,
      bool itemIsAdult = false,
      bool detailIsAdult = false,
      List<String> genres = const ['Action'],
      String? ageRating,
      bool nsfwAllowed = false,
      bool isReading = false,
    }) => detailSubtitleGateBlock(
      incognito: incognito,
      profileLoaded: profileLoaded,
      isKids: isKids,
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
        gate(profileLoaded: false, isKids: true),
        DetailSubtitleGateBlock.profileNotLoaded,
      );
    });

    test('Kids needs proven-safe: adult and unknown both block', () {
      expect(gate(isKids: true), DetailSubtitleGateBlock.none);
      expect(
        gate(isKids: true, itemIsAdult: true),
        DetailSubtitleGateBlock.kids,
      );
      expect(
        gate(isKids: true, genres: const ['Ecchi']),
        DetailSubtitleGateBlock.kids,
      );
      expect(
        gate(isKids: true, genres: const []),
        DetailSubtitleGateBlock.kids,
      );
      expect(
        gate(isKids: true, ageRating: 'TV-MA'),
        DetailSubtitleGateBlock.kids,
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
}
