import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/share/continue_direct.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';

ContinueGateSnapshot gate({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  String identityKey = 'owner:adult',
  bool adultAllowed = false,
  bool sourceNsfw = false,
}) => ContinueGateSnapshot(
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  identityKey: identityKey,
  adultAllowed: adultAllowed,
  sourceNsfw: sourceNsfw,
);

ContinueDecision decide(
  ContinueGateSnapshot g,
  ContinueClassification c, {
  bool entryComplete = true,
  bool sourceInstalled = true,
  bool hasEpisodeMatch = true,
  bool playerReady = true,
}) => decideContinue(
  gate: g,
  classification: c,
  entryComplete: entryComplete,
  sourceInstalled: sourceInstalled,
  hasEpisodeMatch: hasEpisodeMatch,
  playerReady: playerReady,
);

Episode ep(String id, double? number) => Episode(
  id: EntityId(id),
  title: 'Episode $number',
  number: number,
  url: WebUrl('https://example.invalid/$id'),
);

void main() {
  group('classifyContinueTarget', () {
    test('clean genres prove safe', () {
      expect(
        classifyContinueTarget(
          isAdult: false,
          genres: const ['Action', 'Drama'],
          title: 'A Show',
        ),
        ContinueClassification.knownSafe,
      );
    });

    test('adult flag, adult genre and marked titles are adult', () {
      expect(
        classifyContinueTarget(
          isAdult: true,
          genres: const ['Action'],
          title: 'A Show',
        ),
        ContinueClassification.adult,
      );
      expect(
        classifyContinueTarget(
          isAdult: false,
          genres: const ['Action', 'Hentai'],
          title: 'A Show',
        ),
        ContinueClassification.adult,
      );
      expect(
        classifyContinueTarget(
          isAdult: false,
          genres: const ['Comedy'],
          title: 'Sex Education',
        ),
        ContinueClassification.adult,
      );
      expect(
        classifyContinueTarget(
          isAdult: false,
          genres: const ['Comedy'],
          title: 'Clean Copy',
          englishTitle: 'Adult Alias',
        ),
        ContinueClassification.adult,
      );
    });

    test('no genre evidence is unknown, never safe', () {
      for (final genres in const [
        <String>[],
        ['Unknown'],
        ['TBA', 'N/A', '  '],
      ]) {
        expect(
          classifyContinueTarget(
            isAdult: false,
            genres: genres,
            title: 'A Show',
          ),
          ContinueClassification.unknown,
          reason: '$genres',
        );
      }
    });
  });

  group('continueAdultAllowedForSource', () {
    test('each ecosystem follows only its own switch', () {
      bool allowed(
        SourceId s, {
        bool nsfw = false,
        bool meta = false,
        bool ani = false,
      }) => continueAdultAllowedForSource(
        s,
        nsfwSources: nsfw,
        adultMetadata: meta,
        showNsfwAniyomi: ani,
      );
      expect(allowed(ZmodeIds.sourceId, meta: true), isTrue);
      expect(allowed(ZmodeIds.sourceId, nsfw: true, ani: true), isFalse);
      expect(allowed(const SourceId('ani:123'), ani: true), isTrue);
      expect(allowed(const SourceId('ani:123'), nsfw: true), isFalse);
      expect(allowed(const SourceId('cs:Foo'), nsfw: true), isTrue);
      expect(allowed(const SourceId('some-js'), meta: true), isFalse);
    });
  });

  group('decideContinue', () {
    test('known-safe plays directly', () {
      expect(
        decide(gate(), ContinueClassification.knownSafe),
        ContinueDecision.play,
      );
    });

    test('Kids, incognito and unloaded identity never autoplay', () {
      for (final g in [
        gate(isKids: true),
        gate(isKids: true, adultAllowed: true),
        gate(incognito: true),
        gate(incognito: true, adultAllowed: true),
        gate(identityLoaded: false),
        gate(identityLoaded: false, adultAllowed: true),
      ]) {
        expect(
          decide(g, ContinueClassification.knownSafe),
          ContinueDecision.blocked,
        );
        expect(
          decide(g, ContinueClassification.adult),
          ContinueDecision.blocked,
        );
      }
    });

    test('adult plays only under its adult switch, else Detail', () {
      expect(
        decide(gate(), ContinueClassification.adult),
        ContinueDecision.detail,
      );
      expect(
        decide(gate(adultAllowed: true), ContinueClassification.adult),
        ContinueDecision.play,
      );
    });

    test('unknown classification falls back to Detail', () {
      expect(
        decide(gate(adultAllowed: true), ContinueClassification.unknown),
        ContinueDecision.detail,
      );
    });

    test('incomplete entry, gone source or unmatched episode '
        'falls back to Detail', () {
      expect(
        decide(gate(), ContinueClassification.knownSafe,
            entryComplete: false),
        ContinueDecision.detail,
      );
      expect(
        decide(gate(), ContinueClassification.knownSafe,
            sourceInstalled: false),
        ContinueDecision.detail,
      );
      expect(
        decide(gate(), ContinueClassification.knownSafe,
            hasEpisodeMatch: false),
        ContinueDecision.detail,
      );
      expect(
        decide(gate(), ContinueClassification.knownSafe,
            playerReady: false),
        ContinueDecision.detail,
      );
    });
  });

  group('ContinueGateSnapshot equality (flip detection)', () {
    test('identical readings are equal', () {
      expect(gate(), gate());
      expect(gate().hashCode, gate().hashCode);
    });

    test('any flip invalidates the snapshot', () {
      final before = gate();
      for (final after in [
        gate(isKids: true),
        gate(incognito: true),
        gate(identityLoaded: false),
        gate(identityKey: 'owner:other-adult'),
        gate(identityKey: 'other-owner:adult'),
        gate(adultAllowed: true),
        gate(sourceNsfw: true),
      ]) {
        expect(after, isNot(before));
      }
      final adultBefore = gate(adultAllowed: true);
      expect(gate(adultAllowed: false), isNot(adultBefore));
    });
  });

  group('continueEpisodeIndex', () {
    final episodes = [ep('a', 1), ep('b', 2), ep('c', 3)];

    test('exact id wins', () {
      expect(
        continueEpisodeIndex(episodes,
            episodeId: const EpisodeId('b'), episodeNumber: 3),
        1,
      );
    });

    test('unique number is the regenerated-id fallback', () {
      expect(
        continueEpisodeIndex(episodes,
            episodeId: const EpisodeId('gone'), episodeNumber: 3),
        2,
      );
      expect(
        continueEpisodeIndex(episodes,
            episodeId: const EpisodeId(''), episodeNumber: 1),
        0,
      );
    });

    test('repeated number or no match never guesses', () {
      final repeated = [ep('a', 1), ep('b', 1), ep('c', 2)];
      expect(
        continueEpisodeIndex(repeated,
            episodeId: const EpisodeId('gone'), episodeNumber: 1),
        -1,
      );
      expect(
        continueEpisodeIndex(episodes,
            episodeId: const EpisodeId('gone'), episodeNumber: 99),
        -1,
      );
      expect(
        continueEpisodeIndex(episodes,
            episodeId: const EpisodeId('gone'), episodeNumber: null),
        -1,
      );
      expect(
        continueEpisodeIndex(const [],
            episodeId: const EpisodeId('a'), episodeNumber: 1),
        -1,
      );
    });
  });

  group('classifyContinueTarget review regressions', () {
    ContinueClassification classify(
      List<String> genres, {
      bool sourceNsfw = false,
      String? nativeTitle,
      List<String> synonyms = const [],
      List<String> tags = const [],
    }) => classifyContinueTarget(
      isAdult: false,
      genres: genres,
      title: 'A Show',
      nativeTitle: nativeTitle,
      synonyms: synonyms,
      tags: tags,
      sourceNsfw: sourceNsfw,
    );

    test('HIGH-1: NSFW-flagged source is adult however clean '
        'the detail, and needs its switch to play', () {
      final c = classify(const ['Action', 'Drama'], sourceNsfw: true);
      expect(c, ContinueClassification.adult);
      expect(decide(gate(sourceNsfw: true), c), ContinueDecision.detail);
      expect(
        decide(gate(sourceNsfw: true, adultAllowed: true), c),
        ContinueDecision.play,
      );
    });

    test('MEDIUM-1: weak genre evidence alone is unknown', () {
      for (final genres in const [
        ['Anime'],
        ['Ongoing'],
        ['TV'],
        ['2024'],
        ['Other'],
        ['General'],
        ['PG-13'],
        ['16+'],
        ['Ecchi'],
        ['Harem'],
        ['Foobar'],
        ['Action', 'Foobar'],
        ['Action', 'Ecchi'],
        ['Action', '16+'],
      ]) {
        expect(
          classify(genres),
          ContinueClassification.unknown,
          reason: '$genres',
        );
      }
    });

    test('MEDIUM-1: adult rating markers in genres are adult', () {
      for (final genres in const [
        ['R17+'],
        ['17+'],
        ['Rx'],
        ['TV-MA'],
        ['R'],
        ['NC-17'],
        ['18+'],
        ['Action', 'R17+'],
      ]) {
        expect(
          classify(genres),
          ContinueClassification.adult,
          reason: '$genres',
        );
      }
    });

    test('MEDIUM-1: real clean catalogue genres still prove safe', () {
      for (final genres in const [
        ['Action', 'Anime'],
        ['Action', '2024', 'Ongoing'],
        ['Action, Adventure'],
        ['Aksi', 'Petualangan'],
        ['Sci-Fi'],
        ['Science Fiction'],
        ['Slice of Life'],
        ['Mahou Shoujo'],
        ['Young Adult'],
        ['Adult Cast', 'Action'],
        ['Action', 'PG-13'],
        ['Animation', 'Family'],
        ['Shounen', 'Martial Arts'],
      ]) {
        expect(
          classify(genres),
          ContinueClassification.knownSafe,
          reason: '$genres',
        );
      }
    });

    test('LOW-1: native title, synonyms and tags are '
        'marker-checked', () {
      expect(
        classify(const ['Action'], nativeTitle: 'Hentai Alias'),
        ContinueClassification.adult,
      );
      expect(
        classify(const ['Action'], synonyms: const ['Clean', 'Adult Alias']),
        ContinueClassification.adult,
      );
      expect(
        classify(const ['Action'], tags: const ['Nudity']),
        ContinueClassification.adult,
      );
      expect(
        classify(const ['Action'], tags: const ['Sexual Content']),
        ContinueClassification.adult,
      );
      expect(
        classify(const ['Action'], tags: const ['Ecchi']),
        ContinueClassification.unknown,
      );
      expect(
        classify(const ['Action'], synonyms: const ['Ecchi Days']),
        ContinueClassification.unknown,
      );
    });
  });

  group('continueEpisodeIndex duplicate ids (LOW-2)', () {
    final dup = [ep('x', 1), ep('x', 2)];

    test('saved number narrows duplicate ids', () {
      expect(
        continueEpisodeIndex(dup,
            episodeId: const EpisodeId('x'), episodeNumber: 2),
        1,
      );
      expect(
        continueEpisodeIndex(dup,
            episodeId: const EpisodeId('x'), episodeNumber: 1),
        0,
      );
    });

    test('ambiguous duplicate id never guesses the first', () {
      expect(
        continueEpisodeIndex(dup,
            episodeId: const EpisodeId('x'), episodeNumber: null),
        -1,
      );
      expect(
        continueEpisodeIndex(dup,
            episodeId: const EpisodeId('x'), episodeNumber: 3),
        -1,
      );
      final dupBoth = [ep('x', 1), ep('x', 1)];
      expect(
        continueEpisodeIndex(dupBoth,
            episodeId: const EpisodeId('x'), episodeNumber: 1),
        -1,
      );
    });
  });
}
