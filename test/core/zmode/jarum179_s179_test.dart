import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';

void main() {
  group('jarum179 zmode_ids corrupt id fail-closed', () {
    test('id without a catalogue prefix parses as null', () {
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/123')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/foo')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://movie/438631')), isNull);
    });

    test('non-numeric, empty, zero or overflowing suffix is null', () {
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/al:abc')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/al:')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/mal:0')), isNull);
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/mal:-5')), isNull);
      expect(
        ZmodeIds.parseShow(
          WebUrl('zm://anime/al:99999999999999999999999999'),
        ),
        isNull,
      );
      expect(
        ZmodeIds.parseEpisode(WebUrl('zm://anime/al:abc/ep/1')),
        isNull,
      );
    });

    test('legit values are preserved exactly', () {
      const fma = ZCanonical(ZKind.anime, EntityId('mal:5114'));
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/mal:5114')), fma);
      expect(ZmodeIds.parseShow(WebUrl('zm://anime/mal:5114/ep/7')), fma);
      expect(
        ZmodeIds.parseShow(WebUrl('zm://movie/tmdb:438631'))?.id,
        'tmdb:438631',
      );
      expect(
        ZmodeIds.parseShow(WebUrl('zm://manga/al:30013'))?.id,
        'al:30013',
      );
      final zero = ZmodeIds.parseEpisode(WebUrl('zm://manga/mal:2/ep/0'));
      expect(zero?.episode, 0);
    });
  });
}
