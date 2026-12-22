import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/release_schedule.dart';
import 'package:hutatsu/core/schedule/release_subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_release_schedule.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

MediaDetail detail({
  DateTime? airingAt,
  int? nextEpisode,
  String? source,
  MediaStatus status = MediaStatus.ongoing,
  bool isAdult = false,
}) => MediaDetail(
  id: EntityId('1'),
  title: 'Show',
  url: WebUrl('zm://anime/1'),
  status: status,
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
  airingAt: airingAt,
  nextEpisode: nextEpisode,
  scheduleSource: source,
  scheduleFetchedAt: DateTime.utc(2027, 1, 7, 12),
  isAdult: isAdult,
);

ReleaseGate gate({
  bool signedIn = true,
  bool profileLoaded = true,
  bool incognito = false,
  bool isAdult = false,
}) => ReleaseGate(
  signedIn: signedIn,
  profileLoaded: profileLoaded,
  incognito: incognito,
  isAdult: isAdult,
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('release_widget');
    Hive.init(dir.path);
    await ReleaseSubscriptionStore.init();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pump(
    WidgetTester tester,
    MediaDetail d,
    ReleaseGate g, {
    bool tv = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DetailReleaseScheduleSection(
            detail: d,
            itemTitle: 'Show',
            sourceId: SourceId('zm'),
            url: WebUrl('zm://anime/1'),
            isAdult: d.isAdult,
            tv: tv,
            gateOverride: g,
            identityOverride: (owner: 'acct', profileId: 'p1'),
            storeOverride: ReleaseSubscriptionStore(),
            nowOverride: () => DateTime.utc(2027, 1, 7, 15),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('known schedule: episode, zone-labelled time, countdown, '
      'provenance, toggle subscribes per profile', (tester) async {
    await pump(
      tester,
      detail(
        airingAt: DateTime.utc(2027, 1, 8, 15),
        nextEpisode: 5,
        source: 'AniList',
      ),
      gate(),
    );
    expect(find.text('Release schedule'), findsOneWidget);
    expect(find.textContaining('Episode 5'), findsOneWidget);
    expect(find.textContaining('UTC'), findsWidgets);
    expect(find.textContaining('in 1d 0h 0m'), findsOneWidget);
    expect(find.text('Source: AniList'), findsOneWidget);
    expect(find.text('Notify me at release'), findsOneWidget);

    // Hive writes are real IO: they only complete outside fake async.
    await tester.runAsync(() async {
      await tester.tap(find.text('Notify me at release'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    final store = ReleaseSubscriptionStore();
    expect(store.contains('acct', 'p1', 'zm', 'zm://anime/1'), isTrue);
    expect(store.contains('acct', 'p2', 'zm', 'zm://anime/1'), isFalse);

    await tester.runAsync(() async {
      await tester.tap(find.text('Notify me at release'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(store.contains('acct', 'p1', 'zm', 'zm://anime/1'), isFalse);
  });

  testWidgets('ongoing without provenance is honestly unknown, no toggle',
      (tester) async {
    await pump(tester, detail(nextEpisode: 5), gate());
    expect(
      find.text('No confirmed release schedule from the source yet.'),
      findsOneWidget,
    );
    expect(find.text('Notify me at release'), findsNothing);
  });

  testWidgets('completed without schedule hides the section', (tester) async {
    await pump(tester, detail(status: MediaStatus.completed), gate());
    expect(find.text('Release schedule'), findsNothing);
  });

  testWidgets('past schedule reads released, never a negative countdown',
      (tester) async {
    await pump(
      tester,
      detail(
        airingAt: DateTime.utc(2027, 1, 6, 15),
        nextEpisode: 5,
        source: 'AniList',
      ),
      gate(),
    );
    expect(find.textContaining('Already released'), findsOneWidget);
    expect(find.textContaining('in -'), findsNothing);
  });

  testWidgets('adult schedule behind identity gate only; guest told '
      'sign in first, incognito/unloaded told nothing', (tester) async {
    final d = detail(
      airingAt: DateTime.utc(2027, 1, 8, 15),
      nextEpisode: 5,
      source: 'AniList',
      isAdult: true,
    );
    // Signed-in loaded profile: adult schedule + toggle, no toggle leg.
    await pump(tester, d, gate(isAdult: true));
    expect(find.text('Release schedule'), findsOneWidget);
    expect(find.text('Notify me at release'), findsOneWidget);
    // Guest: adult schedule hidden entirely.
    await pump(tester, d, gate(isAdult: true, signedIn: false));
    expect(find.text('Release schedule'), findsNothing);

    final plain = detail(
      airingAt: DateTime.utc(2027, 1, 8, 15),
      nextEpisode: 5,
      source: 'AniList',
    );
    await pump(tester, plain, gate(signedIn: false));
    expect(find.text('Notify me at release'), findsNothing);
    expect(find.text('Sign in first'), findsOneWidget);

    await pump(tester, plain, gate(incognito: true));
    expect(find.text('Notify me at release'), findsNothing);
    expect(find.text('Sign in first'), findsNothing);

    await pump(tester, plain, gate(profileLoaded: false));
    expect(find.text('Notify me at release'), findsNothing);
    expect(find.text('Sign in first'), findsNothing);

    // Guest under incognito: incognito is never announced.
    await pump(tester, plain, gate(signedIn: false, incognito: true));
    expect(find.text('Sign in first'), findsNothing);
  });

  testWidgets('TV shows schedule without a notification toggle',
      (tester) async {
    await pump(
      tester,
      detail(
        airingAt: DateTime.utc(2027, 1, 8, 15),
        nextEpisode: 5,
        source: 'AniList',
      ),
      gate(),
      tv: true,
    );
    expect(find.text('Release schedule'), findsOneWidget);
    expect(find.text('Notify me at release'), findsNothing);
  });
}
