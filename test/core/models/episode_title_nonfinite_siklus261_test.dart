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
  group('siklus261 episode_title non-finite number', () {
    test('infinite number is numberless, never throws', () {
      for (final n in [double.infinity, double.negativeInfinity]) {
        expect(episodeNumberInt(_ep(n)), isNull);
        expect(episodeDisplayTitle(_ep(n)), 'Real Name');
        expect(episodePresenceDetails(_ep(n)), 'Real Name');
      }
    });

    test('carryEpisodeDisplayMeta survives infinite numbers', () {
      final next = [_ep(double.infinity, 'Episode 1')];
      final out = carryEpisodeDisplayMeta(
        [_ep(double.infinity, 'Catalogue Name')],
        next,
      );
      expect(identical(out, next), isTrue);
    });

    test('finite and NaN behaviour unchanged', () {
      expect(episodeNumberInt(_ep(3)), 3);
      expect(episodePresenceDetails(_ep(3)), 'Episode 3 · Real Name');
      expect(episodeNumberInt(_ep(3.5)), isNull);
      expect(episodeNumberInt(_ep(double.nan)), isNull);
      expect(episodePresenceDetails(_ep(double.nan)), 'Real Name');
      expect(episodeNumberInt(_ep(null)), isNull);
    });
  });
}
