import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('home widget link host gate has no kids leg siklus185', () {
    final src = File('lib/features/home/home_screen.dart')
        .readAsStringSync();
    final start = src.indexOf('void _onWidgetLink');
    final end = src.indexOf('Resume from Continue Watching', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('isRegistered<ViewerProfileStore>'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('isRegistered<OpenLinkService>'), isTrue);
    expect(gate.contains('widgetGateBlocked'), isTrue);
    expect(gate.contains('siriNothingToContinue'), isTrue);
    expect(gate.contains('openContinueEntry'), isTrue);
  });
}
