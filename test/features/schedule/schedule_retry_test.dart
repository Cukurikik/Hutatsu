import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/features/schedule/schedule_calendar.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart';

class _ThrowAiring implements AiringService {
  @override
  bool lastFailureOffline = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<List<AiringEntry>> weekAiring({DateTime? now}) async =>
      throw StateError('airing down');
  @override
  Future<List<AiringEntry>> airingForWeek(DateTime weekStart) =>
      Completer<List<AiringEntry>>().future;
}

class _ThrowSoon implements ComingSoonService {
  @override
  bool lastFailureOffline = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<List<ComingSoonEntry>> upcoming() async =>
      throw StateError('soon down');
}

class _EmptyMyList implements MyListStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  List<MediaItem> all() => const [];
}

class _FlakyTracker extends ChangeNotifier implements Tracker {
  int calls = 0;
  @override
  String get displayName => 'AniList';
  @override
  bool get supportsReading => true;
  @override
  bool isConnected = true;
  @override
  Future<List<TrackerListItem>> fetchList() async {
    calls++;
    if (calls == 1) throw StateError('tracker down');
    return const [];
  }
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

ScheduleCubit _cubit({TrackerHub? hub}) => ScheduleCubit(
      _ThrowAiring(),
      _ThrowSoon(),
      _EmptyMyList(),
      retryDelays: const [],
      trackerHub: hub,
      loadTimeout: const Duration(milliseconds: 100),
    );

void main() {
  test('airing/soon throw lands on error, not loading forever', () async {
    final cubit = _cubit();
    await cubit.load();
    expect(cubit.state.loadingAiring, isFalse);
    expect(cubit.state.errorAiring, isTrue);
    expect(cubit.state.loadingSoon, isFalse);
    expect(cubit.state.errorSoon, isTrue);
    await cubit.close();
  });

  test('hung calendar week times out and stops loading', () async {
    final cubit = _cubit();
    cubit.setViewMode(ScheduleViewMode.calendar);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(cubit.state.calendarLoading, isFalse);
    expect(cubit.state.calendarByWeek, isEmpty);
    await cubit.close();
  });

  test('tracker failure is not cached; picking it again retries', () async {
    final tracker = _FlakyTracker();
    final cubit = _cubit(hub: TrackerHub([tracker]));
    await cubit.selectTrackerFilter('AniList');
    expect(tracker.calls, 1);
    expect(cubit.state.loadingTrackerName, isNull);
    expect(cubit.state.trackerFollowedByName.containsKey('AniList'), isFalse);
    cubit.selectAllAirings();
    await cubit.selectTrackerFilter('AniList');
    expect(tracker.calls, 2);
    expect(cubit.state.trackerFollowedByName.containsKey('AniList'), isTrue);
    await cubit.close();
  });

  testWidgets('error empty state offers Retry that refreshes',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final cubit = _cubit();
    await cubit.load();
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider<ScheduleCubit>.value(
        value: cubit,
        child: const ScheduleBody(),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('schedule-retry')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('schedule-retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('schedule-retry')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
