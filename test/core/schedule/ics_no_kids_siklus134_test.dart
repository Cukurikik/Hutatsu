import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_ics_export.dart';
import 'package:hutatsu/core/schedule/ics_export.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus134: leg Kids ekspor ICS schedule dicabut.
// Identity/incognito/adult fail-closed tetap utuh.
void main() {
  test('pin134 ICS export tanpa gate Kids, fail-closed lain utuh', () {
    for (final path in [
      'lib/core/schedule/ics_export.dart',
      'lib/core/schedule/airing_ics_export.dart',
      'lib/features/schedule/schedule_ics_export.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('isKids'), isFalse, reason: path);
      expect(src.contains('kidsProfile'), isFalse, reason: path);
    }
    final airing =
        File('lib/core/schedule/airing_ics_export.dart').readAsStringSync();
    expect(airing.contains('AiringIcsBlock.identityNotLoaded'), isTrue);
    expect(airing.contains('AiringIcsBlock.incognito'), isTrue);
    expect(airing.contains('event.isAdult && !allowAdult'), isTrue);
    final ics = File('lib/core/schedule/ics_export.dart').readAsStringSync();
    expect(ics.contains('IcsExportGate.identityNotLoaded'), isTrue);
    expect(ics.contains('IcsExportGate.incognito'), isTrue);
  });

  test('airing ICS exports with identity loaded, incognito off', () {
    final out = buildAiringIcs(
      events: [
        IcsAiringEvent(
          title: 'Frieren',
          episode: 12,
          airsAt: DateTime.utc(2026, 12, 20, 15, 30),
        ),
      ],
      identityLoaded: true,
      incognito: false,
      allowAdult: false,
      nowUtc: DateTime.utc(2026, 12, 19, 6, 42),
    );
    expect(out.isBlocked, isFalse);
    expect(out.ics, contains('SUMMARY:Frieren'));
  });

  test('schedule ICS exports with identity loaded, incognito off', () {
    final r = buildScheduleIcs(
      gate: (identityLoaded: true, incognito: false),
      airing: [
        AiringEntry(
          malId: const MalId(42),
          title: 'Frieren',
          coverUrl: null,
          episode: 12,
          airsAtLocal: DateTime(2026, 12, 19, 20, 30),
          format: 'TV',
        ),
      ],
      comingSoon: const [],
      now: DateTime(2026, 12, 19, 12),
    );
    expect(r.gate, IcsExportGate.ok);
    expect(r.ics, contains('Frieren'));
  });

  test('identity and incognito still fail closed', () {
    final events = [
      IcsAiringEvent(
        title: 'Frieren',
        episode: 1,
        airsAt: DateTime.utc(2026, 12, 20, 15),
      ),
    ];
    expect(
      buildAiringIcs(
        events: events,
        identityLoaded: false,
        incognito: false,
        allowAdult: false,
        nowUtc: DateTime.utc(2026, 12, 19),
      ).block,
      AiringIcsBlock.identityNotLoaded,
    );
    expect(
      buildAiringIcs(
        events: events,
        identityLoaded: true,
        incognito: true,
        allowAdult: false,
        nowUtc: DateTime.utc(2026, 12, 19),
      ).block,
      AiringIcsBlock.incognito,
    );
  });
}
