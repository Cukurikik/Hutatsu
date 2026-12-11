import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/ui/nav_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/home/home_screen.dart';
import 'package:hutatsu/features/home/search_screen.dart';
import 'package:hutatsu/features/shell/dock_icons.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Search is a default dock tab (Explore) since the 5-tab redesign
/// (10531a3c), so this header icon — beside [HomeBrowseSourcesAction] — is
/// the way in only once the user removes Search from the dock. Unlike the
/// sources icon it isn't gated on Z Mode: it must show either way, since
/// Search itself already switches between the metadata catalogue and the
/// active source depending on the toggle.
///
/// Records the push instead of letting it build — see
/// reading_detail_routing_test.dart's `_RecordingNavigatorObserver` doc:
/// `didPush` fires synchronously inside `Navigator.push`, before any
/// rebuild, so checking it right after `tester.tap()` (no follow-up
/// `pump()`) never actually mounts `SearchScreen`'s State, which needs a
/// dozen registered singletons that are beside the point here.
class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<Route<dynamic>> pushed = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('home_search_action');
    Hive.init(tempDir.path);
    await ZModePrefs.init();
    // On by default since the Settings toggle was removed; these tests cover
    // both paths, so start from off and let each one opt in.
    await ZModePrefs.setEnabled(false);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  Future<_RecordingNavigatorObserver> pumpAction(
    WidgetTester tester, {
    SourceId? fixedSourceId,
  }) async {
    final observer = _RecordingNavigatorObserver();
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        navigatorObservers: [observer],
        home: Scaffold(body: HomeSearchAction(fixedSourceId: SourceId.fromNullable(fixedSourceId))),
      ),
    );
    return observer;
  }

  /// Dock without Search, so the header action shows: the default dock
  /// (NavPrefs.defaultTabs, 5-tab redesign 10531a3c) already carries Search
  /// as Explore, so a bare NavPrefs() hides the action by design. Same
  /// fake-prefs pattern as the hidden-when-on-dock test below.
  Future<void> registerDockWithoutSearch() async {
    await sl.reset();
    sl.registerSingleton<NavPrefs>(_NoSearchNavPrefs());
    addTearDown(() async {
      await sl.reset();
    });
  }

  testWidgets('Z Mode off: the search icon shows when Search is not a dock tab', (
    tester,
  ) async {
    expect(ZModePrefs.enabled, isFalse);
    await registerDockWithoutSearch();
    await pumpAction(tester);
    expect(
      find.byWidgetPredicate(
        (w) => w is DockIcon && w.glyph == DockGlyph.search,
      ),
      findsOneWidget,
    );
  });

  testWidgets('Z Mode on: the search icon still shows when Search is not a dock tab', (
    tester,
  ) async {
    // A real Hive write never drains under the pump-driven testWidgets
    // binding without runAsync — same gotcha as home_browse_sources_action's.
    await tester.runAsync(() => ZModePrefs.setEnabled(true));
    await registerDockWithoutSearch();
    await pumpAction(tester);
    expect(
      find.byWidgetPredicate(
        (w) => w is DockIcon && w.glyph == DockGlyph.search,
      ),
      findsOneWidget,
    );
  });

  testWidgets('tapping it pushes SearchScreen', (tester) async {
    await registerDockWithoutSearch();
    final observer = await pumpAction(tester);
    // MaterialApp's own initial route already counts as one push.
    final before = observer.pushed.length;

    // No pump() after this tap on purpose — see _RecordingNavigatorObserver.
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is DockIcon && w.glyph == DockGlyph.search,
      ),
    );
    expect(observer.pushed.length, before + 1);

    final pushedRoute = observer.pushed.last as MaterialPageRoute;
    final pushedWidget = pushedRoute.builder(
      tester.element(find.byType(HomeSearchAction)),
    );
    expect(pushedWidget, isA<SearchScreen>());
  });

  testWidgets('passes the selected Home source to SearchScreen', (
    tester,
  ) async {
    await registerDockWithoutSearch();
    final observer = await pumpAction(tester, fixedSourceId: SourceId('cs:selected'));
    final before = observer.pushed.length;

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is DockIcon && w.glyph == DockGlyph.search,
      ),
    );

    final pushedRoute = observer.pushed[before] as MaterialPageRoute;
    final pushedWidget =
        pushedRoute.builder(tester.element(find.byType(HomeSearchAction)))
            as SearchScreen;
    expect(pushedWidget.fixedSourceId, 'cs:selected');
  });

  testWidgets('hidden when Search is already a dock tab', (tester) async {
    final prefs = _SearchOnDockNavPrefs();
    await sl.reset();
    sl.registerSingleton<NavPrefs>(prefs);
    addTearDown(() async {
      await sl.reset();
    });

    await pumpAction(tester);
    expect(
      find.byWidgetPredicate(
        (w) => w is DockIcon && w.glyph == DockGlyph.search,
      ),
      findsNothing,
    );
  });
}

/// No Hive writes: the box-backed getter is bypassed so the test proves the
/// header reacts to the tab list, not the storage layer.
class _SearchOnDockNavPrefs extends NavPrefs {
  @override
  List<DockTab> get tabs => [DockTab.home, DockTab.search, DockTab.profile];
}

/// Same, but without Search — the dock the header action shows on.
class _NoSearchNavPrefs extends NavPrefs {
  @override
  List<DockTab> get tabs => [DockTab.home, DockTab.myList, DockTab.profile];
}
