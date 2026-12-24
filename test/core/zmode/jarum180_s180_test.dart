import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';

void main() {
  group('jarum180 zmode_ids kind-prefix coherence fail-closed', () {
    test('movie/tv with an al/mal id parses as null', () {
      expect(ZmodeIds.parseShow(WebUrl('zm://movie/al:123')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://movie/mal:5114')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://tv/al:123')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://tv/mal:5114')), isNull);
      expect(
        ZmodeIds.parseEpisode(WebUrl('zm://movie/al:123/ep/1')),
        isNull,
      );
    });

    test('anime/manga/novel with a tmdb id parses as null', () {
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/tmdb:438631')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://manga/tmdb:438631')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://novel/tmdb:438631')), isNull);
      expect(
        ZmodeIds.parseEpisode(WebUrl('zm://anime/tmdb:438631/ep/1')),
        isNull,
      );
    });

    test('legit coherent values are preserved exactly', () {
      const fma = ZCanonical(ZKind.anime, EntityId('mal:5114'));
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/mal:5114')), fma);
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/mal:5114/ep/7')), fma);
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/al:5114'))?.id, 'al:5114');
      expect(
        ZmodeIds.parseShow(WebUrl('zm://manga/al:30013'))?.id,
        'al:30013',
      );
      expect(
        ZmodeIds.parseShow(WebUrl('zm://novel/mal:30013'))?.id,
        'mal:30013',
      );
      expect(
        ZmodeIds.parseShow(WebUrl('zm://movie/tmdb:438631'))?.id,
        'tmdb:438631',
      );
      expect(
        ZmodeIds.parseShow(WebUrl('zm://tv/tmdb:438631'))?.id,
        'tmdb:438631',
      );
      final zero = ZmodeIds.parseEpisode(WebUrl('zm://manga/mal:2/ep/0'));
      expect(zero?.episode, 0);
    });
  });
}
