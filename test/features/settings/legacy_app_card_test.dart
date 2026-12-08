import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/core/legacy_app/legacy_app_service.dart';
import 'package:watch_app/features/settings/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('hutatsu/legacy_app');
  var installed = false;
  final uninstallCalls = <MethodCall>[];

  /// Installed once in setUp so the card's `isInstalled()` future can reach
  /// the channel — without it the call would throw MissingPluginException.
  void installNativeStub() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'isInstalled') return installed;
          if (call.method == 'uninstall') {
            uninstallCalls.add(call);
            return true;
          }
          return null;
        });
  }

  setUp(() {
    installed = false;
    uninstallCalls.clear();
    LegacyAppService.isSupported = () => true; // reach the Android-only paths
    installNativeStub();
  });

  tearDown(() {
    LegacyAppService.resetSupportedForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpCard(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyAppCard())),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('card is hidden when the legacy app is not installed',
      (tester) async {
    installed = false;
    await pumpCard(tester);

    expect(find.text('Old Zangetsu app detected'), findsNothing);
    expect(find.text('Remove Old Zangetsu'), findsNothing);
  });

  testWidgets('card shows and the button fires the uninstall intent',
      (tester) async {
    installed = true;
    await pumpCard(tester);

    expect(find.text('Old Zangetsu app detected'), findsOneWidget);
    expect(find.text('Remove Old Zangetsu'), findsOneWidget);

    await tester.tap(find.text('Remove Old Zangetsu'));
    await tester.pump();

    expect(uninstallCalls, hasLength(1));
    expect(uninstallCalls.single.method, 'uninstall');
  });

  testWidgets('card is hidden when the native side cannot be reached',
      (tester) async {
    // No stub for this test: the channel throws, the service returns false.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await pumpCard(tester);

    expect(find.text('Old Zangetsu app detected'), findsNothing);
  });
}
