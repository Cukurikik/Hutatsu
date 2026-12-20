import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/stats/activity_ledger.dart';
import 'package:hutatsu/core/stats/stats_aggregate.dart';
import 'package:hutatsu/core/stats/streak_prefs.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/features/statistics/statistics_screen.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  late Directory dir;
  late FakeClock clock;
  late ActivityLedger ledger;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('statistics_streak_d8');
    Hive.init(dir.path);
    await ActivityLedger.init();
    await StreakPrefs.init();
    clock = FakeClock(DateTime(2026, 12, 16, 20));
    ledger = ActivityLedger(clock: clock);
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    if (sl.isRegistered<ViewerProfileStore>()) {
      await sl.unregister<ViewerProfileStore>();
    }
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> seed() async {
    final box = Hive.box<Map>(ActivityLedger.boxName);
    await ledger.ensureRecordingStarted();
    final entry = LedgerEntry(
      profileId: 'default',
      localDate: '2026-12-16',
      kind: StatsKind.watch,
      sourceId: 'src',
      showId: 'show1',
      identityKey: statsIdentityKey(sourceId: 'src', showId: 'show1'),
      unitKey: 'ep1',
      title: 'Judul Hebat',
      genres: const ['Action'],
      format: 'anime',
      recordedMs: 90 * 60 * 1000,
      completed: true,
      isAdult: false,
    );
    await box.put('day:2026-12-16:watch:seed', entry.toMap());
  }

  Widget app({void Function(String)? onShare}) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: StatisticsScreen(
      ledger: ledger,
      profileId: kDefaultProfileId,
      legacy: const LegacySummary(),
      clock: clock,
      onShare: onShare,
      identityLoadedOverride: true,
      isKidsOverride: false,
    ),
  );

  Future<void> pumpTall(WidgetTester tester, Widget widget) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(widget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> tapToggle(WidgetTester tester) async {
    // runAsync: the toggle is a real Hive write; under FakeAsync it
    // dangles and tearDown's Hive.close() waits on it forever.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('streak-toggle')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('toggle off hides cards and Wrapped streak, on restores', (
    tester,
  ) async {
    await tester.runAsync(seed);
    String? shared;
    await pumpTall(tester, app(onShare: (t) => shared = t));
    expect(find.textContaining('Current streak, all time'), findsWidgets);
    await tapToggle(tester);
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const ValueKey('streak-toggle')))
          .value,
      isFalse,
    );
    expect(find.textContaining('Current streak, all time'), findsNothing);
    expect(find.textContaining('Longest streak, all time'), findsNothing);
    expect(StreakPrefs.enabledFor('local', kDefaultProfileId), isFalse);
    await tester.tap(find.text('Share Wrapped'));
    await tester.pump();
    expect(shared, isNotNull);
    expect(shared, isNot(contains('streak')));
    await tapToggle(tester);
    expect(find.textContaining('Current streak, all time'), findsWidgets);
  });

  testWidgets('incognito hides streak and toggle, share excludes it', (
    tester,
  ) async {
    await tester.runAsync(seed);
    String? shared;
    await pumpTall(tester, app(onShare: (t) => shared = t));
    expect(find.textContaining('Current streak, all time'), findsWidgets);
    IncognitoMode.notifier.value = true;
    await tester.pump();
    expect(find.byKey(const ValueKey('streak-toggle')), findsNothing);
    expect(find.textContaining('Current streak, all time'), findsNothing);
    await tester.tap(find.text('Share Wrapped'));
    await tester.pump();
    // HEAD share gate is fail-closed in incognito: nothing shares.
    expect(shared, isNull);
    IncognitoMode.notifier.value = false;
    await tester.pump();
    expect(find.byKey(const ValueKey('streak-toggle')), findsOneWidget);
    expect(find.textContaining('Current streak, all time'), findsWidgets);
  });

  testWidgets('unloaded identity fails closed: no streak, no toggle', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await seed();
      await ViewerProfileStore.init();
    });
    sl.registerSingleton<ViewerProfileStore>(
      ViewerProfileStore(currentUserId: () => 'user-1'),
    );
    await pumpTall(tester, app());
    expect(find.byKey(const ValueKey('streak-toggle')), findsNothing);
    expect(find.textContaining('Current streak, all time'), findsNothing);
    expect(find.text('1 h 30 min'), findsOneWidget);
  });
}
