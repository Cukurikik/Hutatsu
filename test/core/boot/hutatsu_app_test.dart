// Ronde 4: HutatsuApp listeners/sync extracted into controllers.
// Wiring test: pumping the real HutatsuApp must still register every
// preference/network listener on mount and remove them all on unmount, and
// a startup failure must still surface the boot error screen with retry.
//
// Two test-host facts shape this file:
// - Boot hangs in the test host (no platform plugins for the device/Hive
//   channels), so the deterministic failure path is the widget's own 45 s
//   watchdog: pumping 46 s of fake time trips it and shows BootErrorScreen.
// - ThemeController.revision keeps a listener after unmount: the pre-existing
//   ThemeRepaintObserver (constructed with the state, never disposed) holds
//   one for the app lifetime. That is out of this round's scope, so the
//   detach check covers the other six notifiers.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/hutatsu_app.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';
import 'package:hutatsu/core/network/network_status.dart';
import 'package:hutatsu/core/theme/app_font_prefs.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/onboarding/boot_error_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await sl.reset();
    // No real network: initState refreshes NetworkStatus.
    NetworkStatus.probe = () async => true;
    NetworkStatus.confirmDelay = Duration.zero;
  });

  tearDown(() async {
    await sl.reset();
    NetworkStatus.online.value = null;
  });

  // `hasListeners` is protected on ChangeNotifier; the ignore below is the
  // only way to observe listener registration from outside the widget.
  // ignore: invalid_use_of_protected_member
  bool hasListeners(ChangeNotifier notifier) => notifier.hasListeners;

  bool allListenersAttached() =>
      hasListeners(ThemeController.revision) &&
      hasListeners(AppFontPrefs.revision) &&
      hasListeners(LocaleController.revision) &&
      hasListeners(ZModePrefs.revision) &&
      hasListeners(MetadataProviderPrefs.revision) &&
      hasListeners(HomeRowsPrefs.revision) &&
      hasListeners(NetworkStatus.online);

  // ThemeController.revision excluded: ThemeRepaintObserver keeps its own
  // listener for the app lifetime (see the file header).
  bool otherListenersDetached() =>
      !hasListeners(AppFontPrefs.revision) &&
      !hasListeners(LocaleController.revision) &&
      !hasListeners(ZModePrefs.revision) &&
      !hasListeners(MetadataProviderPrefs.revision) &&
      !hasListeners(HomeRowsPrefs.revision) &&
      !hasListeners(NetworkStatus.online);

  Future<void> tripWatchdog(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 46));
    await tester.pump();
    expect(find.byType(BootErrorScreen), findsOneWidget);
  }

  testWidgets('mount registers all listeners, unmount removes them', (
    tester,
  ) async {
    await tester.pumpWidget(const HutatsuApp());
    await tester.pump();
    expect(allListenersAttached(), isTrue);

    // Trip the watchdog first: it consumes the 45 s timeout timer, so no
    // timer is left pending when the tree is disposed.
    await tripWatchdog(tester);
    expect(allListenersAttached(), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(otherListenersDetached(), isTrue);
  });

  testWidgets('startup failure shows the boot error screen', (tester) async {
    await tester.pumpWidget(const HutatsuApp());
    await tripWatchdog(tester);
    expect(allListenersAttached(), isTrue);
  });
}
