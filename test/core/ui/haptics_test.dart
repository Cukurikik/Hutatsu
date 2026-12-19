import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/ui/haptics.dart';

void main() {
  setUp(AppHaptics.resetForTest);
  tearDown(() {
    AppHaptics.resetForTest();
    IncognitoMode.notifier.value = false;
  });

  group('haptics opt-out sanitize', () {
    test('only an explicit false opts out', () {
      expect(HapticsPrefs.sanitize(false), isFalse);
      expect(HapticsPrefs.sanitize(true), isTrue);
      expect(HapticsPrefs.sanitize(null), isTrue);
      expect(HapticsPrefs.sanitize('off'), isTrue);
      expect(HapticsPrefs.sanitize(0), isTrue);
    });
  });

  group('haptics gate', () {
    test('pure gate needs every condition open', () {
      expect(
        AppHaptics.gateAllows(
          enabled: true,
          identityLoaded: true,
          isKids: false,
          incognito: false,
        ),
        isTrue,
      );
      expect(
        AppHaptics.gateAllows(
          enabled: false,
          identityLoaded: true,
          isKids: false,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        AppHaptics.gateAllows(
          enabled: true,
          identityLoaded: false,
          isKids: false,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        AppHaptics.gateAllows(
          enabled: true,
          identityLoaded: true,
          isKids: true,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        AppHaptics.gateAllows(
          enabled: true,
          identityLoaded: true,
          isKids: false,
          incognito: true,
        ),
        isFalse,
      );
    });

    test('unregistered gate is fail-closed: zero haptics', () async {
      final fired = <String>[];
      AppHaptics.debugSink = fired.add;
      await AppHaptics.selectionClick();
      await AppHaptics.lightImpact();
      await AppHaptics.mediumImpact();
      expect(fired, isEmpty);
    });

    test('open gate fires each kind once', () async {
      final fired = <String>[];
      AppHaptics.debugSink = fired.add;
      AppHaptics.registerGate(identityLoaded: () => true, isKids: () => false);
      await AppHaptics.selectionClick();
      await AppHaptics.lightImpact();
      await AppHaptics.mediumImpact();
      expect(fired, ['selectionClick', 'lightImpact', 'mediumImpact']);
    });

    test('kids, incognito and opt-out each close the gate', () async {
      final fired = <String>[];
      AppHaptics.debugSink = fired.add;

      AppHaptics.registerGate(identityLoaded: () => true, isKids: () => true);
      await AppHaptics.selectionClick();

      AppHaptics.registerGate(identityLoaded: () => true, isKids: () => false);
      IncognitoMode.notifier.value = true;
      await AppHaptics.selectionClick();
      IncognitoMode.notifier.value = false;

      HapticsPrefs.enabled = false;
      await AppHaptics.selectionClick();

      expect(fired, isEmpty);
    });

    test('identity not loaded yet closes the gate', () async {
      final fired = <String>[];
      AppHaptics.debugSink = fired.add;
      AppHaptics.registerGate(
        identityLoaded: () => false,
        isKids: () => false,
      );
      await AppHaptics.mediumImpact();
      expect(fired, isEmpty);
    });

    test('a throwing gate source closes instead of crashing', () async {
      final fired = <String>[];
      AppHaptics.debugSink = fired.add;
      AppHaptics.registerGate(
        identityLoaded: () => throw StateError('not registered'),
        isKids: () => false,
      );
      await AppHaptics.selectionClick();
      expect(fired, isEmpty);
    });
  });
}
