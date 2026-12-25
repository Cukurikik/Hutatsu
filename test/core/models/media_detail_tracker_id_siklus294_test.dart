// Siklus294 pin: a tracker id on the detail row spelled as a
// fractional, non-finite, zero or negative number states no real
// tracker identity. It must read as unknown (null) — never truncated
// into a different title's id, and never throw and crash the whole
// detail. A whole double from a JS-shaped payload (`5114.0`) still
// reads exactly as before, matching media_item.dart since siklus293.

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_detail.dart';

MediaDetail _detail({Object? malId, Object? tmdbId}) =>
    MediaDetail.fromJson(<String, dynamic>{
      'id': 'show-294',
      'title': 'Tracker ids',
      'url': 'https://e.test/show-294',
      'type': 'anime',
      'sourceId': 'src-294',
      'malId': malId,
      'tmdbId': tmdbId,
    });

void main() {
  test('fractional tracker ids state no identity', () {
    final detail = _detail(malId: 5114.5, tmdbId: 1396.1);
    expect(detail.malId, isNull);
    expect(detail.tmdbId, isNull);
  });

  test('non-finite, zero and negative tracker ids read as unknown', () {
    for (final v in <num>[
      double.infinity,
      double.nan,
      -double.infinity,
      0,
      0.0,
      -5,
      -5.0,
    ]) {
      final detail = _detail(malId: v, tmdbId: v);
      expect(detail.malId, isNull, reason: '$v');
      expect(detail.tmdbId, isNull, reason: '$v');
    }
  });

  test('whole tracker ids still read exactly', () {
    final ints = _detail(malId: 5114, tmdbId: 1396);
    expect(ints.malId, 5114);
    expect(ints.tmdbId, 1396);
    final doubles = _detail(malId: 5114.0, tmdbId: 1396.0);
    expect(doubles.malId, 5114);
    expect(doubles.tmdbId, 1396);
    final absent = _detail();
    expect(absent.malId, isNull);
    expect(absent.tmdbId, isNull);
  });
}
