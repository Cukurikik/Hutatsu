import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/schedule/schedule_calendar.dart';

// Siklus135: leg Kids gate kalender schedule dicabut.
// Identity/incognito fail-closed tetap utuh.
void main() {
  test('pin135 calendar gate tanpa leg Kids, fail-closed lain utuh', () {
    for (final path in [
      'lib/features/schedule/schedule_calendar.dart',
      'lib/features/schedule/schedule_calendar_gate_live.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('isKids'), isFalse, reason: path);
      expect(src.contains('kidsProfile'), isFalse, reason: path);
    }
  });

  test('loaded identity alone shows titles', () {
    expect(
      const ScheduleCalendarGate(identityLoaded: true).mayShowTitles,
      isTrue,
    );
    expect(const ScheduleCalendarGate.open().mayShowTitles, isTrue);
  });

  test('identity and incognito still fail closed', () {
    expect(const ScheduleCalendarGate().mayShowTitles, isFalse);
    expect(
      const ScheduleCalendarGate(
        identityLoaded: false,
      ).mayShowTitles,
      isFalse,
    );
    expect(
      const ScheduleCalendarGate(
        identityLoaded: true,
        incognito: true,
      ).mayShowTitles,
      isFalse,
    );
  });

  test('gate equality follows remaining inputs', () {
    expect(
      const ScheduleCalendarGate(identityLoaded: true),
      const ScheduleCalendarGate(identityLoaded: true),
    );
    expect(
      const ScheduleCalendarGate(identityLoaded: true),
      isNot(const ScheduleCalendarGate(identityLoaded: true, incognito: true)),
    );
  });
}
