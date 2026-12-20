import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/spoiler_shield.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _app(Widget child) {
  return MaterialApp(
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: Center(child: child)),
  );
}

Widget _shield({Object itemKey = 'ep1', bool started = false}) {
  return SizedBox(
    width: 300,
    child: SpoilerShield(
      itemKey: itemKey,
      started: started,
      child: const Text('The hero was the villain all along'),
    ),
  );
}

void main() {
  setUp(() {
    SpoilerShieldPrefs.enabled = false;
    SpoilerShieldPrefs.revision.value = 0;
  });
  tearDown(() {
    SpoilerShieldPrefs.enabled = false;
  });

  group('spoilerShielded decision', () {
    test('only opt-in + untouched + unrevealed shields', () {
      expect(
        spoilerShielded(enabled: true, started: false, revealed: false),
        isTrue,
      );
      expect(
        spoilerShielded(enabled: false, started: false, revealed: false),
        isFalse,
      );
      expect(
        spoilerShielded(enabled: true, started: true, revealed: false),
        isFalse,
      );
      expect(
        spoilerShielded(enabled: true, started: false, revealed: true),
        isFalse,
      );
    });

    test('off by default', () {
      expect(SpoilerShieldPrefs.enabled, isFalse);
    });
  });

  group('SpoilerShield widget', () {
    testWidgets('disabled: child plain, no cover', (tester) async {
      await tester.pumpWidget(_app(_shield()));
      expect(find.text('The hero was the villain all along'), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off_rounded), findsNothing);
      expect(find.byType(ImageFiltered), findsNothing);
    });

    testWidgets('enabled + untouched: blurred cover, tap reveals once',
        (tester) async {
      SpoilerShieldPrefs.enabled = true;
      await tester.pumpWidget(_app(_shield()));
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);
      expect(find.byType(ImageFiltered), findsOneWidget);
      // The spoiler itself is out of semantics while covered.
      expect(
        find.bySemanticsLabel('The hero was the villain all along'),
        findsNothing,
      );
      expect(
        find.bySemanticsLabel('Spoiler hidden — tap to reveal'),
        findsOneWidget,
      );

      await tester.tap(find.byType(SpoilerShield));
      await tester.pump();
      expect(find.byIcon(Icons.visibility_off_rounded), findsNothing);
      expect(find.byType(ImageFiltered), findsNothing);
      expect(find.text('The hero was the villain all along'), findsOneWidget);
    });

    testWidgets('started item is never shielded', (tester) async {
      SpoilerShieldPrefs.enabled = true;
      await tester.pumpWidget(_app(_shield(started: true)));
      expect(find.byIcon(Icons.visibility_off_rounded), findsNothing);
      expect(find.byType(ImageFiltered), findsNothing);
    });

    testWidgets('recycled slot for a new item re-shields', (tester) async {
      SpoilerShieldPrefs.enabled = true;
      await tester.pumpWidget(_app(_shield(itemKey: 'ep1')));
      await tester.tap(find.byType(SpoilerShield));
      await tester.pump();
      expect(find.byType(ImageFiltered), findsNothing);

      await tester.pumpWidget(_app(_shield(itemKey: 'ep2')));
      expect(find.byType(ImageFiltered), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);
    });

    testWidgets('toggling the pref applies to shields already on screen',
        (tester) async {
      await tester.pumpWidget(_app(_shield()));
      expect(find.byType(ImageFiltered), findsNothing);

      SpoilerShieldPrefs.enabled = true;
      SpoilerShieldPrefs.revision.value++;
      await tester.pump();
      expect(find.byType(ImageFiltered), findsOneWidget);

      SpoilerShieldPrefs.enabled = false;
      SpoilerShieldPrefs.revision.value++;
      await tester.pump();
      expect(find.byType(ImageFiltered), findsNothing);
    });

    testWidgets('compact cover is icon-only', (tester) async {
      SpoilerShieldPrefs.enabled = true;
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 300,
            child: SpoilerShield(
              itemKey: 'ep1',
              started: false,
              compact: true,
              child: Text('desc'),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);
      expect(find.text('Spoiler hidden — tap to reveal'), findsNothing);
    });
  });

  group('SpoilerShieldedArt', () {
    testWidgets('blurs untouched art, leaves started art plain',
        (tester) async {
      SpoilerShieldPrefs.enabled = true;
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 116,
            height: 65,
            child: SpoilerShieldedArt(
              started: false,
              child: ColoredBox(color: Colors.red),
            ),
          ),
        ),
      );
      expect(find.byType(ImageFiltered), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);

      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 116,
            height: 65,
            child: SpoilerShieldedArt(
              started: true,
              child: ColoredBox(color: Colors.red),
            ),
          ),
        ),
      );
      expect(find.byType(ImageFiltered), findsNothing);
    });
  });
}
