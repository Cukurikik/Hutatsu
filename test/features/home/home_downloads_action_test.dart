import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/core/di/injector.dart';
import 'package:watch_app/core/ui/nav_prefs.dart';
import 'package:watch_app/features/home/home_screen.dart';
import 'package:watch_app/features/shell/dock_icons.dart';

/// The header download shortcut hides while Downloads sits on the dock —
/// same rule as [HomeSearchAction]: never offer it twice.
///
/// The default dock already carries Downloads (NavPrefs.defaultTabs, 5-tab
/// redesign 10531a3c), so a bare NavPrefs() hides the action by design —
/// the "shows" case below uses a dock without Downloads instead.
void main() {
  Future<void> pumpAction(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HomeDownloadsAction())),
    );
  }

  /// Dock without Downloads, so the header action shows. Same fake-prefs
  /// pattern as the hidden-when-on-dock test below.
  Future<void> registerDockWithoutDownloads() async {
    await sl.reset();
    sl.registerSingleton<NavPrefs>(_NoDownloadsNavPrefs());
    addTearDown(() async {
      await sl.reset();
    });
  }

  Finder downloadIcon() => find.byWidgetPredicate(
    (w) => w is DockIcon && w.glyph == DockGlyph.download,
  );

  testWidgets('the download icon shows when Downloads is not a dock tab', (
    tester,
  ) async {
    await registerDockWithoutDownloads();
    await pumpAction(tester);
    expect(downloadIcon(), findsOneWidget);
  });

  testWidgets('hidden when Downloads is already a dock tab', (tester) async {
    final prefs = _DownloadsOnDockNavPrefs();
    await sl.reset();
    sl.registerSingleton<NavPrefs>(prefs);
    addTearDown(() async {
      await sl.reset();
    });

    await pumpAction(tester);
    expect(downloadIcon(), findsNothing);
  });
}

/// No Hive writes: the box-backed getter is bypassed so the test proves the
/// header reacts to the tab list, not the storage layer.
class _DownloadsOnDockNavPrefs extends NavPrefs {
  @override
  List<DockTab> get tabs => [DockTab.home, DockTab.downloads, DockTab.profile];
}

/// Same, but without Downloads — the dock the header action shows on.
class _NoDownloadsNavPrefs extends NavPrefs {
  @override
  List<DockTab> get tabs => [DockTab.home, DockTab.myList, DockTab.profile];
}
