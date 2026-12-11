import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/stremio/stremio_ref.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('StremioRef', () {
    test('round-trips custom item and video ids', () {
      const ref = StremioRef(
        installationId: InstallationId('stremio_1'),
        type: 'series',
        itemId: ItemId('custom:season/one?part=2'),
        videoId: VideoId('custom:season/one?part=2:1:1'),
      );
      final decoded = StremioRef.parse(WebUrl(ref.encode()));
      expect(decoded, ref);
    });

    test('request id prefers the selected video', () {
      const ref = StremioRef(
        installationId: InstallationId('i'),
        type: 'series',
        itemId: ItemId('tt1'),
        videoId: VideoId('tt1:1:2'),
      );
      expect(ref.requestId, 'tt1:1:2');
      expect(ref.withVideo(null).requestId, 'tt1');
    });

    test('encoded ref carries no addon URL or token', () {
      const ref = StremioRef(installationId: InstallationId('i'), type: 'movie', itemId: ItemId('tt1'));
      final encoded = ref.encode();
      expect(encoded, isNot(contains('https')));
      expect(encoded, isNot(contains('token')));
      expect(StremioRef.isRef(WebUrl(encoded)), isTrue);
    });

    test('rejects foreign and incomplete refs', () {
      expect(() => StremioRef.parse(WebUrl('https://x')), throwsFormatException);
      expect(
        () => StremioRef.parse(WebUrl('stremio://ref?v=1&i=x&t=movie')),
        throwsFormatException,
      );
      expect(
        () => StremioRef.parse(WebUrl('stremio://ref?v=9&i=x&t=movie&m=1')),
        throwsFormatException,
      );
    });
  });

  group('saved identity', () {
    test('one external title from two addons shares a saved id', () {
      final a = stremioMediaId(
        type: 'series',
        itemId: ItemId('tt0944947'),
        installationId: InstallationId('a'),
      );
      final b = stremioMediaId(
        type: 'series',
        itemId: ItemId('tt0944947'),
        installationId: InstallationId('b'),
      );
      expect(a, b);
      expect(a, 'series:tt0944947');
    });

    test('type and namespace keep collisions apart', () {
      expect(
        stremioMediaId(type: 'movie', itemId: ItemId('tmdb:1'), installationId: InstallationId('a')),
        isNot(
          stremioMediaId(type: 'series', itemId: ItemId('tmdb:1'), installationId: InstallationId('a')),
        ),
      );
      expect(isVerifiedStremioId(EntityId('tmdb:1')), isTrue);
      expect(isVerifiedStremioId(EntityId('kitsu:1')), isTrue);
      expect(isVerifiedStremioId(EntityId('mal:1')), isTrue);
      expect(isVerifiedStremioId(EntityId('title-1')), isFalse);
    });

    test('custom ids stay scoped to their installation', () {
      final a = stremioMediaId(
        type: 'movie',
        itemId: ItemId('local:7'),
        installationId: InstallationId('a'),
      );
      final b = stremioMediaId(
        type: 'movie',
        itemId: ItemId('local:7'),
        installationId: InstallationId('b'),
      );
      expect(a, isNot(b));
      expect(a, 'movie:a:local:7');
    });

    test('episode ids merge only for verified titles', () {
      expect(
        stremioEpisodeId(
          itemId: ItemId('tt0944947'),
          videoId: VideoId('tt0944947:1:1'),
          installationId: InstallationId('a'),
        ),
        stremioEpisodeId(
          itemId: ItemId('tt0944947'),
          videoId: VideoId('tt0944947:1:1'),
          installationId: InstallationId('b'),
        ),
      );
      expect(
        stremioEpisodeId(
          itemId: ItemId('local:7'),
          videoId: VideoId('local:7:1:1'),
          installationId: InstallationId('a'),
        ),
        isNot(
          stremioEpisodeId(
            itemId: ItemId('local:7'),
            videoId: VideoId('local:7:1:1'),
            installationId: InstallationId('b'),
          ),
        ),
      );
    });

    test('movie type detection accepts film spellings', () {
      expect(isStremioMovieType('movie'), isTrue);
      expect(isStremioMovieType('Movies'), isTrue);
      expect(isStremioMovieType('film'), isTrue);
      expect(isStremioMovieType('series'), isFalse);
      expect(isStremioMovieType('anime'), isFalse);
    });
  });
}
