import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/settings/settings_adult_gate.dart';

void main() {
  group('SettingsAdultGate (remaja/18+)', () {
    test('identitas termuat + incognito mati: toggle 18+ bisa nyala', () {
      const gate = SettingsAdultGate(
        identityLoaded: true,
        signedInHealthy: true,
        isKids: false,
        incognito: false,
      );
      expect(gate.canEnable, isTrue);
      expect(gate.allows(true), isTrue);
      expect(gate.allows(false), isTrue);
    });

    test('guest/belum login tetap bisa menyatakan 18+', () {
      const gate = SettingsAdultGate(
        identityLoaded: true,
        signedInHealthy: false,
        isKids: false,
        incognito: false,
      );
      expect(gate.canEnable, isTrue);
    });

    test('flag kids lama tidak mengunci toggle 18+', () {
      const gate = SettingsAdultGate(
        identityLoaded: true,
        signedInHealthy: false,
        isKids: true,
        incognito: false,
      );
      expect(gate.canEnable, isTrue);
    });

    test('identitas belum termuat: enable tertutup, disable boleh', () {
      const gate = SettingsAdultGate(
        identityLoaded: false,
        signedInHealthy: true,
        isKids: false,
        incognito: false,
      );
      expect(gate.canEnable, isFalse);
      expect(gate.allows(true), isFalse);
      expect(gate.allows(false), isTrue);
    });

    test('incognito tetap gate: enable tertutup, disable boleh', () {
      const gate = SettingsAdultGate(
        identityLoaded: true,
        signedInHealthy: true,
        isKids: false,
        incognito: true,
      );
      expect(gate.canEnable, isFalse);
      expect(gate.allows(true), isFalse);
      expect(gate.allows(false), isTrue);
    });
  });
}
