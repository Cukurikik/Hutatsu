import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/ics_export.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus75 RB3 luna: instant-vs-kalender lanjutan AY22.
// DTEND;VALUE=DATE adalah hari kalender berikutnya,
// bukan +24 jam elapsed: fall-back DST (25 jam) membuat
// day.add(Duration(days:1)) mendarat 23:00 hari yang
// sama. today adalah hari lokal dari instant now,
// bukan field y/m/d mentah instant UTC.
void main() {
  const open = (identityLoaded: true, isKids: false, incognito: false);

  ComingSoonEntry soon(DateTime date) => ComingSoonEntry(
        tmdbId: const TmdbId(7),
        isTv: false,
        title: 'Film',
        posterUrl: null,
        releaseDate: date,
      );

  test('fall-back DST: DTEND hari kalender berikutnya', () {
    // 2026-11-01 America/New_York fall-back (25 jam).
    final r = buildScheduleIcs(
      gate: open,
      airing: const [],
      comingSoon: [soon(DateTime(2026, 11, 1))],
      now: DateTime(2026, 10, 30, 12),
    );
    expect(r.gate, IcsExportGate.ok);
    expect(r.ics, contains('DTSTART;VALUE=DATE:20261101'));
    expect(r.ics, contains('DTEND;VALUE=DATE:20261102'));
  });

  test('spring-forward DST: DTEND tetap hari berikutnya', () {
    // 2026-03-08 America/New_York spring-forward (23 jam).
    final r = buildScheduleIcs(
      gate: open,
      airing: const [],
      comingSoon: [soon(DateTime(2026, 3, 8))],
      now: DateTime(2026, 3, 6, 12),
    );
    expect(r.gate, IcsExportGate.ok);
    expect(r.ics, contains('DTSTART;VALUE=DATE:20260308'));
    expect(r.ics, contains('DTEND;VALUE=DATE:20260309'));
  });

  test('now instant UTC dekat tengah malam: hari lokal', () {
    // 2026-11-02T04:30Z = 2026-11-01 23:30 EST; rilis
    // hari lokal tertulis 2026-11-01 belum lewat.
    final r = buildScheduleIcs(
      gate: open,
      airing: const [],
      comingSoon: [soon(DateTime(2026, 11, 1))],
      now: DateTime.utc(2026, 11, 2, 4, 30),
    );
    // Di zona barat instant ini masih 2026-11-01 lokal
    // (rilis belum lewat); di UTC/timur sudah 11-02
    // (rilis lewat) — dua cabang dipin, tanpa skip.
    final localDay = DateTime.utc(2026, 11, 2, 4, 30).toLocal().day;
    if (localDay == 1) {
      expect(r.gate, IcsExportGate.ok);
      expect(r.eventCount, 1);
    } else {
      expect(r.gate, IcsExportGate.empty);
      expect(r.eventCount, 0);
    }
  });
}
