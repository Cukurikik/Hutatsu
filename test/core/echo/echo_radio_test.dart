// T7 personal radio: local station from favorites/history
// seeds widened by a discovery pool. Pure fixtures only.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_radio.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track(String id, {String artist = 'A', String? album}) =>
    EchoTrack(
      extensionKey: 'repo@alpha',
      id: id,
      title: 'Song $id',
      artists: [artist],
      album: album,
      trackJson: {'id': id},
    );

EchoHistoryEntry _history(
  String id, {
  String artist = 'A',
  int playCount = 1,
  int playedAtMs = 0,
}) => EchoHistoryEntry(
  track: _track(id, artist: artist),
  playedAtMs: playedAtMs,
  playCount: playCount,
);

List<String> _ids(List<EchoTrack> tracks) => [
  for (final track in tracks) track.id,
];

void main() {
  group('echoPersonalRadioQueue', () {
    test('fail-closed without personal-signal permission', () {
      expect(
        echoPersonalRadioQueue(
          personalSignalsAllowed: false,
          favorites: [_track('a')],
          history: [_history('b')],
          discoveryPool: [_track('c')],
        ),
        isEmpty,
      );
    });

    test('no favorite/history seed means no station', () {
      expect(
        echoPersonalRadioQueue(
          personalSignalsAllowed: true,
          discoveryPool: [_track('a'), _track('b', artist: 'B')],
        ),
        isEmpty,
      );
    });

    test('deduplicates identities across seeds and discovery', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [_track('a')],
        history: [_history('a'), _history('b', artist: 'B')],
        discoveryPool: [_track('a'), _track('b', artist: 'B')],
      );
      expect(_ids(queue).toSet(), {'a', 'b'});
      expect(queue, hasLength(2));
    });

    test('favorite that is also often played leads the station', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [_track('fav', artist: 'F')],
        history: [
          _history('fav', artist: 'F', playCount: 30),
          _history('once', artist: 'O', playCount: 1),
        ],
        discoveryPool: [_track('new', artist: 'N')],
      );
      expect(queue.first.id, 'fav');
      expect(_ids(queue), containsAll(['fav', 'once', 'new']));
    });

    test('discovery by a loved artist beats unrelated discovery', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [
          _track('seed', artist: 'Loved'),
          _track('other', artist: 'Other'),
        ],
        discoveryPool: [
          _track('unrelated', artist: 'Stranger'),
          _track('kin', artist: 'Loved'),
        ],
      );
      expect(_ids(queue).indexOf('kin'),
          lessThan(_ids(queue).indexOf('unrelated')));
    });

    test('recent history beats stale history at equal plays', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        history: [
          _history('recent', artist: 'R', playCount: 3),
          for (var i = 0; i < 25; i++)
            _history('filler$i', artist: 'F$i', playCount: 0),
          _history('stale', artist: 'S', playCount: 3),
        ],
      );
      expect(_ids(queue).indexOf('recent'),
          lessThan(_ids(queue).indexOf('stale')));
    });

    test('diversity avoids back-to-back same artist when possible', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [
          _track('a1', artist: 'A'),
          _track('a2', artist: 'A'),
          _track('a3', artist: 'A'),
        ],
        discoveryPool: [_track('b1', artist: 'B'), _track('c1', artist: 'C')],
      );
      for (var i = 1; i < queue.length; i++) {
        expect(
          queue[i].artists.first == queue[i - 1].artists.first &&
              queue[i].artists.first == 'A',
          isFalse,
          reason: 'positions ${i - 1}/$i repeat artist A',
        );
      }
    });

    test('deterministic, invents nothing, honours limit', () {
      final favorites = [_track('a'), _track('b', artist: 'B')];
      final history = [_history('c', artist: 'C', playCount: 5)];
      final pool = [_track('d', artist: 'D'), _track('e', artist: 'E')];
      List<EchoTrack> build() => echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: favorites,
        history: history,
        discoveryPool: pool,
        limit: 3,
      );
      expect(_ids(build()), _ids(build()));
      expect(build(), hasLength(3));
      expect(_ids(build()).toSet(), isSubsetOf({'a', 'b', 'c', 'd', 'e'}));
      expect(
        echoPersonalRadioQueue(
          personalSignalsAllowed: true,
          favorites: favorites,
          limit: 0,
        ),
        isEmpty,
      );
    });

    test('candidate cap never drops the seeds themselves', () {
      final queue = echoPersonalRadioQueue(
        personalSignalsAllowed: true,
        favorites: [_track('seed', artist: 'Seed')],
        discoveryPool: [
          for (var i = 0; i < 3000; i++) _track('d$i', artist: 'D$i'),
        ],
        limit: 100,
      );
      expect(queue, hasLength(100));
      expect(_ids(queue), contains('seed'));
    });
  });
}

Matcher isSubsetOf(Set<String> allowed) => predicate<Set<String>>(
  (actual) => actual.every(allowed.contains),
  'subset of $allowed',
);
