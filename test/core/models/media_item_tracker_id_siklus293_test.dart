// Siklus293 pin: a tracker id spelled as a fractional, non-finite,
// zero or negative number states no real tracker identity. It must
// read as unknown (null) — never truncated into a different title's
// id, and never throw and crash the whole row. A whole double from
// a JS-shaped payload (`5114.0`) still reads exactly as before.

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';

MediaItem _item({Object? malId, Object? anilistId, Object? tmdbId}) =>
    MediaItem.fromJson(<String, dynamic>{
      'id': 'show-293',
      'title': 'Tracker ids',
      'url': 'https://e.test/show-293',
      'type': 'anime',
      'sourceId': 'src-293',
      'malId': malId,
      'anilistId': anilistId,
      'tmdbId': tmdbId,
    });

void main() {
  test('fractional tracker ids state no identity', () {
    final item = _item(malId: 5114.5, anilistId: 16498.9, tmdbId: 1396.1);
    expect(item.malId, isNull);
    expect(item.anilistId, isNull);
    expect(item.tmdbId, isNull);
  });

  test('non-finite, zero and negative tracker ids read as unknown', () {
    for (final v in <num>[double.infinity, double.nan, -double.infinity, 0, 0.0, -5, -5.0]) {
      final item = _item(malId: v, anilistId: v, tmdbId: v);
      expect(item.malId, isNull, reason: '$v');
      expect(item.anilistId, isNull, reason: '$v');
      expect(item.tmdbId, isNull, reason: '$v');
    }
  });

  test('whole tracker ids still read exactly', () {
    final ints = _item(malId: 5114, anilistId: 16498, tmdbId: 1396);
    expect(ints.malId, 5114);
    expect(ints.anilistId, 16498);
    expect(ints.tmdbId, 1396);
    final doubles = _item(malId: 5114.0, anilistId: 16498.0, tmdbId: 1396.0);
    expect(doubles.malId, 5114);
    expect(doubles.anilistId, 16498);
    expect(doubles.tmdbId, 1396);
    final absent = _item();
    expect(absent.malId, isNull);
    expect(absent.anilistId, isNull);
    expect(absent.tmdbId, isNull);
  });
}
