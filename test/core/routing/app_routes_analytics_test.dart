// Ronde 13: RouteSettings.name stamping for Analytics screen_view.
//
// Locks three things:
// 1. Table factories pushed as objects (profile picker, TV screensaver,
//    settings leaf, settings) carry their static name, and the cover
//    overlay plus the player route behave as documented.
// 2. The real FirebaseAnalyticsObserver logs a screen_view with the static
//    name on real navigation - and logs nothing for unnamed or transient
//    routes (the cover overlay, dialogs).
// 3. No route name ever contains dynamic data: names are the static table
//    constants even when the arguments carry user-visible strings.

import 'dart:io';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/person.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/share/local_video_link.dart';
import 'package:hutatsu/features/player/local_video_route.dart';
import 'package:hutatsu/features/player/episode_player_route.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Records logScreenView calls; every other FirebaseAnalytics member falls
// through to noSuchMethod (the observer only ever calls logScreenView).
class _FakeFirebaseAnalytics implements FirebaseAnalytics {
  final screenViews = <String>[];

  @override
  Future<void> logScreenView({
    String? screenClass,
    String? screenName,
    Map<String, Object>? parameters,
    AnalyticsCallOptions? callOptions,
  }) async {
    if (screenName != null) screenViews.add(screenName);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaItem _item(EntityId id, String title) => MediaItem(
  id: EntityId(id),
  title: title,
  url: WebUrl('https://example.test/$id'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
);

void main() {
  // Boot wiring normally registers this in core/di (audit R19 split
  // core/share from features/player); without it the localVideo case
  // below throws instead of resolving to its stamped static name.
  setUpAll(() {
    LocalVideoLink.routeBuilder = localVideoRoute;
  });
  tearDownAll(() {
    LocalVideoLink.routeBuilder = null;
  });

  group('table factories pushed as objects carry their static name', () {
    test('profile picker / screensaver / settings leaf / settings', () {
      final picker = AppRoutes.profilePickerRoute(
        reduceMotion: false,
        builder: (_) => const SizedBox(),
      );
      expect(picker.settings.name, AppRoutes.profilePicker);
      final saver = AppRoutes.tvScreensaverRoute(
        pageBuilder: (_, _, _) => const SizedBox(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      );
      expect(saver.settings.name, AppRoutes.tvScreensaver);
      final leaf = AppRoutes.settingsLeafRoute(
        builder: (_) => const SizedBox(),
      );
      expect(leaf.settings.name, AppRoutes.settingsLeaf);
      final settings = AppRoutes.settingsRoute();
      expect(settings.settings.name, AppRoutes.settings);
      // The table case passes explicit settings: same name, plus arguments.
      final viaTable = AppRoutes.onGenerateRoute(
        RouteSettings(
          name: AppRoutes.settingsLeaf,
          arguments: SettingsLeafRouteArgs(builder: (_) => const SizedBox()),
        ),
      );
      expect(viaTable, isNotNull);
      expect(viaTable!.settings.name, AppRoutes.settingsLeaf);
    });

    test('cover stays unnamed: a blank overlay, not a screen', () {
      expect(AppRoutes.coverRoute().settings.name, isNull);
      final viaTable = AppRoutes.onGenerateRoute(
        const RouteSettings(name: AppRoutes.cover),
      );
      expect(viaTable, isNotNull);
      expect(viaTable!.settings.name, isNull);
    });

    test('player route keeps its name, including the dock restore path', () {
      // Plumbing: the constructor forwards settings, and the restore in
      // detachForDock passes settings: settings (the same object).
      final route = EpisodePlayerRoute(
        builder: (_) => const SizedBox(),
        settings: const RouteSettings(name: AppRoutes.player),
      );
      expect(route.settings.name, AppRoutes.player);
      final viaTable = AppRoutes.onGenerateRoute(
        RouteSettings(
          name: AppRoutes.player,
          arguments: PlayerRouteArgs(builder: (_) => const SizedBox()),
        ),
      );
      expect(viaTable, isA<EpisodePlayerRoute>());
      expect(viaTable!.settings.name, AppRoutes.player);
    });
  });

  group('FirebaseAnalyticsObserver logs screen_view on real navigation', () {
    testWidgets('push / pop through named table routes', (tester) async {
      final fake = _FakeFirebaseAnalytics();
      final observer = FirebaseAnalyticsObserver(analytics: fake);
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          onGenerateRoute: AppRoutes.onGenerateRoute,
          onUnknownRoute: AppRoutes.onUnknownRoute,
          navigatorObservers: [observer],
          home: const Scaffold(body: Text('home')),
        ),
      );
      // The home route (framework name /) may have logged already; only the
      // navigations below are asserted.
      fake.screenViews.clear();
      final nav = navKey.currentState!;
      nav.pushNamed<void>(
        AppRoutes.reader,
        arguments: PageBuilderRouteArgs(
          builder: (_) => const Text('reader-page'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('reader-page'), findsOneWidget);
      expect(fake.screenViews, ['/reader']);
      nav.pushNamed<void>(
        AppRoutes.titleSearch,
        arguments: PageBuilderRouteArgs(
          builder: (_) => const Text('title-search-page'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('title-search-page'), findsOneWidget);
      expect(fake.screenViews, ['/reader', '/title-search']);
      // Popping re-logs the revealed screen.
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('reader-page'), findsOneWidget);
      expect(fake.screenViews, ['/reader', '/title-search', '/reader']);
      // The unnamed cover push logs nothing...
      nav.pushNamed<void>(AppRoutes.cover);
      await tester.pumpAndSettle();
      expect(fake.screenViews, ['/reader', '/title-search', '/reader']);
      // ...and popping it re-logs the screen underneath.
      nav.pop();
      await tester.pumpAndSettle();
      expect(
        fake.screenViews,
        ['/reader', '/title-search', '/reader', '/reader'],
      );
      // A dialog overlay is not a PageRoute, so the observer ignores it.
      nav.push<void>(
        DialogRoute<void>(
          context: nav.context,
          barrierDismissible: false,
          builder: (_) => const Text('loading-dialog'),
        ),
      );
      await tester.pump();
      expect(find.text('loading-dialog'), findsOneWidget);
      expect(
        fake.screenViews,
        ['/reader', '/title-search', '/reader', '/reader'],
      );
    });
  });

  group('no route name ever contains dynamic data', () {
    test('names stay static with poisoned arguments', () {
      final cases = <(String, Object?)>[
        (
          AppRoutes.detail,
          DetailRouteArgs(item: _item(EntityId('SECRET-ID-1'), 'SECRET-TITLE-987')),
        ),
        (
          AppRoutes.search,
          const SearchRouteArgs(
            initialQuery: 'SECRET-QUERY-123',
            fixedSourceId: 'SECRET-SOURCE',
          ),
        ),
        (
          AppRoutes.seeAll,
          SeeAllRouteArgs(
            title: 'SECRET-TITLE',
            items: const [],
            onTap: (_) {},
          ),
        ),
        (
          AppRoutes.browseSource,
          const BrowseSourceRouteArgs(
            sourceId: 'SECRET-SOURCE',
            title: 'SECRET-TITLE',
          ),
        ),
        (
          AppRoutes.sourceSettings,
          const SourceSettingsRouteArgs(
            sourceId: 'SECRET-SOURCE',
            repoUrl: 'SECRET-REPO',
            displayName: 'SECRET-NAME',
          ),
        ),
        (
          AppRoutes.person,
          PersonRouteArgs(
            person: const PersonRef(
              id: EntityNumericId(7),
              source: PersonSource.tmdb,
              name: 'SECRET-PERSON',
            ),
          ),
        ),
        (
          AppRoutes.trailer,
          const TrailerRouteArgs(videoId: 'SECRET-VIDEO'),
        ),
        (
          AppRoutes.pairTv,
          const PairTvRouteArgs(code: 'SECRET-CODE', nonce: 'SECRET-NONCE'),
        ),
        (
          AppRoutes.localVideo,
          LocalVideoRouteArgs(uri: Uri.parse('file:///SECRET-PATH/x.mp4')),
        ),
        (
          AppRoutes.drmPlayer,
          const DrmPlayerRouteArgs(
            sources: [VideoSource(url: WebUrl('https://example.test/SECRET-VID'))],
            initial: VideoSource(url: WebUrl('https://example.test/SECRET-VID')),
            title: 'SECRET-TITLE',
            subtitle: 'SECRET-SUB',
          ),
        ),
        (
          AppRoutes.series,
          SeriesRouteArgs(
            group: const SeriesGroup(
              id: EntityId('SECRET-GROUP'),
              title: 'SECRET-GROUP-TITLE',
              position: 0,
            ),
            members: const [],
          ),
        ),
        (
          AppRoutes.manageSource,
          const ManageSourceRouteArgs(sourceId: 'cs:SECRET-SOURCE'),
        ),
        (
          AppRoutes.tvPlayer,
          TvPlayerRouteArgs(
            sourceId: 'SECRET-SOURCE',
            resume: ResumeStore(),
            resolveSources: (_) async => const <VideoSource>[],
          ),
        ),
      ];
      for (final (name, args) in cases) {
        final route = AppRoutes.onGenerateRoute(
          RouteSettings(name: name, arguments: args),
        );
        expect(route, isNotNull, reason: name);
        expect(route!.settings.name, name, reason: name);
        expect(route.settings.name, isNot(contains('SECRET')), reason: name);
      }
      // Every stamped name is a bare static path: no interpolation, no ids.
      // The names come straight off the table's own constants — read from
      // lib/core/routing/app_routes.dart, not re-typed here — so a constant
      // whose value changes (or a new one added without updating this test)
      // is caught by the count/regex below instead of slipping past a
      // hardcoded list (ronde 13 review LOW-2, ronde 15).
      final tableSource =
          File('lib/core/routing/app_routes.dart').readAsStringSync();
      final allNames = RegExp(r"static const String \w+ = '([^']+)';")
          .allMatches(tableSource)
          .map((m) => m.group(1)!)
          .toList();
      expect(allNames, hasLength(64));
      expect(allNames.toSet(), hasLength(64));
      for (final name in allNames) {
        expect(name, matches(RegExp(r'^/[a-z0-9-]+$')), reason: name);
      }
    });
  });
}
