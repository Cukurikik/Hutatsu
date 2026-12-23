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
        resolveHutatsuModes(incognito: false, online: true),
        isEmpty,
      );
    });

    test('incognito mirrors the switch', () {
      expect(
        resolveHutatsuModes(incognito: true, online: true),
        [HutatsuMode.incognito],
      );
    });

    test('offline only on a real false, never on unknown', () {
      expect(
        resolveHutatsuModes(incognito: false, online: null),
        isEmpty,
      );
      expect(
        resolveHutatsuModes(incognito: false, online: false),
        [HutatsuMode.offline],
      );
    });

    test('both stack in incognito, offline order', () {
      expect(
        resolveHutatsuModes(incognito: true, online: false),
        [HutatsuMode.incognito, HutatsuMode.offline],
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
          ),
        ),
      );
      expect(find.byIcon(Icons.visibility_off_rounded), findsNothing);
      expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
      expect(find.text('Incognito'), findsNothing);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('shows both chips with mode labels only', (tester) async {
      await tester.pumpWidget(
        _host(
          ModeIndicator(
            incognito: ValueNotifier(true),
            online: ValueNotifier(false),
          ),
        ),
      );
      expect(find.text('Incognito'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
      // Never takes taps or focus.
      expect(find.byType(IgnorePointer), findsWidgets);
      expect(find.byType(ExcludeFocus), findsOneWidget);
    });

    testWidgets('unknown online state hides the offline chip', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          ModeIndicator(
            incognito: ValueNotifier(false),
            online: ValueNotifier<bool?>(null),
          ),
        ),
      );
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('chips follow live notifier changes', (tester) async {
      final incognito = ValueNotifier(false);
      final online = ValueNotifier<bool?>(null);
      await tester.pumpWidget(
        _host(ModeIndicator(incognito: incognito, online: online)),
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
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('Incognito, Offline'),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
