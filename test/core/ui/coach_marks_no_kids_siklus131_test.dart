import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pin131 coach marks tanpa gate Kids, fail-closed lain utuh', () {
    final marks = File('lib/core/prefs/coach_marks.dart').readAsStringSync();
    final start = marks.indexOf('static bool shouldShow(');
    expect(start, greaterThanOrEqualTo(0));
    final end = marks.indexOf('static Future<void> dismiss(', start);
    expect(end, greaterThan(start));
    final gate = marks.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('kidsProfile'), isFalse);
    // Fail-closed lain utuh: switch mati, profile kosong, id tak dikenal,
    // session-dismissed dan seen tetap menyembunyikan.
    expect(gate.contains('!enabled || profileId.isEmpty'), isTrue);
    expect(gate.contains('CoachMarkRegistry.byId(def.id) == null'), isTrue);
    expect(gate.contains('_sessionDismissed.contains'), isTrue);
    expect(gate.contains('_seenByProfile[profileId]'), isTrue);

    final banner =
        File('lib/core/ui/coach_mark_banner.dart').readAsStringSync();
    expect(banner.contains('isKids'), isFalse);
    expect(banner.contains('kidsProfile'), isFalse);
    // Identity belum termuat tetap shrink, dismiss incognito utuh.
    expect(banner.contains('isLoadedForCurrentUser'), isTrue);
    expect(banner.contains('incognito: IncognitoMode.on'), isTrue);
  });
}
