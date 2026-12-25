// Pin119 RB4 yuzu: smart queue artist diversity must see
// every credited artist, not only the first.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_smart_queue.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track(String id, List<String> artists) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: artists,
  trackJson: {'id': id},
);

void main() {
  group('pin119 echoSmartQueueOrder multi-artist diversity', () {
    test('co-artist of current track is pushed later', () {
      final current = _track('now', ['A', 'B']);
      final upcoming = [
        _track('b1', ['B']),
        _track('c1', ['C']),
      ];
      expect(echoSmartQueueOrder(upcoming, current: current), [1, 0]);
    });

    test('co-artist repeat counts after a multi-artist pick', () {
      final upcoming = [
        _track('ab', ['A', 'B']),
        _track('b1', [' b ']),
        _track('c1', ['C']),
      ];
      // First pick ties keep order (ab). Then b1 repeats a
      // credited artist of ab, so c1 must come before b1.
      expect(echoSmartQueueOrder(upcoming), [0, 2, 1]);
    });

    test('single-artist order is unchanged', () {
      final current = _track('now', ['A']);
      final upcoming = [
        _track('a2', ['A']),
        _track('b1', ['B']),
        _track('c1', ['C']),
      ];
      final order = echoSmartQueueOrder(upcoming, current: current);
      expect(order, [1, 0, 2]);
      expect(order.toSet(), {0, 1, 2});
    });
  });
}
