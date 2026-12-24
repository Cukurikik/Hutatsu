// S116 jarum116: trackerDateText overflow normalisasi
// DateTime.tryParse mengarang tanggal lain (2026-13-45
// jadi 2027-02-14, 2026-02-30 jadi 2 Mar, 25:99 jadi
// hari berikut) dan spasi tepi tanggal sah jadi null.
// Rantai nyata: Simkl last_watched_at overflow menang
// atas fallback added_to_watchlist_at sah; MAL
// updated_at + MangaBaka start_date sama definisi S96.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

void main() {
  group('jarum116 trackerDateText overflow', () {
    test('komponen overflow jadi null, bukan tanggal karangan', () {
      expect(trackerDateText('2026-13-45'), isNull);
      expect(trackerDateText('2026-02-30'), isNull);
      expect(trackerDateText('2026-02-29'), isNull);
      expect(trackerDateText('2026-00-10'), isNull);
      expect(trackerDateText('2026-01-00'), isNull);
      expect(trackerDateText('2026-01-01 25:99:99'), isNull);
      expect(trackerDateText('2026-01-01T24:00:00'), isNull);
      expect(trackerDateText('20261345'), isNull);
    });
    test('overflow tidak memblokir fallback sah', () {
      final picked = trackerDateText('2026-13-45') ??
          trackerDateText('2026-01-02 10:00:00');
      expect(picked, DateTime(2026, 1, 2, 10));
    });
    test('pin utuh: sah tetap, spasi tepi sah, tak sah null', () {
      expect(trackerDateText('2026-01-01'), DateTime(2026, 1, 1));
      expect(trackerDateText('2024-02-29'), DateTime(2024, 2, 29));
      expect(trackerDateText('2026-01-01 10:00:00'),
          DateTime(2026, 1, 1, 10));
      expect(trackerDateText(' 2026-01-01 '), DateTime(2026, 1, 1));
      expect(trackerDateText('2026-01-01T10:00:00Z'),
          DateTime.utc(2026, 1, 1, 10));
      expect(trackerDateText(20260101), isNull);
      expect(trackerDateText(null), isNull);
      expect(trackerDateText('bukan-tanggal'), isNull);
    });
  });
}
