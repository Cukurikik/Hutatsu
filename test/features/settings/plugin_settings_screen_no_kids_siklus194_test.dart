import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('plugin settings host gate has no kids leg siklus194', () {
    final src = File(
      'lib/features/settings/plugin_settings_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('PluginSettingsContext _defaultContext()');
    final end = src.indexOf('class PluginSettingsScreen', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids: false'), isTrue);
    expect(gate.contains('identityLoaded: false'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('adultToggle18'), isTrue);
    expect(gate.contains('ownerKey'), isTrue);
    expect(gate.contains('dataProfileId'), isTrue);
  });
}
