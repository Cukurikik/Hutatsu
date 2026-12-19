import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_ics_export.dart';

void main() {
  final now = DateTime.utc(2026, 12, 19, 6, 42);
  IcsAiringEvent ev(
    String title,
    int episode,
    DateTime at, {
    bool adult = false,
  }) => IcsAiringEvent(title: title, episode: episode, airsAt: at, isAdult: adult);

  AiringIcsOutcome build(
    List<IcsAiringEvent> events, {
    bool identityLoaded = true,
    bool isKids = false,
    bool incognito = false,
    bool allowAdult = false,
    int maxEvents = kAiringIcsMaxEvents,
  }) => buildAiringIcs(
    events: events,
    identityLoaded: identityLoaded,
    isKids: isKids,
    incognito: incognito,
    allowAdult: allowAdult,
    nowUtc: now,
    maxEvents: maxEvents,
  );

  final sample = [
    ev('Frieren', 12, DateTime.utc(2026, 12, 20, 15, 30)),
    ev('Mushoku', 3, DateTime.utc(2026, 12, 20, 14)),
  ];

  test('exports sorted VEVENTs with UTC DTSTART and CRLF endings', () {
    final out = build(sample);
    expect(out.isBlocked, isFalse);
    expect(out.eventCount, 2);
    final ics = out.ics!;
    expect(ics, startsWith('BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'));
    expect(ics, endsWith('END:VCALENDAR\r\n'));
    expect(ics.replaceAll('\r\n', ''), isNot(contains('\n')));
    expect(ics, contains('DTSTAMP:20261219T064200Z'));
    expect(ics, contains('DTSTART:20261220T140000Z'));
    expect(ics, contains('SUMMARY:Mushoku — Episode 3'));
    // Sorted by instant: Mushoku (14:00) before Frieren (15:30).
    expect(ics.indexOf('Mushoku'), lessThan(ics.indexOf('Frieren')));
    // No URL/description/identity surface at all.
    expect(ics, isNot(contains('URL')));
    expect(ics, isNot(contains('DESCRIPTION')));
    expect(ics, isNot(contains('http')));
  });

  test('local instant converts to the correct UTC DTSTART', () {
    // 23:30 JST (UTC+9) is 14:30 UTC the same day, whatever zone the
    // test host runs in: build the instant from a UTC epoch instead.
    final at = DateTime.fromMillisecondsSinceEpoch(
      DateTime.utc(2026, 12, 20, 14, 30).millisecondsSinceEpoch,
    );
    final ics = build([ev('Show', 1, at)]).ics!;
    expect(ics, contains('DTSTART:20261220T143000Z'));
  });

  test('UID is stable across exports and carries no identity', () {
    final a = build(sample).ics!;
    final b = build(sample.reversed.toList()).ics!;
    String uids(String ics) =>
        RegExp(r'UID:[^\r]+').allMatches(ics).map((m) => m[0]).join('|');
    expect(uids(a), uids(b));
    expect(a, contains('@hutatsu.app'));
  });

  test('each privacy gate blocks the whole export, in order', () {
    expect(
      build(sample, identityLoaded: false).block,
      AiringIcsBlock.identityNotLoaded,
    );
    expect(build(sample, isKids: true).block, AiringIcsBlock.kids);
    expect(build(sample, incognito: true).block, AiringIcsBlock.incognito);
    // Kids wins over an adult toggle and over incognito ordering.
    expect(
      build(sample, isKids: true, allowAdult: true).block,
      AiringIcsBlock.kids,
    );
    for (final out in [
      build(sample, identityLoaded: false),
      build(sample, isKids: true),
      build(sample, incognito: true),
    ]) {
      expect(out.ics, isNull);
      expect(out.eventCount, 0);
    }
  });

  test('adult titles drop unless the 18+ toggle allows them', () {
    final events = [
      ev('Safe Show', 1, DateTime.utc(2026, 12, 20, 14)),
      ev('Adult Show', 1, DateTime.utc(2026, 12, 20, 15), adult: true),
    ];
    final off = build(events).ics!;
    expect(off, contains('Safe Show'));
    expect(off, isNot(contains('Adult Show')));
    final on = build(events, allowAdult: true).ics!;
    expect(on, contains('Adult Show'));
  });

  test('empty, blank, and negative-episode input is honestly empty', () {
    expect(build(const []).block, AiringIcsBlock.empty);
    expect(
      build([ev('   ', 1, DateTime.utc(2026, 12, 20))]).block,
      AiringIcsBlock.empty,
    );
    expect(
      build([ev('Show', -1, DateTime.utc(2026, 12, 20))]).block,
      AiringIcsBlock.empty,
    );
    expect(
      build([
        ev('Adult Only', 1, DateTime.utc(2026, 12, 20), adult: true),
      ]).block,
      AiringIcsBlock.empty,
    );
  });

  test('episode 0 exports the title without a fake episode number', () {
    final ics = build([ev('Premiere', 0, DateTime.utc(2026, 12, 20))]).ics!;
    expect(ics, contains('SUMMARY:Premiere\r\n'));
  });

  test('TEXT escaping covers comma, semicolon, backslash, newline', () {
    final title = 'A, B; C\\D\nE';
    final ics = build([ev(title, 2, DateTime.utc(2026, 12, 20))]).ics!;
    // Newline in the raw title is collapsed by cleaning, never a
    // forged property line; the rest is RFC-escaped.
    expect(ics, contains('SUMMARY:A\\, B\\; C\\\\D E'));
    expect(ics, isNot(contains('\r\nE ')));
  });

  test('long non-ASCII titles fold at 75 octets without splitting UTF-8',
      () {
    final title = '葬送のフリーレン' * 12;
    final ics = build([ev(title, 28, DateTime.utc(2026, 12, 20))]).ics!;
    for (final line in ics.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: line);
    }
    // Unfolding restores the exact summary.
    final unfolded = ics.replaceAll('\r\n ', '');
    expect(unfolded, contains('SUMMARY:$title — Episode 28'));
  });

  test('duplicates collapse and the cap truncates honestly', () {
    final dup = ev('Show', 1, DateTime.utc(2026, 12, 20, 14));
    expect(build([dup, dup]).eventCount, 1);
    final many = [
      for (var i = 0; i < 5; i++)
        ev('Show $i', 1, DateTime.utc(2026, 12, 20, 10 + i)),
    ];
    final capped = build(many, maxEvents: 3);
    expect(capped.eventCount, 3);
    expect(capped.truncated, isTrue);
    expect(build(many).truncated, isFalse);
  });
}
