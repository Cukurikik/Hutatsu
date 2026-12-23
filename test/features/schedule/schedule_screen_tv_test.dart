import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/schedule/schedule_calendar.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';
import 'package:hutatsu/features/schedule/schedule_screen_tv.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _StubCubit extends ScheduleCubit {
  _StubCubit(super.a, super.b, super.c, ScheduleState seed) { emit(seed); }
  int loads = 0;
  int calendarRetries = 0;
  @override
  Future<void> load() async { loads++; }
  @override
  Future<void> retryCalendarWeek() async { calendarRetries++; }
}

Future<_StubCubit> _pumpTv(WidgetTester tester, ScheduleState seed,
    {bool openGate = false, bool settle = true}) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cubit = _StubCubit(_FA(), _FS(), _FMyList(), seed);
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: BlocProvider<ScheduleCubit>(
      create: (_) => cubit,
      child: ScheduleScreenTv(
        calendarGateOverride:
            openGate ? const ScheduleCalendarGate.open() : null,
      ),
    ),
  ));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }
  return cubit;
}
class _FA implements AiringService {
  @override
  bool lastFailureOffline = false;
  @override
  bool lastFetchPartial = false;
 @override noSuchMethod(Invocation i) => super.noSuchMethod(i); }
class _FS implements ComingSoonService {
  @override
  bool lastFailureOffline = false;
 @override noSuchMethod(Invocation i) => super.noSuchMethod(i); }
class _FMyList implements MyListStore { @override noSuchMethod(Invocation i) => super.noSuchMethod(i); }

void main() {
  testWidgets('TV schedule renders focusable airing cards', (tester) async {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final seed = ScheduleState(
      airingByDay: {
        today:
            [AiringEntry(malId: MalId(1), title: 'TV Anime', coverUrl: null, episode: 3,
                airsAtLocal: today.add(const Duration(hours: 18)), format: 'TV')],
      },
      loadingAiring: false, loadingSoon: false,
    );
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: BlocProvider<ScheduleCubit>(
        create: (_) => _StubCubit(_FA(), _FS(), _FMyList(), seed),
        child: const ScheduleScreenTv(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('TV Anime'), findsWidgets);
    expect(tester.widgetList<TvFocusable>(find.byType(TvFocusable)), isNotEmpty);
  });

  testWidgets('TV airing error is honest with autofocus Retry',
      (tester) async {
    final cubit = await _pumpTv(
      tester,
      const ScheduleState(
        loadingAiring: false, loadingSoon: false, errorAiring: true,
      ),
    );
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('Nothing airing on this day.'), findsNothing);
    final retry = find.byKey(const ValueKey('schedule-tv-retry'));
    expect(retry, findsOneWidget);
    expect(tester.widget<TvFocusable>(retry).autofocus, isTrue);
    await tester.tap(retry);
    await tester.pump();
    expect(cubit.loads, 1);
  });

  testWidgets('TV coming-soon error has Retry, no pull-to-refresh',
      (tester) async {
    await _pumpTv(
      tester,
      const ScheduleState(
        loadingAiring: false, loadingSoon: false, errorSoon: true,
      ),
    );
    await tester.tap(find.text('Movies & TV'));
    await tester.pumpAndSettle();
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-tv-retry')), findsOneWidget);
    expect(find.textContaining('pull to refresh'), findsNothing);
  });

  testWidgets('TV Calendar tab is reachable; failed week retries the week',
      (tester) async {
    final cubit = await _pumpTv(
      tester,
      const ScheduleState(
        loadingAiring: false,
        loadingSoon: false,
        viewMode: ScheduleViewMode.calendar,
        calendarError: true,
      ),
      openGate: true,
    );
    // The Kalender tab exists on TV (it was unreachable: only 3 labels
    // for 4 tab nodes) and arrival matches the calendar view mode.
    expect(find.text('Calendar'), findsWidgets);
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('No followed episodes this week'), findsNothing);
    final retry = find.byKey(const ValueKey('schedule-tv-retry'));
    expect(retry, findsOneWidget);
    expect(tester.widget<TvFocusable>(retry).autofocus, isTrue);
    await tester.tap(retry);
    await tester.pump();
    expect(cubit.calendarRetries, 1);
    expect(cubit.loads, 0);
  });

  testWidgets('TV calendar week still loading is not an empty week',
      (tester) async {
    await _pumpTv(
      tester,
      const ScheduleState(
        loadingAiring: false,
        loadingSoon: false,
        viewMode: ScheduleViewMode.calendar,
        calendarLoading: true,
      ),
      openGate: true,
      settle: false,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('No followed episodes this week'), findsNothing);
    expect(find.byKey(const ValueKey('schedule-tv-retry')), findsNothing);
  });

  testWidgets('TV coming-soon loaded empty is not an error',
      (tester) async {
    await _pumpTv(
      tester,
      const ScheduleState(loadingAiring: false, loadingSoon: false),
    );
    await tester.tap(find.text('Movies & TV'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing releasing on this day.'), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-tv-retry')), findsNothing);
  });
}
