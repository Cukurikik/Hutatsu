import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/anime_release_filename.dart';

void main() {
  group('AnimeReleaseFilename.parse', () {
    test('fansub name: group/title/year/episode/resolution', () {
      final parsed = AnimeReleaseFilename.parse(
        '[TaigaSubs]_Toradora!_(2008)_-_01v2_-_Tiger_and_Dragon_'
        '[1280x720_H.264_FLAC][1234ABCD].mkv',
      );
      expect(parsed.recognized, isTrue);
      expect(parsed.title, 'Toradora!');
      expect(parsed.episode, 1);
      expect(parsed.year, 2008);
      expect(parsed.resolutionHeight, 720);
      expect(parsed.releaseGroup, 'TaigaSubs');
      expect(parsed.episodeTitle, 'Tiger and Dragon');
      expect(parsed.fileExtension, 'mkv');
      expect(parsed.adultMarked, isFalse);
    });

    test('season/episode/resolution from SxxExx name', () {
      final parsed = AnimeReleaseFilename.parse(
        'Frieren S02E05 1080p WEB-DL.mkv',
      );
      expect(parsed.title, 'Frieren');
      expect(parsed.season, 2);
      expect(parsed.episode, 5);
      expect(parsed.resolutionHeight, 1080);
      // Technical leftover is not an episode title.
      expect(parsed.episodeTitle, isNull);
    });

    test('fractional special episode kept', () {
      final parsed = AnimeReleaseFilename.parse(
        '[Group] Title - 12.5 [2160p].mkv',
      );
      expect(parsed.episode, 12.5);
      expect(parsed.resolutionHeight, 2160);
    });

    test('dimension resolution and source', () {
      final parsed = AnimeReleaseFilename.parse(
        'Title - 01 [BD 1920x1080].mkv',
      );
      expect(parsed.resolutionHeight, 1080);
      expect(parsed.source, 'BD');
    });

    test('explicit episode range keeps both ends', () {
      final parsed = AnimeReleaseFilename.parse(
        '[G] Show - 01-12 [1080p].mkv',
      );
      expect(parsed.episode, 1);
      expect(parsed.episodeEnd, 12);
    });

    test('control characters become spaces, never join words', () {
      final parsed = AnimeReleaseFilename.parse(
        'Show\nInjected - 01.mkv',
      );
      expect(parsed.title, 'Show Injected');
    });

    test('bare non-media name is unknown, title not invented', () {
      final parsed = AnimeReleaseFilename.parse('random file name.txt');
      expect(parsed.recognized, isFalse);
      expect(parsed.title, isNull);
      expect(parsed.episode, isNull);
    });

    test('empty and over-cap input are unknown', () {
      expect(AnimeReleaseFilename.parse('').recognized, isFalse);
      expect(AnimeReleaseFilename.parse('   ').recognized, isFalse);
      final long = '${'a' * 600} - 01 [1080p].mkv';
      expect(AnimeReleaseFilename.parse(long).recognized, isFalse);
    });

    test('path directories never leak into title', () {
      final parsed = AnimeReleaseFilename.parse(
        '/home/user/secret/Frieren - 03 [720p].mkv',
      );
      expect(parsed.title, 'Frieren');
      expect(parsed.logLabel(), isNot(contains('secret')));
    });

    test('control/bidi/zero-width characters are stripped', () {
      final parsed = AnimeReleaseFilename.parse(
        '[Group] Fri\u202Eeren\u200B - 03 [720p].mkv',
      );
      expect(parsed.title, isNotNull);
      expect(parsed.title, isNot(contains('\u202E')));
      expect(parsed.title, isNot(contains('\u200B')));
      expect(parsed.logLabel(), isNot(contains('\u202E')));
    });

    test('missing fields stay null instead of guessed', () {
      final parsed = AnimeReleaseFilename.parse('Frieren.mkv');
      expect(parsed.recognized, isTrue);
      expect(parsed.episode, isNull);
      expect(parsed.season, isNull);
      expect(parsed.resolutionHeight, isNull);
      expect(parsed.releaseGroup, isNull);
    });
  });

  group('display/log gates fail closed', () {
    test('adult-marked title hidden without adult allowance', () {
      final parsed = AnimeReleaseFilename.parse(
        '[Group] Hentai Title - 01 [1080p].mkv',
      );
      expect(parsed.adultMarked, isTrue);
      expect(
        parsed.displayTitle(
          kids: false,
          incognito: false,
          adultContentAllowed: false,
        ),
        isNull,
      );
      expect(parsed.logLabel(), isNot(contains('Hentai')));
      expect(
        parsed.displayTitle(
          kids: false,
          incognito: false,
          adultContentAllowed: true,
        ),
        isNotNull,
      );
      // Kids never shows it, allowance or not.
      expect(
        parsed.displayTitle(
          kids: true,
          incognito: false,
          adultContentAllowed: true,
          verifiedNonAdult: true,
        ),
        isNull,
      );
    });

    test('kids/incognito need independent non-adult verification', () {
      final parsed = AnimeReleaseFilename.parse(
        '[SubsPlease] Frieren - 12 (1080p).mkv',
      );
      expect(
        parsed.displayTitle(
          kids: true,
          incognito: false,
          adultContentAllowed: false,
        ),
        isNull,
      );
      expect(
        parsed.displayTitle(
          kids: false,
          incognito: true,
          adultContentAllowed: false,
        ),
        isNull,
      );
      expect(
        parsed.displayTitle(
          kids: true,
          incognito: false,
          adultContentAllowed: false,
          verifiedNonAdult: true,
        ),
        'Frieren',
      );
      expect(parsed.logLabel(kids: true), 'anime-file ep12');
      expect(parsed.logLabel(), 'Frieren ep12');
    });
  });
}
