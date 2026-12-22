import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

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

void main() {
  ScheduleState seed() {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final followedEntry = AiringEntry(
      malId: MalId(1),
      title: 'Followed Show',
      coverUrl: null,
      episode: 7,
      airsAtLocal: today.add(const Duration(hours: 18, minutes: 30)),
      format: 'TV',
    );
    final otherEntry = AiringEntry(
      malId: MalId(2),
      title: 'Unfollowed Show',
      coverUrl: null,
      episode: 3,
      airsAtLocal: today.add(const Duration(hours: 19)),
      format: 'TV',
    );
    return ScheduleState(
      selectedDay: today,
      airingAll: [followedEntry, otherEntry],
      airingByDay: {
        today: [followedEntry, otherEntry],
      },
      followed: const FollowedShows(malIds: {MalId(1)}),
      loadingAiring: false,
      loadingSoon: false,
    );
  }

  Future<void> pump(
    WidgetTester tester, {
    required void Function(String) onExport,
    bool identityLoaded = true,
    bool isKids = false,
    bool incognito = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider<ScheduleCubit>(
          create: (_) => _StubCubit(_FA(), _FS(), _FM(), seed()),
          child: ScheduleBody(
            onExportIcs: onExport,
            icsGate: () => (
              identityLoaded: identityLoaded,
              isKids: isKids,
              incognito: incognito,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('export shares only followed episodes as .ics', (tester) async {
    String? exported;
    await pump(tester, onExport: (ics) => exported = ics);
    await tester.tap(find.byKey(const ValueKey('schedule-export-ics')));
    await tester.pumpAndSettle();
    expect(exported, isNotNull);
    expect(exported, contains('SUMMARY:Followed Show — Episode 7'));
    expect(exported, isNot(contains('Unfollowed Show')));
    expect(exported, contains('BEGIN:VCALENDAR'));
  });

  testWidgets('Kids, incognito, and unloaded identity block export',
      (tester) async {
    for (final gate in ['kids', 'incognito', 'identity']) {
      String? exported;
      await pump(
        tester,
        onExport: (ics) => exported = ics,
        identityLoaded: gate != 'identity',
        isKids: gate == 'kids',
        incognito: gate == 'incognito',
      );
      await tester.tap(find.byKey(const ValueKey('schedule-export-ics')));
      await tester.pumpAndSettle();
      expect(exported, isNull, reason: gate);
      expect(
        find.text(
          'Calendar export is unavailable right now to protect this '
          "profile's privacy.",
        ),
        findsOneWidget,
        reason: gate,
      );
      // Let the snackbar expire before the next gate.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }
  });
}
