import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sync gate host has no kids leg siklus198', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('SyncGateState syncGate()');
    final end = src.indexOf('PersonalAnnotationStore.init', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(
      gate.contains(
        'isKids: !(profileStore?.isLoadedForCurrentUser ?? false)',
      ),
      isTrue,
    );
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('isGuest'), isTrue);
    expect(gate.contains('kGuestProfileId'), isTrue);
    expect(gate.contains('hasAccessToken'), isTrue);
  });
}
