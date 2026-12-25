import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings crash reports undo gate host has no kids leg siklus221', () {
    final src = File(
      'lib/features/settings/settings_privacy.dart',
    ).readAsStringSync();
    final start = src.indexOf('bool get _canUndoCrashReportsOptOut');
    final end = src.indexOf('Future<void> _onCrashReportsChanged', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isRegistered<ViewerProfileStore>()'), isTrue);
    expect(gate.contains('isRegistered<AuthCubit>()'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('isLoggedIn'), isTrue);
    expect(gate.contains('needsReconnect'), isTrue);
  });
}
