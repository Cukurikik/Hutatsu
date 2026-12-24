import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/android_share_target.dart';

void main() {
  group('pin183 parsePending createdAtMs korup fail-closed', () {
    test('non-finite createdAtMs tidak membunuh daftar pending', () {
      final items = AndroidShareItem.parsePending(<Object?>[
        {'value': 'Frieren', 'createdAtMs': double.infinity},
        {'value': 'Bocchi', 'createdAtMs': double.nan},
        {'value': 'Spy', 'createdAtMs': 5},
      ]);
      expect(items.length, 3);
      for (final e in items.where((e) => e.value != 'Spy')) {
        expect(e.createdAtMs, 0);
      }
      expect(items.last.value, 'Spy');
      expect(items.last.createdAtMs, 5);
    });

    test('createdAtMs negatif jadi 0, nilai sah persis dipertahankan', () {
      final items = AndroidShareItem.parsePending(<Object?>[
        {'value': 'Neg', 'createdAtMs': -9999},
        {'value': 'Zero', 'createdAtMs': 0},
        {'value': 'Real', 'createdAtMs': 1735000000000},
      ]);
      final byValue = {for (final e in items) e.value: e.createdAtMs};
      expect(byValue['Neg'], 0);
      expect(byValue['Zero'], 0);
      expect(byValue['Real'], 1735000000000);
      expect(items.last.value, 'Real');
    });
  });
}
