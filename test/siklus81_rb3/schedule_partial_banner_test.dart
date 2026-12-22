import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart';
import 'package:hutatsu/features/schedule/schedule_screen_tv.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus81 RB3 luna: probe AniList nyata 22 Des 2026
// +-23:33 JST page1 50 hasNextPage=true, page2 38
// hasNextPage=false, english!=romaji 33+19 entri,
// idMal null 6 total. State partialAiring (siklus80)
// harus terlihat pengguna: banner phone + TV saat
// partial, tidak ada banner saat lengkap.
class _StubCubit extends ScheduleCubit {
  _StubCubit(super.a, super.b, super.c, ScheduleState seed) {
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

ScheduleState _seed({required bool partial}) {
  final n = DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  return ScheduleState(
    selectedDay: today,
    airingByDay: {
      today: [
        AiringEntry(
          malId: MalId(1),
          title: 'Partial Anime',
          coverUrl: null,
          episode: 1,
          airsAtLocal: today.add(const Duration(hours: 18)),
          format: 'TV',
        ),
      ],
    },
    loadingAiring: false,
    loadingSoon: false,
    partialAiring: partial,
  );
}

Widget _app(ScheduleState seed, Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: BlocProvider<ScheduleCubit>(
        create: (_) => _StubCubit(_FA(), _FS(), _FM(), seed),
        child: child,
      ),
    );

void main() {
  testWidgets('phone banner shows when airing is partial', (tester) async {
    await tester.pumpWidget(_app(_seed(partial: true), const ScheduleBody()));
    await tester.pumpAndSettle();
    expect(find.text('Partial Anime'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('schedule-partial-airing')),
      findsOneWidget,
    );
    expect(
      find.text(
        'Some airings could not be loaded — this list may be incomplete.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('phone banner absent when airing is complete',
      (tester) async {
    await tester.pumpWidget(_app(_seed(partial: false), const ScheduleBody()));
    await tester.pumpAndSettle();
    expect(find.text('Partial Anime'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('schedule-partial-airing')),
      findsNothing,
    );
  });

  testWidgets('TV banner shows when airing is partial', (tester) async {
    await tester.pumpWidget(
      _app(_seed(partial: true), const ScheduleScreenTv()),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('schedule-partial-airing-tv')),
      findsOneWidget,
    );
    expect(
      find.text(
        'Some airings could not be loaded — this list may be incomplete.',
      ),
      findsOneWidget,
    );
  });
}
