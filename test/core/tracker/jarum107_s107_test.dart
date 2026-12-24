// S107 jarum107: trackerCountText non-finite
// (Infinity/-Infinity/NaN) throw UnsupportedError
// dari truncate(), bukan null fail-closed seperti
// trackerScore10/trackerFiniteDoubleText. Rantai
// nyata: retry-store decode penanda nonfinite:
// jadi double non-finite di args, hub replay
// progress/episode/season lewat definisi ini.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

void main() {
  group('jarum107 trackerCountText non-finite', () {
    test('Infinity/-Infinity/NaN jadi null, bukan throw', () {
      expect(trackerCountText(double.infinity), isNull);
      expect(trackerCountText(double.negativeInfinity), isNull);
      expect(trackerCountText(double.nan), isNull);
    });
    test('pin utuh: sah tetap, tak sah tetap null', () {
      expect(trackerCountText(0), 0);
      expect(trackerCountText(12), 12);
      expect(trackerCountText(12.0), 12);
      expect(trackerCountText('12'), 12);
      expect(trackerCountText('0'), 0);
      expect(trackerCountText(-3), isNull);
      expect(trackerCountText(1.5), isNull);
      expect(trackerCountText('+3'), isNull);
      expect(trackerCountText('0x10'), isNull);
      expect(trackerCountText(null), isNull);
    });
  });
}
