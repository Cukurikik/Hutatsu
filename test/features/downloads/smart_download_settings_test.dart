import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/smart_download.dart';
import 'package:hutatsu/features/downloads/smart_download_settings.dart';
import 'package:hutatsu/l10n/l10n.dart';

Widget harness({
  required SmartDownloadPrefs prefs,
  required ValueChanged<SmartDownloadPrefs> onChanged,
  SmartHoldReason? hold,
  int poolBytes = 0,
  int poolUnknownCount = 0,
  int budgetUsageBytes = 0,
  int budgetUnknownCount = 0,
  bool tv = false,
  Locale locale = const Locale('en'),
  Listenable? statusListenable,
  ({int poolBytes, int poolUnknownCount}) Function()? poolOf,
  SmartHoldReason? Function()? holdOf,
}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: SmartDownloadSettingsSection(
          prefs: prefs,
          onChanged: onChanged,
          hold: hold,
          poolBytes: poolBytes,
          poolUnknownCount: poolUnknownCount,
          budgetUsageBytes: budgetUsageBytes,
          budgetUnknownCount: budgetUnknownCount,
          tv: tv,
          statusListenable: statusListenable,
          poolOf: poolOf,
          holdOf: holdOf,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('U1 opt-in off: sub-controls visible but disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(prefs: const SmartDownloadPrefs(), onChanged: (_) {}),
    );
    await tester.pumpAndSettle();
    expect(find.text('Smart downloads'), findsOneWidget);
    final wifi = tester.widget<Switch>(
      find.byKey(const ValueKey('smart-wifi')),
    );
    expect(wifi.onChanged, isNull);
    final plus = tester.widget<IconButton>(
      find.byKey(const ValueKey('smart-count-plus')),
    );
    expect(plus.onPressed, isNull);
    // Defaults are shown, not hidden: next 3, no limit (never "0 GB").
    expect(find.text('Keep next 3'), findsOneWidget);
    // Both the smart-pool cap and the total budget default to no limit.
    expect(find.textContaining('No limit'), findsNWidgets(2));
    expect(find.textContaining('0 GB'), findsNothing);
  });

  testWidgets('U2/U3 turning on enables controls, stepper clamps', (
    tester,
  ) async {
    var prefs = const SmartDownloadPrefs();
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => harness(
          prefs: prefs,
          onChanged: (v) => setState(() => prefs = v),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('smart-enabled')));
    await tester.pumpAndSettle();
    expect(prefs.enabled, isTrue);
    expect(prefs.wifiOnly, isTrue); // default stays on

    await tester.tap(find.byKey(const ValueKey('smart-count-plus')));
    await tester.pumpAndSettle();
    expect(prefs.count, 4);
    expect(find.text('Keep next 4'), findsOneWidget);

    // Clamp at max: plus disables at 10.
    prefs = prefs.copyWith(count: SmartDownloadPrefs.countMax);
    await tester.pumpWidget(
      harness(prefs: prefs, onChanged: (v) => prefs = v),
    );
    await tester.pumpAndSettle();
    final plus = tester.widget<IconButton>(
      find.byKey(const ValueKey('smart-count-plus')),
    );
    expect(plus.onPressed, isNull);
  });

  testWidgets('U4 cap stepper shows pool usage separately from manual', (
    tester,
  ) async {
    var prefs = const SmartDownloadPrefs(
      enabled: true,
      capBytes: 5 << 30,
    );
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => harness(
          prefs: prefs,
          poolBytes: 2 << 30,
          onChanged: (v) => setState(() => prefs = v),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Smart downloads:'), findsOneWidget);
    expect(find.textContaining('manual downloads are not counted'),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('smart-cap-plus')));
    await tester.pumpAndSettle();
    expect(prefs.capBytes, 10 << 30);
    await tester.tap(find.byKey(const ValueKey('smart-cap-minus')));
    await tester.pumpAndSettle();
    expect(prefs.capBytes, 5 << 30);
  });

  testWidgets('U5 waiting-for-Wi-Fi label is honest text, not a spinner', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        prefs: const SmartDownloadPrefs(enabled: true),
        hold: SmartHoldReason.waitingWifi,
        onChanged: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('smart-status')), findsOneWidget);
    expect(find.text('Waiting for Wi-Fi'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('U6/U7 storage-full and unknown-size labels', (tester) async {
    await tester.pumpWidget(
      harness(
        prefs: const SmartDownloadPrefs(enabled: true, capBytes: 1 << 30),
        hold: SmartHoldReason.storageFull,
        onChanged: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Smart storage is full'), findsOneWidget);
    // Toggle can still be turned off while full.
    final toggle = tester.widget<Switch>(
      find.byKey(const ValueKey('smart-enabled')),
    );
    expect(toggle.onChanged, isNotNull);

    await tester.pumpWidget(
      harness(
        prefs: const SmartDownloadPrefs(enabled: true, capBytes: 1 << 30),
        poolUnknownCount: 2,
        onChanged: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('unknown size'), findsOneWidget);
  });

  testWidgets('U8 limits note states foreground/torrent/DASH honestly', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        prefs: const SmartDownloadPrefs(enabled: true),
        onChanged: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('one at a time'), findsOneWidget);
    expect(find.textContaining('Torrent and DASH'), findsOneWidget);
  });

  testWidgets('U9 TV: D-pad select toggles, focus reaches steppers', (
    tester,
  ) async {
    var prefs = const SmartDownloadPrefs(enabled: true);
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => harness(
          prefs: prefs,
          tv: true,
          onChanged: (v) => setState(() => prefs = v),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Enabled row autofocuses on TV; OK turns it off.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(prefs.enabled, isFalse);
    // TvFocusable dedupes activations within 250 ms of real time.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    // Back on, then Tab to the count stepper minus and activate.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(prefs.enabled, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(prefs.count, 2);
  });

  testWidgets('U10 TV status label visible without interaction', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        prefs: const SmartDownloadPrefs(enabled: true),
        hold: SmartHoldReason.waitingWifi,
        tv: true,
        onChanged: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Waiting for Wi-Fi'), findsOneWidget);
  });

  testWidgets('U12 Indonesian and Arabic RTL render without overflow', (
    tester,
  ) async {
    for (final locale in [const Locale('id'), const Locale('ar')]) {
      await tester.pumpWidget(
        harness(
          prefs: const SmartDownloadPrefs(enabled: true, capBytes: 5 << 30),
          hold: SmartHoldReason.storageFull,
          locale: locale,
          onChanged: (_) {},
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$locale');
      expect(find.byKey(const ValueKey('smart-status')), findsOneWidget);
    }
    // RTL direction actually applied for Arabic.
    final direction = Directionality.of(
      tester.element(find.byKey(const ValueKey('smart-status'))),
    );
    expect(direction, TextDirection.rtl);
  });

  testWidgets('status label is live, not a snapshot at open', (
    tester,
  ) async {
    final notifier = ValueNotifier<int>(0);
    addTearDown(notifier.dispose);
    SmartHoldReason? hold;
    await tester.pumpWidget(
      harness(
        prefs: const SmartDownloadPrefs(enabled: true),
        onChanged: (_) {},
        statusListenable: notifier,
        holdOf: () => hold,
        poolOf: () => (poolBytes: 0, poolUnknownCount: 0),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('smart-status')), findsNothing);
    hold = SmartHoldReason.waitingWifi;
    notifier.value++;
    await tester.pumpAndSettle();
    expect(find.text('Waiting for Wi-Fi'), findsOneWidget);
  });

  testWidgets('budget row shows total usage, remaining and unknown count',
      (tester) async {
    var prefs = const SmartDownloadPrefs(
      enabled: true,
      budgetBytes: 5 << 30,
    );
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => harness(
          prefs: prefs,
          budgetUsageBytes: 2 << 30,
          budgetUnknownCount: 1,
          hold: SmartHoldReason.budgetExceeded,
          onChanged: (v) => setState(() => prefs = v),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Download storage budget: 5 GB'),
        findsOneWidget);
    expect(find.textContaining('All downloads:'), findsOneWidget);
    expect(find.textContaining('manual downloads count too'),
        findsOneWidget);
    expect(find.textContaining('1 with unknown size'), findsOneWidget);
    expect(find.textContaining('Download budget reached'), findsOneWidget);
    expect(find.textContaining('nothing is deleted automatically'),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('smart-budget-plus')));
    await tester.pumpAndSettle();
    expect(prefs.budgetBytes, 10 << 30);
    await tester.tap(find.byKey(const ValueKey('smart-budget-minus')));
    await tester.pumpAndSettle();
    expect(prefs.budgetBytes, 5 << 30);
  });

  testWidgets('sub-1GB budget shows real size and can be turned off',
      (tester) async {
    var prefs = const SmartDownloadPrefs(
      enabled: true,
      budgetBytes: 512 << 20, // 512 MB, below the 1 GB step
    );
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => harness(
          prefs: prefs,
          budgetUsageBytes: 100 << 20,
          onChanged: (v) => setState(() => prefs = v),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Download storage budget: ~512 MB'),
        findsOneWidget);
    expect(find.textContaining('0 GB'), findsNothing);
    // Only the cap row may say No limit; the budget row must not.
    expect(find.textContaining('No limit'), findsOneWidget);
    final minus = tester.widget<IconButton>(
      find.byKey(const ValueKey('smart-budget-minus')),
    );
    expect(minus.onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('smart-budget-minus')));
    await tester.pumpAndSettle();
    expect(prefs.budgetBytes, 0); // stepped down to off
    // And plus from a sub-1GB budget goes to the 1 GB step.
    prefs = prefs.copyWith(budgetBytes: 512 << 20);
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => harness(
          prefs: prefs,
          onChanged: (v) => setState(() => prefs = v),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('smart-budget-plus')));
    await tester.pumpAndSettle();
    expect(prefs.budgetBytes, 1 << 30);
  });

  testWidgets('no hold label while smart downloads are off',
      (tester) async {
    await tester.pumpWidget(
      harness(
        prefs: const SmartDownloadPrefs(
          enabled: false,
          budgetBytes: 5 << 30,
          capBytes: 5 << 30,
        ),
        hold: SmartHoldReason.budgetExceeded,
        budgetUnknownCount: 2,
        poolUnknownCount: 1,
        onChanged: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('smart-status')), findsNothing);
    expect(find.textContaining('Download budget reached'), findsNothing);
  });

  testWidgets('budget unknown-size text does not promise raising helps',
      (tester) async {
    await tester.pumpWidget(
      harness(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          budgetBytes: 5 << 30,
        ),
        hold: SmartHoldReason.budgetUnknownSize,
        budgetUnknownCount: 1,
        onChanged: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    // Raising the budget does NOT release an unknown-size hold;
    // only known sizes or turning the budget off do.
    expect(find.textContaining('turned off'), findsOneWidget);
    expect(find.textContaining('budget is raised'), findsNothing);
    expect(find.textContaining('raise the budget'), findsNothing);
  });

  testWidgets('corrupt budget shows held/unknown, stepper clears it',
      (tester) async {
    var prefs = const SmartDownloadPrefs(
      enabled: true,
      budgetCorrupt: true,
    );
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => harness(
          prefs: prefs,
          onChanged: (v) => setState(() => prefs = v),
          hold: SmartHoldReason.budgetUnknownSize,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Honest UI: the corrupt budget is named as unreadable and the
    // stepper is the escape — deleting a download cannot clear a
    // corrupt limit, so that advice must not appear. Only the cap
    // row may say "No limit".
    expect(find.textContaining('could not be read'), findsWidgets);
    expect(find.textContaining('− / +'), findsWidgets);
    expect(find.textContaining('Delete the unknown-size'), findsNothing);
    expect(find.textContaining('No limit'), findsOneWidget);
    // Minus turns the corrupt budget off and clears the flag.
    await tester.tap(find.byKey(const ValueKey('smart-budget-minus')));
    await tester.pumpAndSettle();
    expect(prefs.budgetCorrupt, isFalse);
    expect(prefs.budgetBytes, 0);
  });

  testWidgets('corrupt cap shows stepper escape, not delete-record',
      (tester) async {
    var prefs = const SmartDownloadPrefs(
      enabled: true,
      capCorrupt: true,
    );
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => harness(
          prefs: prefs,
          onChanged: (v) => setState(() => prefs = v),
          hold: SmartHoldReason.unknownSize,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be read'), findsWidgets);
    expect(find.textContaining('− / +'), findsWidgets);
    expect(find.textContaining('Delete the unknown-size'), findsNothing);
    // Minus turns the corrupt cap off and clears the flag.
    await tester.tap(find.byKey(const ValueKey('smart-cap-minus')));
    await tester.pumpAndSettle();
    expect(prefs.capCorrupt, isFalse);
    expect(prefs.capBytes, 0);
  });

  test('cap step choices never include a literal 0 GB label path', () {
    expect(smartCapChoicesGb.first, 0);
    expect(smartCapStepGb(0, 1), 1);
    expect(smartCapStepGb(5 << 30, 1), 10);
    expect(smartCapStepGb(5 << 30, -1), 2);
    expect(smartCapStepGb(50 << 30, 1), 50);
    expect(smartCapStepGb(0, -1), 0);
    // Off-choice values step to the nearest choice, sub-1GB to off.
    expect(smartCapStepBytes(512 << 20, -1), 0);
    expect(smartCapStepBytes(512 << 20, 1), 1 << 30);
    expect(smartCapStepBytes(3 << 29, -1), 1 << 30); // 1.5 GB -> 1 GB
    expect(smartCapStepBytes(3 << 29, 1), 2 << 30);
    expect(smartCapStepBytes(60 << 30, -1), 50 << 30);
  });
}
