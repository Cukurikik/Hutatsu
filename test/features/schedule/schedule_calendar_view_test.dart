// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/features/schedule/schedule_calendar.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart'
    hide scheduleWeekStart;
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

AiringEntry _entry(int mal, String title, DateTime airs, {int episode = 1}) =>
    AiringEntry(
      malId: MalId(mal),
      title: title,
      coverUrl: null,
      episode: episode,
      airsAtLocal: airs,
      format: 'TV',
    );

class _FakeAiring implements AiringService {
  @override
  bool lastFailureOffline = false;
  @override
  bool lastFetchPartial = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<List<AiringEntry>> weekAiring({DateTime? now}) async => const [];
  @override
  Future<List<AiringEntry>> airingForWeek(DateTime weekStart) async =>
      const [];
}

class _FakeSoon implements ComingSoonService {
  @override
  bool lastFailureOffline = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<List<ComingSoonEntry>> upcoming() async => const [];
}

class _FakeMyList implements MyListStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  List<MediaItem> all() => const [];
}

class _StubCubit extends ScheduleCubit {
  // ignore: use_super_parameters
  _StubCubit(
    AiringService a,
    ComingSoonService b,
    MyListStore c, {
    required ScheduleState seed,
  }) : super(a, b, c) {
    emit(seed);
  }
  @override
  Future<void> load() async {}
}

void main() {
  group('calendar view widget', () {
    ScheduleState seed() {
      final monday = scheduleWeekStart(DateTime.now());
      return ScheduleState(
        selectedDay: scheduleDayOf(DateTime.now()),
        viewMode: ScheduleViewMode.calendar,
        calendarWeekStart: monday,
        loadingAiring: false,
        loadingSoon: false,
        followed: FollowedShows(malIds: {MalId(1)}),
        calendarByWeek: {
          monday: [
            _entry(1, 'Followed Show', monday.add(const Duration(hours: 21))),
            _entry(9, 'Stranger Show', monday.add(const Duration(hours: 22))),
          ],
        },
      );
    }

    Future<void> pump(
      WidgetTester tester,
      ScheduleCalendarGate gate,
    ) async {
      final cubit = _StubCubit(
        _FakeAiring(),
        _FakeSoon(),
        _FakeMyList(),
        seed: seed(),
      );
      addTearDown(cubit.close);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BlocProvider<ScheduleCubit>.value(
            value: cubit,
            child: ScheduleBody(calendarGateOverride: gate),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('open gate shows followed only, toggle present', (
      tester,
    ) async {
      await pump(tester, const ScheduleCalendarGate.open());
      expect(find.byKey(const ValueKey('schedule-view-list')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('schedule-view-calendar')),
        findsOneWidget,
      );
      expect(find.text('Followed Show'), findsOneWidget);
      expect(find.text('Stranger Show'), findsNothing);
      expect(
        find.byKey(const ValueKey('schedule-calendar-next-week')),
        findsOneWidget,
      );
    });

    testWidgets('closed gate hides every followed title', (tester) async {
      await pump(
        tester,
        const ScheduleCalendarGate(identityLoaded: true, incognito: true),
      );
      expect(find.text('Followed Show'), findsNothing);
      expect(find.text('Stranger Show'), findsNothing);
      expect(
        find.byKey(const ValueKey('schedule-calendar-hidden')),
        findsOneWidget,
      );
    });

    testWidgets('toggle switches back to the day list', (tester) async {
      await pump(tester, const ScheduleCalendarGate.open());
      await tester.tap(find.byKey(const ValueKey('schedule-view-list')));
      await tester.pump();
      expect(find.text('Followed Show'), findsNothing);
      expect(
        find.byKey(const ValueKey('schedule-calendar-days')),
        findsNothing,
      );
    });
  });
}
