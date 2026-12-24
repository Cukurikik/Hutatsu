// S108 jarum108: trackerPositiveId double non-finite
// (Infinity/-Infinity/NaN) throw UnsupportedError dari
// truncate(), bukan null fail-closed seperti
// trackerCountText S107. Rantai nyata:
// trackerPositiveIdText mendelegasikan ke definisi ini,
// dipakai id Simkl/MangaBaka/MAL/BetaSeries; satu id
// non-finite membunuh parse, bukan baris dibuang.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

void main() {
  group('jarum108 trackerPositiveId non-finite', () {
    test('Infinity/-Infinity/NaN jadi null, bukan throw', () {
      expect(trackerPositiveId(double.infinity), isNull);
      expect(trackerPositiveId(double.negativeInfinity), isNull);
      expect(trackerPositiveId(double.nan), isNull);
      expect(trackerPositiveIdText(double.infinity), isNull);
      expect(trackerPositiveIdText(double.nan), isNull);
    });
    test('pin utuh: sah tetap, tak sah tetap null', () {
      expect(trackerPositiveId(12), 12);
      expect(trackerPositiveId(12.0), 12);
      expect(trackerPositiveId(0), isNull);
      expect(trackerPositiveId(-3), isNull);
      expect(trackerPositiveId(1.5), isNull);
      expect(trackerPositiveId('12'), isNull);
      expect(trackerPositiveIdText('12'), 12);
      expect(trackerPositiveIdText('0'), isNull);
      expect(trackerPositiveIdText(null), isNull);
    });
  });
}
