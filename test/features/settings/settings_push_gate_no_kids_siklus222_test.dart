import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings push undo gate host has no kids leg siklus222', () {
    final src = File(
      'lib/features/settings/settings_privacy.dart',
    ).readAsStringSync();
    final start = src.indexOf('bool get _canUndoPushOptOut');
    final end = src.indexOf('Future<void> _onPushNotificationsChanged', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids: false,'), isTrue);
    expect(gate.contains('isRegistered<ViewerProfileStore>()'), isTrue);
    expect(gate.contains('isRegistered<AuthCubit>()'), isTrue);
    expect(gate.contains('identityLoaded:'), isTrue);
    expect(gate.contains('signedInHealthy:'), isTrue);
    expect(gate.contains('isLoggedIn'), isTrue);
    expect(gate.contains('needsReconnect'), isTrue);
    expect(gate.contains('incognito: IncognitoMode.on'), isTrue);
  });
}
