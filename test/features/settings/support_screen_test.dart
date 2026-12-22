import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/support_report.dart';
import 'package:hutatsu/features/settings/support_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

const _context = SupportContext(
  appVersion: '2.3.7',
  build: '23781',
  device: 'Test Phone - Android 15 (SDK 35)',
  form: 'phone',
  locale: 'en',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('empty note: send stays disabled until log consent',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var sent = 0;
    await tester.pumpWidget(_app(SupportScreen(
      initialContext: _context,
      sendBlockedOverride: false,
      sendOverride: (_) async {
        sent++;
        return 'ABC123';
      },
    )));
    await tester.pumpAndSettle();

    // Context preview is visible before any consent.
    expect(find.text('2.3.7+23781'), findsOneWidget);
    final sendButton = find.widgetWithText(FilledButton, 'Send report');
    expect(sendButton, findsOneWidget);
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);

    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNotNull);

    await tester.ensureVisible(sendButton);
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(sent, 1);
    expect(find.textContaining('ABC123'), findsOneWidget);
  });

  testWidgets('cooldown blocks a second send inside a minute',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      'support_last_sent_ms': now - 30000,
    });
    await tester.pumpWidget(_app(SupportScreen(
      initialContext: _context,
      sendBlockedOverride: false,
      nowMsOverride: () => now,
      sendOverride: (_) async => 'ABC123',
    )));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Wait 30s'), findsOneWidget);
    final button = find.byType(FilledButton);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
  });
}
