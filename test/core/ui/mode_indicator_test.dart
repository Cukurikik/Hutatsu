import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/mode_indicator.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  group('resolveHutatsuModes', () {
    test('nothing active shows nothing', () {
      expect(
        resolveHutatsuModes(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
          online: true,
        ),
        isEmpty,
      );
    });

    test('Kids only when identity loaded and profile is Kids', () {
      expect(
        resolveHutatsuModes(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
          online: true,
        ),
        [HutatsuMode.kids],
      );
      // Identity not loaded yet: claim nothing, even if a stale
      // profile object says Kids.
      expect(
        resolveHutatsuModes(
          identityLoaded: false,
          isKidsProfile: true,
          incognito: false,
          online: true,
        ),
        isEmpty,
      );
    });

    test('incognito mirrors the switch regardless of identity', () {
      expect(
        resolveHutatsuModes(
          identityLoaded: false,
          isKidsProfile: false,
          incognito: true,
          online: true,
        ),
        [HutatsuMode.incognito],
      );
    });

    test('offline only on a real false, never on unknown', () {
      expect(
        resolveHutatsuModes(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
          online: null,
        ),
        isEmpty,
      );
      expect(
        resolveHutatsuModes(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
          online: false,
        ),
        [HutatsuMode.offline],
      );
    });

    test('all three stack in kids, incognito, offline order', () {
      expect(
        resolveHutatsuModes(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: true,
          online: false,
        ),
        [HutatsuMode.kids, HutatsuMode.incognito, HutatsuMode.offline],
      );
    });
  });

  group('ModeIndicator widget', () {
    testWidgets('shows no chip when no mode is active', (tester) async {
      await tester.pumpWidget(
        _host(
          ModeIndicator(
            incognito: ValueNotifier(false),
            online: ValueNotifier(true),
            identity: () => (loaded: true, isKids: false),
          ),
        ),
      );
      expect(find.byIcon(Icons.child_care_rounded), findsNothing);
      expect(find.byIcon(Icons.visibility_off_rounded), findsNothing);
      expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
      expect(find.text('Incognito'), findsNothing);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('shows all three chips with mode labels only', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          ModeIndicator(
            incognito: ValueNotifier(true),
            online: ValueNotifier(false),
            identity: () => (loaded: true, isKids: true),
          ),
        ),
      );
      expect(find.text('Kids profile'), findsOneWidget);
      expect(find.text('Incognito'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.byIcon(Icons.child_care_rounded), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
      // Never takes taps or focus.
      expect(find.byType(IgnorePointer), findsWidgets);
      expect(find.byType(ExcludeFocus), findsOneWidget);
    });

    testWidgets('unloaded identity hides the Kids chip', (tester) async {
      await tester.pumpWidget(
        _host(
          ModeIndicator(
            incognito: ValueNotifier(false),
            online: ValueNotifier(true),
            identity: () => (loaded: false, isKids: true),
          ),
        ),
      );
      expect(find.text('Kids profile'), findsNothing);
    });

    testWidgets('chips follow live notifier changes', (tester) async {
      final incognito = ValueNotifier(false);
      final online = ValueNotifier<bool?>(null);
      await tester.pumpWidget(
        _host(
          ModeIndicator(
            incognito: incognito,
            online: online,
            identity: () => (loaded: true, isKids: false),
          ),
        ),
      );
      expect(find.text('Incognito'), findsNothing);
      expect(find.text('Offline'), findsNothing);

      incognito.value = true;
      online.value = false;
      await tester.pump();
      expect(find.text('Incognito'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);

      incognito.value = false;
      online.value = true;
      await tester.pump();
      expect(find.text('Incognito'), findsNothing);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('semantics announces modes, nothing else', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          ModeIndicator(
            incognito: ValueNotifier(true),
            online: ValueNotifier(false),
            identity: () => (loaded: true, isKids: true),
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('Kids profile, Incognito, Offline'),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
