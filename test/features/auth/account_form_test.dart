import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/account_form.dart';

void main() {
  group('validateAccountEmail', () {
    test('empty and whitespace are empty, not invalid', () {
      expect(validateAccountEmail(''), AccountFieldError.emptyEmail);
      expect(validateAccountEmail('  '), AccountFieldError.emptyEmail);
    });

    test('malformed shapes are invalid', () {
      for (final bad in [
        'plainaddress',
        'a@b',
        'a@b.c',
        'a b@example.com',
        'a@@example.com',
        'a..b@example.com',
        '@example.com',
        'a@example',
      ]) {
        expect(
          validateAccountEmail(bad),
          AccountFieldError.invalidEmail,
          reason: bad,
        );
      }
    });

    test('normal addresses pass, surrounding space trimmed', () {
      expect(validateAccountEmail('user@example.com'), isNull);
      expect(validateAccountEmail('  user+tag@sub.example.co.jp '), isNull);
    });
  });

  group('validateAccountPassword', () {
    test('signup enforces 8+, login only non-empty', () {
      expect(
        validateAccountPassword('', signup: true),
        AccountFieldError.emptyPassword,
      );
      expect(
        validateAccountPassword('short', signup: true),
        AccountFieldError.shortPassword,
      );
      expect(validateAccountPassword('12345678', signup: true), isNull);
      // Existing accounts under an older policy must still sign in.
      expect(validateAccountPassword('short', signup: false), isNull);
      expect(
        validateAccountPassword('', signup: false),
        AccountFieldError.emptyPassword,
      );
    });
  });

  test('name must be non-blank', () {
    expect(validateAccountName(' '), AccountFieldError.emptyName);
    expect(validateAccountName('Andika'), isNull);
  });

  group('passwordStrength', () {
    test('empty, common and repeated are weakest', () {
      expect(passwordStrength(''), PasswordStrength.empty);
      expect(passwordStrength('password'), PasswordStrength.weak);
      expect(passwordStrength('aaaaaaaaaaaa'), PasswordStrength.weak);
      expect(passwordStrength('abc'), PasswordStrength.weak);
    });

    test('length and variety raise strength', () {
      expect(passwordStrength('abcdefgh'), PasswordStrength.fair);
      expect(passwordStrength('Abcdefg1'), PasswordStrength.strong);
      expect(
        passwordStrength('Correct-Horse9Battery!'),
        PasswordStrength.veryStrong,
      );
    });
  });

  group('kAccountProviders', () {
    test('exactly Apple/Discord/GitHub/Twitch/X and nothing else', () {
      expect(
        kAccountProviders.map((p) => p.id).toList(),
        ['apple', 'discord', 'github', 'twitch', 'x'],
      );
      expect(kAccountProviders.length, 5);
    });
  });

  testWidgets('provider row renders all five and reports taps', (
    tester,
  ) async {
    String? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountProviderRow(
            onProvider: (id) => tapped = id,
            labelFor: (label) => 'Continue with $label',
          ),
        ),
      ),
    );
    for (final label in ['Apple', 'Discord', 'GitHub', 'Twitch', 'X']) {
      expect(find.text('Continue with $label'), findsOneWidget);
    }
    expect(find.byType(OutlinedButton), findsNWidgets(5));
    await tester.tap(find.text('Continue with Discord'));
    expect(tapped, 'discord');
  });

  testWidgets('strength meter hides when empty, labels when typing', (
    tester,
  ) async {
    Widget meter(String password) => MaterialApp(
      home: Scaffold(
        body: PasswordStrengthMeter(
          password: password,
          labelFor: (s) => s.name,
        ),
      ),
    );
    await tester.pumpWidget(meter(''));
    expect(find.text('weak'), findsNothing);
    await tester.pumpWidget(meter('abcdefgh'));
    expect(find.text('fair'), findsOneWidget);
  });
}
