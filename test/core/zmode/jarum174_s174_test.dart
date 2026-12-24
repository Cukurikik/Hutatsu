import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';

void main() {
  group('jarum174 zmode_ids fail-closed', () {
    test('negative episode in a corrupt zm url parses as null', () {
      expect(
        ZmodeIds.parseEpisode(WebUrl('zm://anime/mal:5114/ep/-3')),
        isNull,
      );
      expect(
        ZmodeIds.parseEpisode(WebUrl('zm://manga/mal:2/ep/-1')),
        isNull,
      );
    });

    test('whitespace show id parses as null', () {
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/ ')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/mal: 5114')), isNull);
      expect(
        ZmodeIds.parseEpisode(WebUrl('zm://anime/ /ep/1')),
        isNull,
      );
    });

    test('legit values are preserved exactly', () {
      const fma = ZCanonical(ZKind.anime, EntityId('mal:5114'));
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/mal:5114')), fma);
      expect(
        ZmodeIds.parseShow(WebUrl('zm://anime/mal:5114/ep/7')),
        fma,
      );
      final zero = ZmodeIds.parseEpisode(
        WebUrl('zm://manga/mal:2/ep/0'),
      );
      expect(zero?.episode, 0);
      final one = ZmodeIds.parseEpisode(
        WebUrl('zm://movie/tmdb:438631/ep/1'),
      );
      expect(one?.episode, 1);
      expect(one?.show.id, 'tmdb:438631');
    });
  });
}
