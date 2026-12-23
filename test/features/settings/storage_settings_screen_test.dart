import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';

void main() {
  setUp(() {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
  });
  tearDown(() async {
    await sl.reset();
  });

  Widget app({
    Future<void> Function()? image,
    Future<void> Function()? provider,
  }) => MaterialApp(
    home: StorageSettingsScreen(
      clearTimeout: const Duration(milliseconds: 300),
      imageCacheClearer: image,
      providerCacheClearer: provider,
    ),
  );

  testWidgets(
    'hung provider clear stops at deadline, says failure, tap retries',
    (tester) async {
      var calls = 0;
      var hang = true;
      await tester.pumpWidget(
        app(
          provider: () {
            calls++;
            return hang ? Completer<void>().future : Future<void>.value();
          },
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Clear provider cache'));
      await tester.pump();
      // Busy spinner while it runs; a second tap cannot spam it.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Clear provider cache'));
      await tester.pump();
      expect(calls, 1);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      expect(find.text('Provider cache cleared'), findsNothing);
      // The row is alive again: retry reaches the clearer and succeeds.
      hang = false;
      ScaffoldMessenger.of(
        tester.element(find.byType(StorageSettingsScreen)),
      ).hideCurrentSnackBar();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Clear provider cache'));
      await tester.pump();
      expect(calls, 2);
      await tester.pump();
      expect(find.text('Provider cache cleared'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('throwing image clear is honest, not a cleared claim', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(image: () async => throw StateError('disk gone')),
    );
    await tester.pump();
    await tester.tap(find.text('Clear image cache'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    expect(find.text('Image cache cleared'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
