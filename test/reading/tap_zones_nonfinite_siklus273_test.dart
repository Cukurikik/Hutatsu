import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/tap_zones.dart';

void main() {
  group('siklus273 TapZone.fromJson non-finite bounds', () {
    test('non-finite bounds degrade to null like non-num', () {
      for (final raw in <Map<String, Object?>>[
        {'l': double.negativeInfinity, 't': 0, 'r': double.infinity, 'b': 1, 'a': 'nextPage'},
        {'l': 0, 't': 0, 'r': double.infinity, 'b': 1, 'a': 'nextPage'},
        {'l': 0, 't': double.negativeInfinity, 'r': 1, 'b': 1, 'a': 'nextPage'},
        {'l': 0, 't': 0, 'r': 1, 'b': double.infinity, 'a': 'nextPage'},
        {'l': double.nan, 't': 0, 'r': 1, 'b': 1, 'a': 'nextPage'},
        {'l': 0, 't': 0, 'r': double.nan, 'b': 1, 'a': 'nextPage'},
        {'l': 0, 't': double.nan, 'r': 1, 'b': 1, 'a': 'nextPage'},
        {'l': 0, 't': 0, 'r': 1, 'b': double.nan, 'a': 'nextPage'},
      ]) {
        expect(TapZone.fromJson(raw), isNull, reason: '$raw');
      }
    });

    test('finite, junk and zero-area behaviour unchanged', () {
      final ok = TapZone.fromJson(
        {'l': 0, 't': 0, 'r': 0.5, 'b': 1, 'a': 'nextPage'},
      );
      expect(ok?.bounds, const Rect.fromLTRB(0, 0, 0.5, 1));
      expect(ok?.action, ReaderAction.nextPage);
      expect(ok?.contains(const Offset(0.25, 0.5)), isTrue);
      // Finite out-of-range bounds are not this cycle's seam.
      final oor = TapZone.fromJson(
        {'l': -5, 't': 0, 'r': 5, 'b': 1, 'a': 'nextPage'},
      );
      expect(oor?.bounds, const Rect.fromLTRB(-5, 0, 5, 1));
      expect(
        TapZone.fromJson({'l': '0', 't': 0, 'r': 1, 'b': 1, 'a': 'nextPage'}),
        isNull,
      );
      expect(
        TapZone.fromJson({'l': 0.5, 't': 0, 'r': 0.5, 'b': 1, 'a': 'nextPage'}),
        isNull,
      );
      expect(TapZone.fromJson(null), isNull);
      final unknown = TapZone.fromJson(
        {'l': 0, 't': 0, 'r': 1, 'b': 1, 'a': 'bogus'},
      );
      expect(unknown?.action, ReaderAction.none);
    });
  });
}
