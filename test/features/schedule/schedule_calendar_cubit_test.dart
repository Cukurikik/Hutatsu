import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/features/schedule/schedule_calendar.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';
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
  _FakeAiring(this.byWeek);
  final Map<DateTime, List<AiringEntry>> byWeek;
  final List<DateTime> weekCalls = [];
  @override
  bool lastFailureOffline = false;
  @override
  bool lastFetchPartial = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<List<AiringEntry>> weekAiring({DateTime? now}) async => const [];
  @override
  Future<List<AiringEntry>> airingForWeek(DateTime weekStart) async {
    weekCalls.add(weekStart);
    return byWeek[weekStart] ?? const [];
  }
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
  _FakeMyList(this._items);
  final List<MediaItem> _items;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  List<MediaItem> all() => _items;
}

void main() {
  group('cubit calendar', () {
    test('entering calendar loads week once; shifting caches', () async {
      final current = scheduleWeekStart(DateTime.now());
      final next = scheduleShiftWeek(current, 1);
      final airing = _FakeAiring({
        current: [_entry(1, 'Now Show', current.add(const Duration(hours: 20)))],
        next: [_entry(1, 'Next Show', next.add(const Duration(hours: 20)))],
      });
      final cubit = ScheduleCubit(
        airing,
        _FakeSoon(),
        _FakeMyList(const []),
        retryDelays: const [],
      );
      addTearDown(cubit.close);

      cubit.setViewMode(ScheduleViewMode.calendar);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.viewMode, ScheduleViewMode.calendar);
      expect(cubit.state.calendarWeekStart, current);
      expect(cubit.state.calendarByWeek[current], hasLength(1));
      expect(airing.weekCalls, [current]);

      cubit.shiftCalendarWeek(1);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.calendarWeekStart, next);
      expect(cubit.state.calendarByWeek[next], hasLength(1));

      // Back and forth reuses the cache, no refetch.
      cubit.shiftCalendarWeek(-1);
      cubit.shiftCalendarWeek(1);
      await Future<void>.delayed(Duration.zero);
      expect(airing.weekCalls, [current, next]);

      cubit.goToCurrentCalendarWeek();
      expect(cubit.state.calendarWeekStart, current);
    });

    test('failed week is not cached and can be retried', () async {
      final current = scheduleWeekStart(DateTime.now());
      final airing = _FakeAiring(const {});
      final cubit = ScheduleCubit(
        airing,
        _FakeSoon(),
        _FakeMyList(const []),
        retryDelays: const [],
      );
      addTearDown(cubit.close);
      cubit.setViewMode(ScheduleViewMode.calendar);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.calendarByWeek.containsKey(current), isFalse);
      expect(cubit.state.calendarLoading, isFalse);
      expect(cubit.state.calendarError, isTrue);
      // The calendar Retry refetches the shown week itself.
      await cubit.retryCalendarWeek();
      expect(cubit.state.calendarError, isTrue);
      expect(airing.weekCalls.where((w) => w == current).length, 2);
      cubit.shiftCalendarWeek(1);
      await Future<void>.delayed(Duration.zero);
      cubit.shiftCalendarWeek(-1);
      await Future<void>.delayed(Duration.zero);
      // Current week was fetched again after the failure.
      expect(airing.weekCalls.where((w) => w == current).length, 3);
    });
  });
}
