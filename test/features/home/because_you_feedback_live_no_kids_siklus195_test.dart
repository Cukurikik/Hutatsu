import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('because you feedback live host gate has no kids leg siklus195', () {
    final src = File(
      'lib/features/home/because_you_feedback_live.dart',
    ).readAsStringSync();
    final start = src.indexOf('BecauseYouFeedbackMode becauseYouFeedbackModeNow()');
    final end = src.indexOf('Future<bool> recordBecauseYouLessLikeThis', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids: false'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('identityLoaded:'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('incognito:'), isTrue);
  });
}
