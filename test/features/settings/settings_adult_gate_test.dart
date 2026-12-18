import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/settings/settings_adult_gate.dart';

void main() {
  group('SettingsAdultGate', () {
    const open = SettingsAdultGate(
      identityLoaded: true,
      signedInHealthy: true,
      isKids: false,
      incognito: false,
    );

    test('loaded signed-in non-Kids non-incognito may enable', () {
      expect(open.canEnable, isTrue);
      expect(open.allows(true), isTrue);
      expect(open.allows(false), isTrue);
    });

    // Each closed factor alone blocks enabling but never disabling:
    // identity not loaded yet, guest/unhealthy session, Kids profile,
    // and incognito are all fail-closed for the enable direction.
    final closed = <String, SettingsAdultGate>{
      'identity not loaded': const SettingsAdultGate(
        identityLoaded: false,
        signedInHealthy: true,
        isKids: false,
        incognito: false,
      ),
      'guest or unhealthy session': const SettingsAdultGate(
        identityLoaded: true,
        signedInHealthy: false,
        isKids: false,
        incognito: false,
      ),
      'kids profile': const SettingsAdultGate(
        identityLoaded: true,
        signedInHealthy: true,
        isKids: true,
        incognito: false,
      ),
      'incognito': const SettingsAdultGate(
        identityLoaded: true,
        signedInHealthy: true,
        isKids: false,
        incognito: true,
      ),
      'nothing known yet': const SettingsAdultGate(
        identityLoaded: false,
        signedInHealthy: false,
        isKids: true,
        incognito: true,
      ),
    };
    for (final entry in closed.entries) {
      test('${entry.key}: enable blocked, disable always allowed', () {
        expect(entry.value.canEnable, isFalse);
        expect(entry.value.allows(true), isFalse);
        expect(entry.value.allows(false), isTrue);
      });
    }
  });
}
