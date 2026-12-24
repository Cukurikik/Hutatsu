// S117 jarum117: trackerPositiveId/trackerCountText
// double raksasa tidak eksak lolos jadi id/count
// karangan — JSON 9.223372036854776e18 saturasi
// toInt() ke int64-max, 9007199254740993.0 terbulatkan
// ke 9007199254740992 (entri lain). Jujur: 1e30 sudah
// null (truncate tak sama), string raksasa null.
// Fix batas double eksak 2^53-1; int/string eksak dan
// pin S91/S107/S108 utuh.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

void main() {
  group('jarum117 double raksasa tracker', () {
    test('double di atas batas eksak jadi null, bukan saturasi', () {
      final j = jsonDecode(
          '{"id":9.223372036854776e18,"n":9007199254740993.0}')
          as Map<String, dynamic>;
      expect(trackerPositiveId(j['id']), isNull);
      expect(trackerPositiveId(j['n']), isNull);
      expect(trackerPositiveIdText(j['id']), isNull);
      expect(trackerCountText(j['id']), isNull);
      expect(trackerCountText(9007199254740992.0), isNull);
    });
    test('pin utuh: eksak/int/string sah, tak sah null', () {
      expect(trackerPositiveId(12.0), 12);
      expect(trackerPositiveId(9007199254740991.0),
          9007199254740991);
      expect(trackerPositiveId(9223372036854775807),
          9223372036854775807);
      expect(trackerPositiveIdText('9007199254740993'),
          9007199254740993);
      expect(trackerCountText(0.0), 0);
      expect(trackerCountText('0'), 0);
      expect(trackerPositiveId(1e30), isNull);
      expect(trackerPositiveId(double.infinity), isNull);
      expect(trackerCountText(double.nan), isNull);
      expect(trackerPositiveId(12.5), isNull);
      expect(trackerPositiveId(-3.0), isNull);
    });
  });
}
