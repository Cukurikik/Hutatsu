import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/ics_export.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  final now = DateTime(2026, 12, 19, 12);
  const open = (identityLoaded: true, isKids: false, incognito: false);

  AiringEntry airing({
    String title = 'Show, One; Two',
    int episode = 3,
    DateTime? at,
    int? mal = 42,
  }) =>
      AiringEntry(
        malId: mal == null ? null : MalId(mal),
        title: title,
        coverUrl: null,
        episode: episode,
        airsAtLocal: at ?? DateTime(2026, 12, 19, 20, 30),
        format: 'TV',
        synopsis: 'secret synopsis must not export',
      );

  ComingSoonEntry soon({
    String title = 'Film',
    DateTime? date,
    String? label,
    int id = 7,
    bool isTv = false,
  }) =>
      ComingSoonEntry(
        tmdbId: TmdbId(id),
        isTv: isTv,
        title: title,
        posterUrl: null,
        releaseDate: date ?? DateTime(2026, 12, 25),
        episodeLabel: label,
        synopsis: 'secret synopsis must not export',
      );

  test('gate fail-closed: identity, Kids, incognito produce no ICS', () {
    for (final gate in [
      (identityLoaded: false, isKids: false, incognito: false),
      (identityLoaded: true, isKids: true, incognito: false),
      (identityLoaded: true, isKids: false, incognito: true),
    ]) {
      final r = buildScheduleIcs(
        gate: gate,
        airing: [airing()],
        comingSoon: [soon()],
        now: now,
      );
      expect(r.gate, isNot(IcsExportGate.ok));
      expect(r.ics, isNull);
      expect(r.eventCount, 0);
    }
  });

  test('airing event: UTC stamps, escaped summary, no synopsis', () {
    final r = buildScheduleIcs(
      gate: open,
      airing: [airing()],
      comingSoon: const [],
      now: now,
    );
    expect(r.gate, IcsExportGate.ok);
    expect(r.eventCount, 1);
    final ics = r.ics!;
    expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
    expect(ics, endsWith('END:VCALENDAR\r\n'));
    expect(ics, contains('SUMMARY:Show\\, One\\; Two — Episode 3'));
    expect(ics, contains('DTSTART:${_utc(DateTime(2026, 12, 19, 20, 30))}'));
    expect(ics, contains('DTEND:${_utc(DateTime(2026, 12, 19, 21))}'));
    expect(ics, isNot(contains('secret synopsis')));
    expect(ics, isNot(contains('Show, One; Two@')));
  });

  test('coming soon is an all-day event with episode label', () {
    final r = buildScheduleIcs(
      gate: open,
      airing: const [],
      comingSoon: [soon(label: 'S2E7', isTv: true)],
      now: now,
    );
    expect(r.ics, contains('DTSTART;VALUE=DATE:20261225'));
    expect(r.ics, contains('DTEND;VALUE=DATE:20261226'));
    expect(r.ics, contains('SUMMARY:Film — S2E7'));
  });

  test('past, undated and duplicate rows are dropped; empty is honest', () {
    final r = buildScheduleIcs(
      gate: open,
      airing: [
        airing(at: DateTime(2026, 12, 19, 10)),
        airing(),
        airing(),
      ],
      comingSoon: [
        soon(date: DateTime(2026, 12, 1)),
        ComingSoonEntry(
          tmdbId: TmdbId(9),
          isTv: false,
          title: 'TBA',
          posterUrl: null,
          releaseDate: null,
        ),
      ],
      now: now,
    );
    expect(r.eventCount, 1);
    final empty = buildScheduleIcs(
      gate: open,
      airing: const [],
      comingSoon: const [],
      now: now,
    );
    expect(empty.gate, IcsExportGate.empty);
    expect(empty.ics, isNull);
  });

  test('control chars and newlines cannot inject ICS lines', () {
    final r = buildScheduleIcs(
      gate: open,
      airing: [airing(title: 'A\r\nBEGIN:VEVENT\x07 B')],
      comingSoon: const [],
      now: now,
    );
    final lines = r.ics!.split('\r\n');
    expect(lines.where((l) => l == 'BEGIN:VEVENT').length, 1);
    expect(r.ics, isNot(contains('\x07')));
  });

  test('long unicode titles fold to at most 75 octets per line', () {
    final r = buildScheduleIcs(
      gate: open,
      airing: [airing(title: 'あ' * 100)],
      comingSoon: const [],
      now: now,
    );
    for (final line in r.ics!.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75));
    }
    expect(r.ics!.replaceAll('\r\n ', ''), contains('あ' * 100));
  });

  test('event cap holds and order is chronological', () {
    final many = [
      for (var i = 0; i < 600; i++)
        airing(
          title: 'Show $i',
          mal: i,
          at: DateTime(2026, 12, 20).add(Duration(minutes: i)),
        ),
    ];
    final r = buildScheduleIcs(
      gate: open,
      airing: many.reversed.toList(),
      comingSoon: const [],
      now: now,
    );
    expect(r.eventCount, kIcsMaxEvents);
    expect(r.ics, contains('SUMMARY:Show 0 — Episode 3'));
    expect(r.ics, isNot(contains('SUMMARY:Show 599')));
  });
  test('same-slot rows without catalog id both survive via title hash', () {
    final r = buildScheduleIcs(
      gate: open,
      airing: [
        airing(title: 'First', mal: null),
        airing(title: 'Second', mal: null),
      ],
      comingSoon: const [],
      now: now,
    );
    expect(r.eventCount, 2);
    expect(r.ics, isNot(contains('First@')));
  });

  test('timed coming-soon rows keep their hour, dated rows stay all-day', () {
    final r = buildScheduleIcs(
      gate: open,
      airing: const [],
      comingSoon: [
        soon(date: DateTime(2026, 12, 25, 21, 15), label: 'S1E1', isTv: true),
      ],
      now: now,
    );
    expect(r.ics, contains('DTSTART:${_utc(DateTime(2026, 12, 25, 21, 15))}'));
    expect(r.ics, isNot(contains('VALUE=DATE')));
  });

}

String _utc(DateTime t) {
  final u = t.toUtc();
  String p(int v, [int w = 2]) => v.toString().padLeft(w, '0');
  return '${p(u.year, 4)}${p(u.month)}${p(u.day)}'
      'T${p(u.hour)}${p(u.minute)}${p(u.second)}Z';
}
