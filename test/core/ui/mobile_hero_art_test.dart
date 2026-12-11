import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/mobile_hero_art.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test(
    'Stremio uses addon background even when its poster is hosted on TMDB',
    () {
      const poster = 'https://image.tmdb.org/t/p/w500/poster.jpg';
      const backdrop = 'https://addon.example/background.jpg';
      expect(mobileHeroArt(ImageUrl(poster), ImageUrl(backdrop), sourceId: SourceId('stremio')), backdrop);
      expect(mobileHeroArt(ImageUrl(poster), null, sourceId: SourceId('stremio')), poster);
      expect(mobileHeroArt(ImageUrl(poster), ImageUrl('  '), sourceId: SourceId('stremio')), poster);
      expect(mobileHeroArt(null, null, sourceId: SourceId('stremio')), isNull);
      expect(
        mobileHeroArt(ImageUrl(poster), ImageUrl(backdrop), sourceId: SourceId('tmdb')),
        contains('/original/poster.jpg'),
      );
    },
  );

  test(
    'wide Stremio heroes keep full-HD decode while other providers stay unchanged',
    () {
      expect(mobileHeroDecodeWidth(SourceId('stremio'), 1080), 1920);
      expect(mobileHeroDecodeWidth(SourceId('stremio'), 2560), 2560);
      expect(mobileHeroDecodeWidth(SourceId('tmdb'), 1080), 1080);
      expect(mobileHeroDecodeWidth(SourceId('cs:source'), 1080), 1080);
    },
  );

  test('detail tint uses the poster then falls back to the backdrop', () {
    const poster = 'https://image.tmdb.org/t/p/w500/poster.jpg';
    const backdrop = 'https://image.tmdb.org/t/p/w780/backdrop.jpg';
    expect(adaptiveArtUrl(ImageUrl(poster), ImageUrl(backdrop)), poster);
    expect(adaptiveArtUrl(null, ImageUrl(backdrop)), backdrop);
    expect(adaptiveArtUrl(ImageUrl(''), ImageUrl(backdrop)), backdrop);
    expect(adaptiveArtUrl(ImageUrl('  '), ImageUrl(backdrop)), backdrop);
    expect(adaptiveArtUrl(ImageUrl(poster), null), poster);
    expect(adaptiveArtUrl(null, null), isNull);
    expect(mobileHeroArt(ImageUrl(poster), ImageUrl(backdrop)), contains('/original/poster.jpg'));
  });

  test('uses original-size TMDB portrait art for tall mobile heroes', () {
    expect(
      mobileHeroArt(
        ImageUrl('https://image.tmdb.org/t/p/w500/poster.jpg'),
        ImageUrl('https://image.tmdb.org/t/p/w780/backdrop.jpg'),
      ),
      'https://image.tmdb.org/t/p/original/poster.jpg',
    );
  });

  test('keeps the wide image when TMDB has no portrait', () {
    expect(
      mobileHeroArt(null, ImageUrl('https://image.tmdb.org/t/p/w780/backdrop.jpg')),
      'https://image.tmdb.org/t/p/w780/backdrop.jpg',
    );
  });

  test('does not change non-TMDB artwork', () {
    expect(
      mobileHeroArt(ImageUrl('https://anime/cover.jpg'), ImageUrl('https://anime/banner.jpg')),
      'https://anime/banner.jpg',
    );
  });

  group('homeHeroArt', () {
    const poster = 'https://image.tmdb.org/t/p/w500/poster.jpg';
    const backdrop = 'https://image.tmdb.org/t/p/w780/backdrop.jpg';

    test('asks TMDB for the backdrop at full size', () {
      expect(
        homeHeroArt(ImageUrl(poster), ImageUrl(backdrop)),
        'https://image.tmdb.org/t/p/original/backdrop.jpg',
      );
    });

    test('prefers the plain backdrop so no title is printed in the art', () {
      expect(
        homeHeroArt(ImageUrl('https://a/cover.jpg'), ImageUrl('https://a/banner.jpg')),
        'https://a/banner.jpg',
      );
    });

    test('falls back to the poster, upgraded for the tall card', () {
      expect(homeHeroArt(ImageUrl(poster), null), contains('/original/poster.jpg'));
      expect(homeHeroArt(ImageUrl(poster), ImageUrl('  ')), contains('/original/poster.jpg'));
      expect(homeHeroArt(ImageUrl('https://a/cover.jpg'), null), 'https://a/cover.jpg');
    });

    test('nothing at all gives nothing', () {
      expect(homeHeroArt(null, null), isNull);
      expect(homeHeroArt(ImageUrl(''), ImageUrl('')), '');
    });
  });
}
