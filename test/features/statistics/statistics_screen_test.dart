import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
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
    dir = await Directory.systemTemp.createTemp('statistics_screen');
    Hive.init(dir.path);
    await ActivityLedger.init();
    clock = FakeClock(DateTime(2026, 12, 16, 20));
    ledger = ActivityLedger(
      clock: clock,
      metadataLookup: (sourceId, showId, showUrl) =>
          (
            genres: const ['Action'],
            format: 'anime',
            isAdult: false,
            externalKeys: const <String>[],
          ),
    );
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> seed() async {
    // 90 recorded minutes across two saves inside the delta cap is not
    // possible in one jump, so seed the daily row directly: the screen
    // reads the same ledger the hook writes.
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
      estimatedMs: 45 * 60 * 1000,
      completed: true,
    );
    await box.put('day:2026-12-16:watch:seed', entry.toMap());
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Widget app({void Function(String)? onShare, LegacySummary? legacy}) =>
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StatisticsScreen(
          ledger: ledger,
          profileId: kDefaultProfileId,
          legacy: legacy ?? const LegacySummary(),
          clock: clock,
          onShare: onShare,
        ),
      );

  testWidgets('empty ledger + legacy shows honest empty and legacy card', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(legacy: const LegacySummary(watchTitles: 5, mangaTitles: 2)),
    );
    await settle(tester);
    expect(find.textContaining('No activity recorded yet'), findsOneWidget);
    expect(find.textContaining('History on this device'), findsOneWidget);
    expect(
      find.textContaining('including titles from before recording started'),
      findsOneWidget,
    );
    expect(find.textContaining('5 watched titles'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byType(FilledButton),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final share = tester.widget<FilledButton>(
      find.byType(FilledButton),
    );
    expect(share.onPressed, isNull);
  });

  testWidgets('recorded and estimated shown separately, never summed', (
    tester,
  ) async {
    await tester.runAsync(seed);
    String? shared;
    await tester.pumpWidget(app(onShare: (t) => shared = t));
    await settle(tester);
    expect(find.text('1 h 30 min'), findsOneWidget);
    expect(find.text('45 min'), findsOneWidget);
    expect(find.textContaining('2 h 15 min'), findsNothing);
    expect(find.textContaining('Since recording started'), findsOneWidget);
    expect(find.textContaining('content seconds'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Action'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Action'), findsOneWidget);
    // Opening the screen must not share anything.
    expect(shared, isNull);
    await tester.scrollUntilVisible(
      find.text('Share Wrapped'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, isNotNull);
    expect(shared, contains('1 h 30 min'));
    expect(shared, contains('Action'));
    expect(shared, isNot(contains('default')));
  });

  testWidgets('period switch to an empty month shows period empty state', (
    tester,
  ) async {
    // Seed last month only.
    final box = Hive.box<Map>(ActivityLedger.boxName);
    final entry = LedgerEntry(
      profileId: 'default',
      localDate: '2026-11-10',
      kind: StatsKind.watch,
      sourceId: 'src',
      showId: 'show1',
      identityKey: statsIdentityKey(sourceId: 'src', showId: 'show1'),
      unitKey: 'ep1',
      title: 'Judul',
      recordedMs: 600000,
      completed: true,
    );
    await tester.runAsync(() async {
      await ledger.ensureRecordingStarted();
      await box.put('day:2026-11-10:watch:seed', entry.toMap());
    });
    await tester.pumpWidget(app());
    await settle(tester);
    expect(find.text('10 min'), findsOneWidget);
    await tester.tap(find.text('Month'));
    await settle(tester);
    expect(
      find.text('No activity recorded in this period.'),
      findsOneWidget,
    );
    expect(find.text('10 min'), findsNothing);
  });

  testWidgets('semantics label carries value and unit; text scale 2x ok', (
    tester,
  ) async {
    await tester.runAsync(seed);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: app(),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('1 h 30 min'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final semantics = tester.getSemantics(
      find.bySemanticsLabel('Recorded time: 1 h 30 min'),
    );
    expect(semantics.label, 'Recorded time: 1 h 30 min');
  });


  testWidgets('share names the period, all-time streak, genre coverage',
      (tester) async {
    await tester.runAsync(seed);
    String? shared;
    await tester.pumpWidget(app(onShare: (t) => shared = t));
    await settle(tester);
    // Semantics must not duplicate the count ("Episodes finished: 1: 1").
    expect(find.bySemanticsLabel('Episodes finished: 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Share Wrapped'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, contains('Period: all recorded time'));
    expect(shared, contains('all time'));
    expect(shared, contains('Genre known for 100%'));
    // Switch to Month and share again: the period line must follow.
    await tester.scrollUntilVisible(
      find.text('Month'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Month'));
    await settle(tester);
    shared = null;
    await tester.scrollUntilVisible(
      find.text('Share Wrapped'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, contains('Period: this month'));
  });

  testWidgets('streak toggle off hides cards and Wrapped streak line',
      (tester) async {
    StreakPrefs.enabled = true;
    await tester.runAsync(seed);
    String? shared;
    await tester.pumpWidget(app(onShare: (t) => shared = t));
    await settle(tester);
    expect(find.text('Show streak'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Current streak, all time'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Current streak, all time'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byType(Switch),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(Switch));
    await settle(tester);
    expect(StreakPrefs.enabled, isFalse);
    await tester.scrollUntilVisible(
      find.text('Share Wrapped'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Current streak, all time'), findsNothing);
    expect(find.textContaining('Longest streak, all time'), findsNothing);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, isNotNull);
    expect(shared, isNot(contains('streak')));
    await tester.runAsync(() => StreakPrefs.setEnabled(true));
  });

  testWidgets('TV size renders and D-pad reaches the share button', (
    tester,
  ) async {
    await tester.runAsync(seed);
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? shared;
    await tester.pumpWidget(app(onShare: (t) => shared = t));
    await settle(tester);
    expect(tester.takeException(), isNull);
    // Focus the period selector, then walk down to Share with the D-pad.
    await tester.tap(find.text('All'));
    await settle(tester);
    for (var i = 0; i < 12 && shared == null; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
    }
    expect(shared, isNotNull);
  });
}
