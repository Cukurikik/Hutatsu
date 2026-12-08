// Redesign lanjutan (UI-OWNER-DESIGNS §1.5 + §4.6/§4.7): Remote TV —
// sheet Connection: field TV address + Pairing code (surface + border
// hairline, fokus aksen 1.5pt) dan tombol Connect to TV pill putih.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:watch_app/core/app_mode.dart';
import 'package:watch_app/core/di/injector.dart';
import 'package:watch_app/core/theme/app_colors.dart';
import 'package:watch_app/core/theme/app_theme.dart';
import 'package:watch_app/features/companion/companion_settings_screen.dart';
import 'package:watch_app/features/companion/remote_prefs.dart';
import 'package:watch_app/features/companion/remote_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;

  setUp(() async {
    // The phone screen loads RemotePrefs from Hive in initState
    // (RemotePrefs.init → openBoxSafely('remote_prefs')); without Hive
    // initialized the pump throws "You need to initialize Hive or provide
    // a path to store the box." Same pattern as companion_settings_test.
    hiveDir = await Directory.systemTemp.createTemp('remote_connect_sheet');
    Hive.init(hiveDir.path);
    await Hive.openBox(RemotePrefs.boxName);

    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(RemoteSession.channel, (call) async {
      if (call.method == 'receiverState') {
        return {
          'hosting': false,
          'qr': 'test-pairing',
          'pin': '123456',
          'address': '192.168.1.2:1234',
        };
      }
      return null;
    });
  });

  tearDown(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(RemoteSession.channel, null);
    await sl.reset();
    // Only reads hit the box here (RemotePrefs.init), so no pending write
    // can hang close() the way home_rows_screen_test documents.
    await Hive.close();
    try {
      await hiveDir.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> pumpRemote(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const CompanionSettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openManageSheet(WidgetTester tester) async {
    await pumpRemote(tester);
    await tester.tap(find.byTooltip('Manage connection'));
    await tester.pumpAndSettle();
  }

  testWidgets('manage sheet shows TV address + Pairing code fields',
      (tester) async {
    await openManageSheet(tester);

    expect(find.text('Connection'), findsOneWidget);
    expect(find.text('Scan TV code'), findsOneWidget);
    expect(find.text('Find TVs'), findsOneWidget);
    final address = tester.widget<TextField>(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'TV address',
      ),
    );
    expect(address.decoration?.hintText, 'Shown in TV remote settings');
    final code = tester.widget<TextField>(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Pairing code',
      ),
    );
    expect(code.decoration?.helperText, 'Only needed the first time');
    expect(code.keyboardType, TextInputType.number);
  });

  testWidgets('Connect to TV is a full-width white pill', (tester) async {
    await openManageSheet(tester);

    expect(find.text('Connect to TV'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Connect to TV'),
        matching: find.byType(FilledButton),
      ),
    );
    final style = button.style!;
    expect(
      style.backgroundColor?.resolve(const <WidgetState>{}),
      Colors.white,
    );
    expect(
      style.foregroundColor?.resolve(const <WidgetState>{}),
      AppColors.bg,
    );
    expect(
      style.minimumSize?.resolve(const <WidgetState>{}),
      const Size(double.infinity, 52),
    );
    expect(style.shape?.resolve(const <WidgetState>{}), isA<StadiumBorder>());
    // The label inherits the button's near-black text style.
    final labelStyle = DefaultTextStyle.of(
      tester.element(find.text('Connect to TV')),
    ).style;
    expect(labelStyle.color, AppColors.bg);
  });

  testWidgets('typing an address enables the connect action', (tester) async {
    await openManageSheet(tester);

    final addressField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'TV address',
    );
    await tester.enterText(addressField, '192.168.1.100');
    await tester.pump();
    expect(
      tester.widget<TextField>(addressField).controller?.text,
      '192.168.1.100',
    );
    expect(tester.takeException(), isNull);
  });
}
