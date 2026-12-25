import 'dart:async';
import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/personal/personal_title_store.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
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
    await StreakPrefs.init();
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
    IncognitoMode.notifier.value = false;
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

  Widget app({
    void Function(String)? onShare,
    Future<void> Function(String)? shareOverride,
    LegacySummary? legacy,
    // Explicit non-Kids seam by default: with no override and no
    // registered profile store the screen now fails closed into the
    // Kids gate, so tests that mean "adult profile" must say so.
    // Pass isKids: null to probe that fail-closed path.
    bool? isKids = false,
    bool? incognito,
    bool? identityLoadedOverride = true,
  }) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: StatisticsScreen(
      ledger: ledger,
      profileId: kDefaultProfileId,
      legacy: legacy ?? const LegacySummary(),
      clock: clock,
      onShare: onShare,
      shareOverride: shareOverride,
      isKidsOverride: isKids,
      incognitoOverride: incognito,
      identityLoadedOverride: identityLoadedOverride,
    ),
  );

  Future<void> seedEntries(List<LedgerEntry> entries) async {
    final box = Hive.box<Map>(ActivityLedger.boxName);
    await ledger.ensureRecordingStarted();
    for (var i = 0; i < entries.length; i++) {
      await box.put('day:seed:$i', entries[i].toMap());
    }
  }

  LedgerEntry entry({
    required String showId,
    required String title,
    String localDate = '2026-12-16',
    List<String> genres = const [],
    int recordedMs = 3600000,
    bool? isAdult,
  }) => LedgerEntry(
    profileId: 'default',
    localDate: localDate,
    kind: StatsKind.watch,
    sourceId: 'src',
    showId: showId,
    identityKey: statsIdentityKey(sourceId: 'src', showId: showId),
    unitKey: 'ep1',
    title: title,
    genres: genres,
    format: 'anime',
    recordedMs: recordedMs,
    completed: true,
    isAdult: isAdult,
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
      find.byType(BarChart),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Genre label appears in top-5 list and fl_chart axis: exactly 2.
    expect(find.text('Action'), findsNWidgets(2));
    // fl_chart genre bars: recorded vs estimated stay separate rods,
    // summarised for screen readers instead of plotted-only.
    await tester.scrollUntilVisible(
      find.byType(BarChart),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(BarChart), findsOneWidget);
    // Genre name appears in the top-5 list and as the fl_chart axis label.
    expect(find.text('Action'), findsNWidgets(2));
    // Same summary on the top-5 list row and the chart card.
    expect(
      find.bySemanticsLabel(RegExp(r'Action:.*1 h 30 min.*45 min')),
      findsNWidgets(2),
    );
    // Opening the screen must not share anything.
    expect(shared, isNull);
    await tester.ensureVisible(find.text('Share Wrapped'));
    await settle(tester);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, isNotNull);
    expect(shared, contains('1 h 30 min'));
    expect(shared, contains('Action'));
    expect(shared, isNot(contains('default')));
    // Aggregate-only card: no title, safe or otherwise, is shared.
    expect(shared, isNot(contains('Judul Hebat')));
    expect(shared, contains('Active days: 1'));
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
    // The sticky share bar shrinks the viewport, so scroll the card
    // into view first; the assertion itself is unchanged.
    await tester.scrollUntilVisible(
      find.text('Episodes finished: 1'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.bySemanticsLabel('Episodes finished: 1'), findsOneWidget);
    await tester.ensureVisible(find.text('Share Wrapped'));
    await settle(tester);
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
    await tester.ensureVisible(find.text('Share Wrapped'));
    await settle(tester);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, contains('Period: this month'));
  });

  testWidgets('streak toggle off hides cards and Wrapped streak line',
      (tester) async {
    await tester.runAsync(
      () => StreakPrefs.setEnabledFor('local', const ProfileId('default'), true),
    );
    await tester.runAsync(seed);
    String? shared;
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(onShare: (t) => shared = t));
    await settle(tester);
    expect(find.text('Show streak'), findsOneWidget);
    expect(find.textContaining('Current streak, all time'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byType(Switch));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settle(tester);
    expect(
      StreakPrefs.enabledFor('local', const ProfileId('default')),
      isFalse,
    );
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
    await tester.runAsync(
      () => StreakPrefs.setEnabledFor('local', const ProfileId('default'), true),
    );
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
    // Enter is pressed only once Share itself holds focus: pressing it
    // at every stop toggles the streak switch on the way past, whose
    // unawaited Hive flush starts in the fake-async zone and then
    // deadlocks tearDown's Hive.close() (the 10-minute suite hang).
    await tester.tap(find.text('All'));
    await settle(tester);
    bool shareFocused() {
      var found = false;
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
            if (element.widget is FilledButton) found = true;
            return !found;
          });
      return found;
    }

    for (var i = 0; i < 12 && !shareFocused(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
    }
    expect(shareFocused(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(shared, isNotNull);
  });

  testWidgets(
      'personal card is live: incognito hides it, save updates it',
      (tester) async {
    late PersonalTitleStore personal;
    await tester.runAsync(() async {
      await ViewerProfileStore.init();
      final profiles = ViewerProfileStore(currentUserId: () => 'user-a');
      await profiles.loadForUser(attemptRemote: false);
      sl.registerSingleton<ViewerProfileStore>(profiles);
      await PersonalTitleStore.init();
      personal = PersonalTitleStore(
        currentIdentity: () => profiles.isLoadedForCurrentUser
            ? profiles.torrentIdentity
            : null,
      );
      sl.registerSingleton<PersonalTitleStore>(personal);
      await personal.save(
        const MediaItem(
          id: EntityId('show-1'),
          title: 'Test Show',
          url: WebUrl('http://test/show-1'),
          type: ProviderType.anime,
          sourceId: SourceId('test'),
        ),
        const PersonalTitleEntry(rating: 8, note: 'private'),
        stillAllowed: () => true,
      );
    });
    addTearDown(() async {
      IncognitoMode.notifier.value = false;
      await sl.reset();
    });
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await settle(tester);
    expect(find.textContaining('Titles you rated: 1'), findsOneWidget);

    // Incognito flip hides the card live, no rebuild trigger from
    // the test beyond the gate listenable itself.
    IncognitoMode.notifier.value = true;
    await settle(tester);
    expect(find.textContaining('Titles you rated'), findsNothing);
    IncognitoMode.notifier.value = false;
    await settle(tester);
    expect(find.textContaining('Titles you rated: 1'), findsOneWidget);

    // A new personal save (store revision) updates the count live.
    await tester.runAsync(() async {
      await personal.save(
        const MediaItem(
          id: EntityId('show-2'),
          title: 'Other Show',
          url: WebUrl('http://test/show-2'),
          type: ProviderType.anime,
          sourceId: SourceId('test'),
        ),
        const PersonalTitleEntry(rating: 6),
        stillAllowed: () => true,
      );
    });
    await settle(tester);
    expect(find.textContaining('Titles you rated: 2'), findsOneWidget);
  });

  testWidgets('Kids: adult/unknown hidden, legacy hidden, share aggregate',
      (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => seedEntries([
      entry(showId: 'safe', title: 'Judul Aman',
          genres: const ['Action'], isAdult: false),
      entry(showId: 'adult', title: 'Judul Dewasa',
          genres: const ['Rahasia'], recordedMs: 7200000, isAdult: true),
      entry(showId: 'unknown', title: 'Judul Misterius',
          genres: const ['Misteri'], recordedMs: 7200000),
    ]));
    String? shared;
    await tester.pumpWidget(app(
      onShare: (t) => shared = t,
      legacy: const LegacySummary(watchTitles: 5, mangaTitles: 2),
      isKids: true,
    ));
    await settle(tester);
    expect(find.textContaining('Kids profile'), findsOneWidget);
    expect(find.textContaining('2 adult or unverified'), findsOneWidget);
    expect(find.text('Judul Aman'), findsOneWidget);
    expect(find.text('Judul Dewasa'), findsNothing);
    expect(find.text('Judul Misterius'), findsNothing);
    expect(find.text('Rahasia'), findsNothing);
    expect(find.text('Misteri'), findsNothing);
    expect(find.textContaining('History on this device'), findsNothing);
    // Share gate Kids dicabut: kartu agregat terbit, judul/genre
    // dewasa tetap tidak pernah ikut.
    final share = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(share.onPressed, isNotNull);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, isNotNull);
    expect(shared, isNot(contains('Judul Dewasa')));
    expect(shared, isNot(contains('Rahasia')));
  });

  testWidgets('incognito: banner, share off, live toggle takes effect',
      (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(seed);
    String? shared;
    await tester.pumpWidget(app(onShare: (t) => shared = t));
    await settle(tester);
    expect(find.textContaining('Incognito is on'), findsNothing);
    // Toggle while the screen is open: banner + share off at once.
    IncognitoMode.notifier.value = true;
    await settle(tester);
    expect(find.textContaining('Incognito is on'), findsOneWidget);
    expect(
      find.textContaining('nothing new is being recorded'),
      findsOneWidget,
    );
    final share = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(share.onPressed, isNull);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, isNull);
    IncognitoMode.notifier.value = false;
    await settle(tester);
    expect(find.textContaining('Incognito is on'), findsNothing);
  });

  testWidgets('top-5 titles/genres, busiest, weekday, average, trend',
      (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => seedEntries([
      for (var i = 1; i <= 6; i++)
        entry(
          showId: 'show$i',
          title: 'Title$i',
          genres: ['Genre$i'],
          recordedMs: (70 - i * 10) * 60 * 1000,
          isAdult: false,
        ),
    ]));
    await tester.pumpWidget(app());
    await settle(tester);
    expect(tester.takeException(), isNull);
    for (var i = 1; i <= 5; i++) {
      expect(find.text('Title$i'), findsOneWidget, reason: 'Title$i');
      // Top-5 list row + fl_chart axis label.
      expect(find.text('Genre$i'), findsNWidgets(2), reason: 'Genre$i');
    }
    expect(find.text('Title6'), findsNothing);
    expect(find.text('Genre6'), findsNothing);
    expect(find.text('#5'), findsNWidgets(2));
    expect(find.text('Busiest day'), findsOneWidget);
    expect(find.text('Dec 16, 2026'), findsOneWidget);
    expect(find.text('Favorite day of the week'), findsOneWidget);
    // 2026-12-16 is a Wednesday.
    expect(find.text('Wednesday'), findsOneWidget);
    expect(find.text('Average per active day'), findsOneWidget);
    expect(find.text('Last 6 months (current month so far)'),
        findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'Dec 2026: recorded')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'Jul 2026: recorded 0 sec')),
      findsOneWidget,
    );
  });

  testWidgets('previous-month comparison and busiest day in share text',
      (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => seedEntries([
      entry(showId: 'prev', title: 'Bulan Lalu', localDate: '2026-11-10',
          recordedMs: 3600000, isAdult: false),
      entry(showId: 'cur', title: 'Bulan Ini', recordedMs: 5400000,
          isAdult: false),
    ]));
    String? shared;
    await tester.pumpWidget(app(onShare: (t) => shared = t));
    await settle(tester);
    // All-time has no previous-period card.
    expect(
      find.text('Compared with the same stretch of the previous period'),
      findsNothing,
    );
    await tester.tap(find.text('Month'));
    await settle(tester);
    expect(
      find.text('Compared with the same stretch of the previous period'),
      findsOneWidget,
    );
    expect(
      find.text(
        '+50.0% total credited time (recorded + estimated) so far, '
        'vs the same stretch of the previous period',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Same stretch of previous period, recorded time: 1 h 0 min'),
      findsOneWidget,
    );
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, isNot(contains('Busiest day')));
    expect(shared, contains('Episodes finished'));
    expect(shared, isNot(contains('default')));
  });

  testWidgets('no profile store + no override fails closed into Kids gate',
      (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => seedEntries([
      entry(showId: 'safe', title: 'Judul Aman',
          genres: const ['Action'], isAdult: false),
      entry(showId: 'adult', title: 'Judul Dewasa',
          genres: const ['Rahasia'], recordedMs: 7200000, isAdult: true),
      entry(showId: 'unknown', title: 'Judul Misterius',
          genres: const ['Misteri'], recordedMs: 7200000),
    ]));
    String? shared;
    await tester.pumpWidget(app(
      onShare: (t) => shared = t,
      legacy: const LegacySummary(watchTitles: 5, mangaTitles: 2),
      isKids: null,
    ));
    await settle(tester);
    expect(find.textContaining('Kids profile'), findsOneWidget);
    expect(find.text('Judul Aman'), findsOneWidget);
    expect(find.text('Judul Dewasa'), findsNothing);
    expect(find.text('Judul Misterius'), findsNothing);
    expect(find.textContaining('History on this device'), findsNothing);
    // Identity eksplisit dari caller: share agregat terbit tanpa
    // judul dewasa; gate layar Kids residual di atas utuh.
    final share = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(share.onPressed, isNotNull);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, isNotNull);
    expect(shared, isNot(contains('Judul Dewasa')));
  });

  test('delta label: locale decimal, sign kept for tiny deltas', () {
    expect(statsDeltaPercentLabel('en', 50), '+50.0');
    expect(statsDeltaPercentLabel('en', 0), '0.0');
    expect(statsDeltaPercentLabel('id', 12.34), '+12,3');
    expect(statsDeltaPercentLabel('id', -96.7), '-96,7');
    // Tiny but real movement never reads as a signless 0.0.
    expect(statsDeltaPercentLabel('id', 0.04), '+0,04');
    expect(statsDeltaPercentLabel('en', -0.04), '-0.04');
    expect(statsDeltaPercentLabel('en', 0.001), '<+0.01');
    expect(statsDeltaPercentLabel('en', -0.001), '<-0.01');
  });

  testWidgets('identity-not-loaded / incognito close sharing', (
    tester,
  ) async {
    await tester.runAsync(seed);
    for (final gate in [
      (identity: false, kids: null, incognito: null),
      (identity: null, kids: null, incognito: true),
    ]) {
      String? shared;
      await tester.pumpWidget(
        app(
          onShare: (t) => shared = t,
          identityLoadedOverride: gate.identity,
          isKids: gate.kids,
          incognito: gate.incognito,
        ),
      );
      await settle(tester);
      await tester.scrollUntilVisible(
        find.text('Share Wrapped'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Share Wrapped'));
      await settle(tester);
      expect(
        find.textContaining('Sharing is unavailable'),
        findsOneWidget,
        reason: '$gate',
      );
      final button = tester.widget<FilledButton>(
        find.byType(FilledButton),
      );
      expect(button.onPressed, isNull, reason: '$gate');
      await tester.tap(find.text('Share Wrapped'), warnIfMissed: false);
      await settle(tester);
      expect(shared, isNull, reason: '$gate');
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(tester);
    }
  });

  testWidgets('live incognito toggle closes share, persists nothing', (
    tester,
  ) async {
    await tester.runAsync(seed);
    final box = Hive.box<Map>(ActivityLedger.boxName);
    final keysBefore = box.keys.toSet();
    String? shared;
    await tester.pumpWidget(app(onShare: (t) => shared = t));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('Share Wrapped'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Share Wrapped'));
    await settle(tester);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    // Incognito on while the screen is open: gate closes live.
    IncognitoMode.notifier.value = true;
    addTearDown(() => IncognitoMode.notifier.value = false);
    await settle(tester);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('Share Wrapped'), warnIfMissed: false);
    await settle(tester);
    expect(shared, isNull);
    // No trace: the blocked attempt wrote nothing to the ledger box.
    expect(box.keys.toSet(), keysBefore);
    IncognitoMode.notifier.value = false;
    await settle(tester);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(shared, isNotNull);
    expect(shared, isNot(contains('Judul Hebat')));
  });

  testWidgets('share text is deterministic across rebuilds', (tester) async {
    await tester.runAsync(seed);
    final texts = <String>[];
    await tester.pumpWidget(app(onShare: texts.add));
    await settle(tester);
    for (var i = 0; i < 2; i++) {
      await tester.scrollUntilVisible(
        find.text('Share Wrapped'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Share Wrapped'));
      await settle(tester);
      await tester.tap(find.text('Share Wrapped'));
      await settle(tester);
    }
    expect(texts, hasLength(2));
    expect(texts[1], texts[0]);
  });

  // P0 RB4 isi ulang 26: the Wrapped share is busy + honest-error
  // guarded (no deadline: the sheet waits on the user). A hung or
  // throwing share must not stack sheets or fail silently.
  testWidgets('share hang disables button, second tap rejected', (
    tester,
  ) async {
    await tester.runAsync(seed);
    var calls = 0;
    final gate = Completer<void>();
    await tester.pumpWidget(
      app(
        shareOverride: (text) {
          calls++;
          return gate.future;
        },
      ),
    );
    await settle(tester);
    await tester.ensureVisible(find.text('Share Wrapped'));
    await settle(tester);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(calls, 1);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(calls, 1);
    gate.complete();
    await settle(tester);
    final after = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(after.onPressed, isNotNull);
  });

  testWidgets('share throw shows error snackbar, retry lands', (
    tester,
  ) async {
    await tester.runAsync(seed);
    var calls = 0;
    await tester.pumpWidget(
      app(
        shareOverride: (text) async {
          calls++;
          if (calls == 1) throw StateError('share failed');
        },
      ),
    );
    await settle(tester);
    await tester.ensureVisible(find.text('Share Wrapped'));
    await settle(tester);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(calls, 1);
    expect(find.text('Something went wrong'), findsOneWidget);
    await tester.tap(find.text('Share Wrapped'));
    await settle(tester);
    expect(calls, 2);
  });

}
