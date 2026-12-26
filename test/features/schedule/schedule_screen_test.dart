import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/ics_export.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// A cubit we can seed with a fixed state, so no services/sl needed.
class _StubCubit extends ScheduleCubit {
  _StubCubit(
    super.a,
    super.b,
    super.c,
    ScheduleState seed, {
    super.trackerHub,
  }) {
    emit(seed);
  }
  @override
  Future<void> load() async {}
}

class _FA implements AiringService {
  @override
  bool lastFailureOffline = false;
  @override
  bool lastFetchPartial = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FS implements ComingSoonService {
  @override
  bool lastFailureOffline = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FM implements MyListStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeTracker extends ChangeNotifier implements Tracker {
  _FakeTracker(this.displayName, this._items);

  @override
  final String displayName;
  final List<TrackerListItem> _items;
  int fetchCount = 0;

  @override
  bool get supportsReading => true;
  @override
  bool isConnected = true;
  @override
  Future<List<TrackerListItem>> fetchList() async {
    fetchCount++;
    return _items;
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  testWidgets('renders Anime timeline + Movies & TV segment', (tester) async {
    // Key the seed to today's local midnight so the selected day matches.
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final seed = ScheduleState(
      selectedDay: today,
      airingByDay: {
        today: [
          AiringEntry(
            malId: MalId(1),
            title: 'My Anime',
            coverUrl: null,
            episode: 7,
            airsAtLocal: today.add(const Duration(hours: 18, minutes: 30)),
            format: 'TV',
          ),
          AiringEntry(
            malId: MalId(2),
            title: 'Other Anime',
            coverUrl: null,
            episode: 3,
            airsAtLocal: today.add(const Duration(hours: 19)),
            format: 'TV',
          ),
        ],
        today.add(const Duration(days: 1)): [
          AiringEntry(
            malId: MalId(3),
            title: 'Tomorrow Anime',
            coverUrl: null,
            episode: 1,
            airsAtLocal: today.add(const Duration(days: 1, hours: 20)),
            format: 'TV',
          ),
        ],
        // Last day of the loaded range: its marker/day must be on the
        // strip on every weekday, not only when today is a Sunday.
        today.add(const Duration(days: 6)): [
          for (var i = 0; i < 3; i++)
            AiringEntry(
              malId: MalId(10 + i),
              title: 'Last Day Anime $i',
              coverUrl: null,
              episode: 1,
              airsAtLocal: today.add(Duration(days: 6, hours: 20 + i)),
              format: 'TV',
            ),
        ],
      },
      soonByDay: {
        today: [
          ComingSoonEntry(
            tmdbId: TmdbId(5),
            isTv: false,
            title: 'Big Movie',
            posterUrl: null,
            releaseDate: today,
          ),
        ],
      },
      loadingAiring: false,
      loadingSoon: false,
      connectedTrackerNames: const ['AniList', 'MyAnimeList'],
    );
    final aniList = _FakeTracker('AniList', [
      TrackerListItem(
        item: const MediaItem(
          id: EntityId('mal:1'),
          title: 'My Anime',
          url: WebUrl(''),
          type: ProviderType.anime,
          sourceId: SourceId(''),
          malId: MalId(1),
        ),
        status: WatchStatus.planning,
      ),
    ]);
    final mal = _FakeTracker('MyAnimeList', const []);
    late _StubCubit cubit;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider<ScheduleCubit>(
          create: (_) => cubit = _StubCubit(
            _FA(),
            _FS(),
            _FM(),
            seed,
            trackerHub: TrackerHub([aniList, mal]),
          ),
          child: const ScheduleBody(), // the phone view widget, cubit-driven
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My Anime'), findsOneWidget);
    expect(find.text('Other Anime'), findsOneWidget);
    // table_calendar week strip: real per-day counts as markers, and
    // tapping tomorrow selects that day through the cubit.
    expect(find.byType(TableCalendar<int>), findsOneWidget);
    expect(find.text('(2)'), findsOneWidget);
    expect(find.text('(1)'), findsOneWidget);
    expect(find.text('(3)'), findsOneWidget);
    // The +6 day is tappable straight from the strip, then back.
    final lastDay = today.add(const Duration(days: 6));
    await tester.tap(
      find.descendant(
        of: find.byType(TableCalendar<int>),
        matching: find.text('${lastDay.day}'),
      ),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.selectedDay, lastDay);
    expect(find.text('Last Day Anime 0'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(TableCalendar<int>),
        matching: find.text('${today.day}'),
      ),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.selectedDay, today);
    final tomorrow = today.add(const Duration(days: 1));
    if (tomorrow.weekday == DateTime.sunday) {
      // Sabtu: besok masuk halaman minggu berikutnya.
      await tester.fling(
        find.byType(TableCalendar<int>),
        const Offset(-400, 0),
        1000,
      );
      await tester.pumpAndSettle();
    }
    expect(find.text('(1)'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(TableCalendar<int>),
        matching: find.text('${tomorrow.day}'),
      ),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.selectedDay, tomorrow);
    if (tomorrow.weekday == DateTime.sunday) {
      // The Saturday week-page fling also swipes the tab view to
      // Movies & TV; switch back to Anime before reading the list.
      await tester.tap(find.text('Anime').first);
      await tester.pumpAndSettle();
    }
    expect(find.text('Tomorrow Anime'), findsOneWidget);
    expect(find.text('My Anime'), findsNothing);
    if (tomorrow.weekday == DateTime.sunday) {
      await tester.fling(
        find.byType(TableCalendar<int>),
        const Offset(400, 0),
        1000,
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(
      find.descendant(
        of: find.byType(TableCalendar<int>),
        matching: find.text('${today.day}'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My Anime'), findsOneWidget);
    expect(find.textContaining('Episode 7'), findsOneWidget);
    expect(aniList.fetchCount, 0);
    expect(
      find.byKey(const ValueKey('schedule-filter-source')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('schedule-filter-source')));
    await tester.pumpAndSettle();
    final filterRect = tester.getRect(
      find.byKey(const ValueKey('schedule-filter-source')),
    );
    final menuItemRect = tester.getRect(
      find.byKey(const ValueKey('schedule-filter-option-all')),
    );
    expect(menuItemRect.top, greaterThanOrEqualTo(filterRect.bottom));
    final allLabelRect = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('schedule-filter-option-all')),
        matching: find.text('All'),
      ),
    );
    final myListLabelRect = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('schedule-filter-option-my-list')),
        matching: find.text('My List'),
      ),
    );
    final aniListLabelRect = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('schedule-filter-option-AniList')),
        matching: find.text('AniList'),
      ),
    );
    expect(myListLabelRect.left, closeTo(allLabelRect.left, 0.1));
    expect(aniListLabelRect.left, closeTo(allLabelRect.left, 0.1));
    expect(
      tester.getSize(
        find.byKey(const ValueKey('schedule-filter-leading-my-list')),
      ),
      const Size(24, 24),
    );
    expect(find.text('All'), findsNWidgets(2));
    expect(find.text('My List'), findsOneWidget);
    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('MAL'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('schedule-filter-option-AniList')),
    );
    await tester.pumpAndSettle();
    expect(aniList.fetchCount, 1);
    expect(cubit.state.trackerFilterName, 'AniList');
    expect(find.text('My Anime'), findsOneWidget);
    expect(find.text('Other Anime'), findsNothing);
    // Switch to the Movies & TV segment.
    await tester.tap(find.text('Movies & TV'));
    await tester.pumpAndSettle();
    expect(find.text('Big Movie'), findsOneWidget);
  });
  test('week strip starts on today weekday for all seven weekdays', () {
    // 2026-12-14..20 is Monday..Sunday.
    const expected = [
      StartingDayOfWeek.monday,
      StartingDayOfWeek.tuesday,
      StartingDayOfWeek.wednesday,
      StartingDayOfWeek.thursday,
      StartingDayOfWeek.friday,
      StartingDayOfWeek.saturday,
      StartingDayOfWeek.sunday,
    ];
    for (var i = 0; i < 7; i++) {
      final day = DateTime(2026, 12, 14 + i);
      expect(day.weekday, i + 1);
      expect(scheduleWeekStart(day), expected[i]);
    }
  });
  group('ICS calendar export', () {
    ScheduleState seed() {
      final n = DateTime.now();
      final today = DateTime(n.year, n.month, n.day);
      return ScheduleState(
        selectedDay: today,
        airingAll: [
          AiringEntry(
            malId: MalId(1),
            title: 'Exportable Show',
            coverUrl: null,
            episode: 2,
            airsAtLocal: n.add(const Duration(hours: 3)),
            format: 'TV',
          ),
        ],
        followed: const FollowedShows(malIds: {MalId(1)}),
        loadingAiring: false,
        loadingSoon: false,
      );
    }

    Future<void> pumpExport(
      WidgetTester tester, {
      required IcsGateInputs gate,
      required void Function(String) onExport,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BlocProvider<ScheduleCubit>(
            create: (_) => _StubCubit(_FA(), _FS(), _FM(), seed()),
            child: ScheduleBody(onExportIcs: onExport, icsGate: () => gate),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('open gate exports the loaded schedule', (tester) async {
      String? exported;
      await pumpExport(
        tester,
        gate: (identityLoaded: true, incognito: false),
        onExport: (ics) => exported = ics,
      );
      await tester.tap(find.byKey(const ValueKey('schedule-export-ics')));
      await tester.pumpAndSettle();
      expect(exported, isNotNull);
      expect(exported, contains('BEGIN:VCALENDAR'));
      expect(exported, contains('Exportable Show'));
    });

    testWidgets('incognito gate exports nothing and says so', (tester) async {
      String? exported;
      await pumpExport(
        tester,
        gate: (identityLoaded: true, incognito: true),
        onExport: (ics) => exported = ics,
      );
      await tester.tap(find.byKey(const ValueKey('schedule-export-ics')));
      await tester.pumpAndSettle();
      expect(exported, isNull);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

}
