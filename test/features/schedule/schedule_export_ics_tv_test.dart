import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';
import 'package:hutatsu/features/schedule/schedule_screen_tv.dart';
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
  ScheduleState seed({bool followed = true}) {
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
      followed: followed
          ? const FollowedShows(malIds: {MalId(1)})
          : const FollowedShows(),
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
    bool followed = true,
  }) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider<ScheduleCubit>(
          create: (_) => _StubCubit(_FA(), _FS(), _FM(), seed(followed: followed)),
          child: ScheduleScreenTv(
            onExportIcs: onExport,
            identityLoadedOverride: identityLoaded,
            isKidsOverride: isKids,
            incognitoOverride: incognito,
            allowAdultOverride: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String? focusedLabel() =>
      FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets('TV export pill shares only followed episodes as .ics',
      (tester) async {
    String? exported;
    await pump(tester, onExport: (ics) => exported = ics);
    expect(find.byKey(const ValueKey('schedule-export-ics-tv')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('schedule-export-ics-tv')));
    await tester.pumpAndSettle();
    expect(exported, isNotNull);
    expect(exported, contains('SUMMARY:Followed Show — Episode 7'));
    expect(exported, isNot(contains('Unfollowed Show')));
    expect(exported, contains('BEGIN:VCALENDAR'));
  });

  testWidgets('TV Kids, incognito, and unloaded identity block export',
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
      await tester.tap(find.byKey(const ValueKey('schedule-export-ics-tv')));
      // The TV snackbar lasts 2s and queues behind the previous one's
      // exit animation; step frames until it lands, then assert before
      // it expires.
      final blockedText = find.text(
        'Calendar export is unavailable right now to protect this '
        "profile's privacy.",
      );
      for (var i = 0; i < 15 && blockedText.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(exported, isNull, reason: gate);
      expect(blockedText, findsOneWidget, reason: gate);
      // Reset the tree so the next gate starts from fresh state with
      // no snackbar still queued behind an exit animation.
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('nothing followed exports nothing and says so', (tester) async {
    String? exported;
    await pump(tester, onExport: (ics) => exported = ics, followed: false);
    await tester.tap(find.byKey(const ValueKey('schedule-export-ics-tv')));
    final emptyText = find.text('No followed episodes to export yet.');
    for (var i = 0; i < 15 && emptyText.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(exported, isNull);
    expect(emptyText, findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('export pill hides on the Movies & TV tab', (tester) async {
    await pump(tester, onExport: (_) {});
    expect(find.byKey(const ValueKey('schedule-export-ics-tv')),
        findsOneWidget);
    await tester.tap(find.text('Movies & TV'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('schedule-export-ics-tv')), findsNothing);
  });

  testWidgets('D-pad reaches the export pill and OK exports',
      (tester) async {
    String? exported;
    await pump(tester, onExport: (ics) => exported = ics);
    // Arrival focus is the first card, not the export pill.
    expect(focusedLabel(), isNot('tv-schedule-export'));
    // Up to the day pills, Up to the tabs, Left to the export pill.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focusedLabel(), 'tv-schedule-day-0');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focusedLabel(), 'tv-schedule-tab-0');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(focusedLabel(), 'tv-schedule-export');
    // Down bridges back to the picked day pill.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focusedLabel(), 'tv-schedule-day-0');
    // Back up and left, then OK exports.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(focusedLabel(), 'tv-schedule-export');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(exported, isNotNull);
    expect(exported, contains('SUMMARY:Followed Show — Episode 7'));
  });
}
