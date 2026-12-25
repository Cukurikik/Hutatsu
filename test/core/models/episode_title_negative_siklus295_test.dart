import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/episode_title.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode _ep(double? number, [String title = 'Real Name']) => Episode(
      id: const EntityId('x'),
      title: title,
      number: number,
      url: const WebUrl('zm://a/ep/1'),
    );

void main() {
  group('siklus295 episode_title negative/huge number', () {
    test('negative numbers are numberless, never Episode -3', () {
      for (final n in [-3.0, -1.0]) {
        expect(episodeNumberInt(_ep(n)), isNull);
        expect(episodeDisplayTitle(_ep(n)), 'Real Name');
        expect(episodePresenceDetails(_ep(n)), 'Real Name');
      }
    });

    test('huge integral numbers never saturate into a fake number', () {
      for (final n in [100000.0, 1e20]) {
        expect(episodeNumberInt(_ep(n)), isNull);
        expect(episodePresenceDetails(_ep(n)), 'Real Name');
      }
    });

    test('special zero and sane numbers still read exactly', () {
      expect(episodeNumberInt(_ep(0)), 0);
      expect(episodePresenceDetails(_ep(0)), 'Episode 0 · Real Name');
      expect(episodeNumberInt(_ep(1)), 1);
      expect(episodeNumberInt(_ep(99999)), 99999);
      expect(episodeNumberInt(_ep(3.5)), isNull);
      expect(episodeNumberInt(_ep(double.infinity)), isNull);
      expect(episodeNumberInt(_ep(null)), isNull);
    });
  });
}
