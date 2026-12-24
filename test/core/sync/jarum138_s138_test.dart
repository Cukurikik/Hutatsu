// jarum138: stamp personal annotation non-finite tidak boleh throw
// UnsupportedError mentah. Doc _parseField: field invalid dibuang,
// sibling sah utuh; validasi lokal malformed = SyncException.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/personal_annotation_sync.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  group('jarum138 stamp personal non-finite dibuang fail-closed', () {
    test('wire at 1e999/NaN/Infinity dibuang, sibling sah utuh', () {
      final wire = jsonDecode(
        '{"v":1,'
        '"rating":{"value":9,"at":1e999,"origin":"dev-a"},'
        '"note":{"value":"ok","at":1000,"origin":"dev-a"}}',
      );
      final parsed = personalAnnotationFromWire(wire, nowMs: 100000);
      expect(parsed?.visibleRating, isNull);
      expect(parsed?.visibleNote, 'ok');

      for (final at in [double.nan, double.infinity, double.negativeInfinity]) {
        final only = personalAnnotationFromWire({
          'v': 1,
          'note': {'value': 'x', 'at': at, 'origin': 'dev-a'},
        }, nowMs: 100000);
        expect(only, isNull, reason: '$at');
      }
    });

    test('validasi lokal at non-finite SyncException invalid_request', () {
      expect(
        () => validatePersonalFieldsInPayload({
          kPersonalFieldsKey: {
            'v': 1,
            'note': {
              'value': 'x',
              'at': double.infinity,
              'origin': 'dev-a',
            },
          },
        }),
        throwsA(
          isA<SyncException>().having((e) => e.code, 'code', 'invalid_request'),
        ),
      );
    });

    test('stamp sah utuh termasuk double integral', () {
      final parsed = personalAnnotationFromWire({
        'v': 1,
        'rating': {'value': 8.5, 'at': 1000.0, 'origin': 'dev-a'},
        'note': {'value': 'ok', 'at': 2000, 'origin': 'dev-a'},
      }, nowMs: 100000);
      expect(parsed?.visibleRating, 8.5);
      expect(parsed?.visibleNote, 'ok');
      expect(parsed?.note?.updatedAtMs, 2000);
    });
  });
}
