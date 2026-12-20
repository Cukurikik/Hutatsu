import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/reader_settings.dart';

void main() {
  group('wideSpreadPages (T2)', () {
    test('landscape terukur = lebar, potret bukan', () {
      expect(wideSpreadPages([1.45, 0.71, 1.4, 0.99]), {1, 3});
    });

    test('belum terukur/tidak valid bukan lebar', () {
      expect(wideSpreadPages([null, 0, -1, 1.0]), isEmpty);
    });

    test('spread lebar berdiri sendiri, tetangga tidak terjepit', () {
      // Halaman 2 scan spread gabungan: sebelumnya wide selalu kosong di
      // pemanggil sehingga [2,3] terjepit setengah-setengah.
      final wide = wideSpreadPages([1.45, 1.45, 0.71, 1.45, 1.45]);
      expect(pairPages(5, rtl: false, wide: wide), [
        [0, 1],
        [2],
        [3, 4],
      ]);
      expect(pairPages(5, rtl: true, wide: wide), [
        [1, 0],
        [2],
        [4, 3],
      ]);
    });

    test('tanpa halaman lebar grouping lama utuh', () {
      final wide = wideSpreadPages([1.45, null, 1.4, 1.45]);
      expect(pairPages(4, rtl: false, wide: wide), [
        [0, 1],
        [2, 3],
      ]);
    });
  });
}
