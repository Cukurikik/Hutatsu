// Pin120 RB4 yuzu: personal radio artist affinity and
// diversity must see every credited artist, not only the
// first (sekelas pin119 smart queue).
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_radio.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track(String id, List<String> artists) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: artists,
  trackJson: {'id': id},
);

List<String> _ids(List<EchoTrack> tracks) => [
  for (final track in tracks) track.id,
];

void main() {
  group('pin120 echoPersonalRadioQueue multi-artist', () {
    test('co-artist back-to-back is penalised, not invisible', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [
          _track('a1', ['A', 'B']),
          _track('a2', ['B']),
        ],
        discoveryPool: [
          _track('c1', ['C']),
        ],
      );
      expect(_ids(queue), ['a1', 'c1', 'a2']);
    });

    test('second-artist affinity lifts kin above unrelated', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [
          _track('seed', ['Other', 'Loved']),
          _track('filler', ['Filler']),
        ],
        discoveryPool: [
          _track('unrelated', ['Stranger']),
          _track('kin', ['Someone', 'Loved']),
        ],
      );
      expect(_ids(queue), ['seed', 'filler', 'kin', 'unrelated']);
    });

    test('single-artist order is exactly the old order', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [
          _track('a1', ['A']),
          _track('a2', ['A']),
        ],
        discoveryPool: [
          _track('b1', ['B']),
        ],
      );
      expect(_ids(queue), ['a1', 'b1', 'a2']);
    });

    test('duplicate credited artist is not counted twice', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [
          _track('rival', ['Rival']),
          _track('dup', ['Loved', ' loved ']),
        ],
        discoveryPool: [
          _track('kin', ['Loved']),
          _track('unrelated', ['Stranger']),
        ],
      );
      expect(_ids(queue), ['rival', 'dup', 'unrelated', 'kin']);
    });
  });
}
