import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/transfer/transfer_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

const _profiles = [
  {'id': 'default', 'name': 'Home'},
  {'id': 'prof-b', 'name': 'Bee'},
];

void main() {
  late Directory hiveDir;
  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp();
    Hive.init(hiveDir.path);
  });
  tearDownAll(() async {
    await Hive.deleteFromDisk();
    if (hiveDir.existsSync()) await hiveDir.delete(recursive: true);
  });

  testWidgets('H4 TV choose screen: host options only, D-pad focus moves', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const TransferScreen(isTvOverride: true, debugProfiles: _profiles),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transfer-receive-here')), findsOneWidget);
    expect(find.byKey(const Key('transfer-send-from-here')), findsOneWidget);
    // A TV has no camera: no scan options.
    expect(find.byKey(const Key('transfer-send-to-device')), findsNothing);
    expect(
      find.byKey(const Key('transfer-receive-from-device')),
      findsNothing,
    );
    // Honest scope note is visible before anything starts.
    expect(find.textContaining('Extensions and sources'), findsOneWidget);

    final firstFocus = tester.binding.focusManager.primaryFocus;
    expect(firstFocus, isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    final secondFocus = tester.binding.focusManager.primaryFocus;
    expect(secondFocus, isNotNull);
    expect(secondFocus, isNot(firstFocus));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(tester.binding.focusManager.primaryFocus, firstFocus);
  });

  testWidgets('H5 phone choose screen offers scan both directions', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const TransferScreen(isTvOverride: false, debugProfiles: _profiles),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transfer-send-to-device')), findsOneWidget);
    expect(
      find.byKey(const Key('transfer-receive-from-device')),
      findsOneWidget,
    );
    expect(find.text('Bee'), findsOneWidget);
    await tester.tap(find.text('Bee'));
    await tester.pumpAndSettle();
    expect(find.text('Bee ✓'), findsOneWidget);
  });

  testWidgets('cancelled scan returns to choose screen', (tester) async {
    await tester.pumpWidget(
      _app(
        TransferScreen(
          isTvOverride: false,
          debugProfiles: _profiles,
          debugScanner: () async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer-send-to-device')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transfer-send-to-device')), findsOneWidget);
  });

  testWidgets('companion QR scanned in transfer flow is refused', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        TransferScreen(
          isTvOverride: false,
          debugProfiles: _profiles,
          debugScanner: () async =>
              'zan' 'getsu-remote://remote?v=1&address=192.168.1.2:1&qr=${'a' * 64}',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer-send-to-device')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('That QR code does not match'),
      findsOneWidget,
    );
  });

  testWidgets('M2 working phase has a cancel button back to choose', (
    tester,
  ) async {
    final scan = Completer<String?>();
    await tester.pumpWidget(
      _app(
        TransferScreen(
          isTvOverride: false,
          debugProfiles: _profiles,
          debugScanner: () => scan.future,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer-send-to-device')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('transfer-working-cancel')), findsOneWidget);
    await tester.tap(find.byKey(const Key('transfer-working-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transfer-send-to-device')), findsOneWidget);
    scan.complete(null);
    await tester.pumpAndSettle();
  });

  testWidgets('M2 Back during an active phase cancels to choose', (
    tester,
  ) async {
    final scan = Completer<String?>();
    await tester.pumpWidget(
      _app(
        TransferScreen(
          isTvOverride: true,
          debugProfiles: _profiles,
          debugScanner: () => scan.future,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Phone-only scan buttons are hidden on TV; use the host entry
    // is avoided here (real socket), so drive the guest path via a
    // phone screen instead below.
    expect(find.byKey(const Key('transfer-receive-here')), findsOneWidget);
    await tester.pumpWidget(
      _app(
        TransferScreen(
          isTvOverride: false,
          debugProfiles: _profiles,
          debugScanner: () => scan.future,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer-send-to-device')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('transfer-working-cancel')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transfer-send-to-device')), findsOneWidget);
    scan.complete(null);
    await tester.pumpAndSettle();
  });
}
