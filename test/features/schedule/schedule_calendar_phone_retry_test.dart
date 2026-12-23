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

/// P0 RB4 isi ulang 11 (sisa jujur isi ulang 10): a failed calendar
/// week on phone claimed "No followed episodes this week" with no
/// Retry. It must say failed and Retry must refetch the week.
class _FakeAiring implements AiringService {
  @override
  bool lastFailureOffline = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<List<AiringEntry>> weekAiring({DateTime? now}) async => const [];
  @override
  Future<List<AiringEntry>> airingForWeek(DateTime weekStart) async => const [];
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
  _StubCubit(super.a, super.b, super.c, {required ScheduleState seed}) {
    emit(seed);
  }
  int loadCalls = 0;
  int retryWeekCalls = 0;
  @override
  Future<void> load() async => loadCalls++;
  @override
  Future<void> retryCalendarWeek() async => retryWeekCalls++;
}

void main() {
  ScheduleState seed({bool error = true, bool loadedEmpty = false}) {
    final monday = scheduleWeekStart(DateTime(2026, 12, 21));
    return ScheduleState(
      selectedDay: scheduleDayOf(DateTime(2026, 12, 21)),
      viewMode: ScheduleViewMode.calendar,
      calendarWeekStart: monday,
      loadingAiring: false,
      loadingSoon: false,
      followed: FollowedShows(malIds: {MalId(1)}),
      calendarError: error,
      calendarByWeek: loadedEmpty ? {monday: const []} : const {},
    );
  }

  Future<_StubCubit> pump(WidgetTester tester, ScheduleState state) async {
    final cubit = _StubCubit(
      _FakeAiring(),
      _FakeSoon(),
      _FakeMyList(),
      seed: state,
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider<ScheduleCubit>.value(
          value: cubit,
          child: const ScheduleBody(
            calendarGateOverride: ScheduleCalendarGate.open(),
          ),
        ),
      ),
    );
    await tester.pump();
    return cubit;
  }

  testWidgets('failed week is honest and Retry refetches the week', (
    tester,
  ) async {
    final cubit = await pump(tester, seed());
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('No followed episodes this week'), findsNothing);
    expect(
      find.byKey(const ValueKey('schedule-calendar-retry')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('schedule-calendar-retry')));
    await tester.pump();
    expect(cubit.retryWeekCalls, 1);
    expect(cubit.loadCalls, 0);
  });

  testWidgets('loaded empty week has no failure and no Retry', (tester) async {
    await pump(tester, seed(error: false, loadedEmpty: true));
    expect(find.text('Failed to load'), findsNothing);
    expect(find.byKey(const ValueKey('schedule-calendar-retry')), findsNothing);
    expect(
      find.byKey(const ValueKey('schedule-calendar-days')),
      findsOneWidget,
    );
  });
}
