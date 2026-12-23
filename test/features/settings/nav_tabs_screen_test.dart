// Search (Explore) is a DEFAULT dock tab since the owner-approved redesign
// (10531a3c: dock 5 tab Beranda/My List/Explore/Downloads/Profil —
// DockTab.sources gave its slot to DockTab.search in NavPrefs.defaultTabs).
// The Task 17 premise — Search as an opt-in, addable tab that must
// never be in the default dock — is superseded by that redesign, and the
// schedule_nav_test dock test asserts Explore IS on the bar. So the picker
// shows Search under "on bar" by default, never under "not shown".
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/ui/nav_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/settings/nav_tabs_screen.dart';

class _MemoryNavPrefs extends NavPrefs {
  bool _keepDockExpanded = false;

  @override
  bool get keepDockExpanded => _keepDockExpanded;

  @override
  Future<void> setKeepDockExpanded(bool value) async {
    _keepDockExpanded = value;
    notifyListeners();
  }
}

class _HangOnceStylePrefs extends NavPrefs {
  int styleCalls = 0;
  NavBarStyle _style = NavBarStyle.dock;

  @override
  NavBarStyle get style => _style;

  @override
  Future<void> setStyle(NavBarStyle value) {
    styleCalls++;
    if (styleCalls == 1) return Completer<void>().future;
    _style = value;
    notifyListeners();
    return Future<void>.value();
  }
}

void main() {
  late Directory dir;
  late NavPrefs navPrefs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nav_tabs_screen_test');
    Hive.init(dir.path);
    await NavPrefs.init();
    await ZModePrefs.init();
    // On by default since the Settings toggle was removed; these tests cover
    // both paths, so start from off and let each one opt in.
    await ZModePrefs.setEnabled(false);
    navPrefs = _MemoryNavPrefs();

    await sl.reset();
    sl.registerSingleton<NavPrefs>(navPrefs);
  });

  tearDown(() async {
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Finder notShownSearchRow() => find.byKey(const ValueKey('off_search'));
  Finder onBarSearchRow() => find.byKey(const ValueKey('on_search'));

  testWidgets('Search is on the bar by default with Z Mode off', (
    tester,
  ) async {
    expect(ZModePrefs.enabled, isFalse);
    await tester.pumpWidget(const MaterialApp(home: NavTabsScreen()));
    await tester.pumpAndSettle();
    // The on-bar card sits below the fold in a lazy sliver — rows only
    // exist once scrolled to, same as the keep-dock switch below.
    await tester.scrollUntilVisible(
      onBarSearchRow(),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(onBarSearchRow(), findsOneWidget);
    expect(notShownSearchRow(), findsNothing);
  });

  testWidgets('Search is on the bar by default with Z Mode on', (
    tester,
  ) async {
    // See the module doc comment on hutatsu's known Hive-in-testWidgets
    // hazard: a real write here needs a genuine event-loop turn, which the
    // pump-driven test binding never gives it on its own.
    await tester.runAsync(() => ZModePrefs.setEnabled(true));
    expect(ZModePrefs.enabled, isTrue);

    await tester.pumpWidget(const MaterialApp(home: NavTabsScreen()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      onBarSearchRow(),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(onBarSearchRow(), findsOneWidget);
    expect(notShownSearchRow(), findsNothing);
  });

  testWidgets('Keep dock expanded is off by default and can be enabled', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: NavTabsScreen()));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('keep-dock-expanded-switch'));
    await tester.scrollUntilVisible(
      toggle,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(toggle, findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isFalse);

    await tester.tap(find.text('Keep navigation expanded'));
    await tester.pump();

    expect(tester.widget<Switch>(toggle).value, isTrue);
  });
  testWidgets('navbar visibility is optional and saves only when released', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: NavTabsScreen()));
    await tester.pumpAndSettle();
    final sliderFinder = find.byKey(const ValueKey('glass-visibility-slider'));
    await tester.scrollUntilVisible(
      sliderFinder,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    var slider = tester.widget<Slider>(sliderFinder);
    expect(slider.value, 0);
    expect(find.text('Off (default)'), findsOneWidget);
    slider.onChanged!(0.65);
    await tester.pump();
    expect(NavPrefs().glassVisibility, 0);
    expect(find.text('65%'), findsOneWidget);
    slider = tester.widget<Slider>(sliderFinder);
    await tester.runAsync(() async {
      slider.onChangeEnd!(0.65);
      await Future<void>.delayed(Duration.zero);
      await Hive.box(NavPrefs.boxName).flush();
    });
    await tester.pumpAndSettle();
    expect(NavPrefs().glassVisibility, 0.65);
  });

  testWidgets('classic dock does not offer navbar visibility', (tester) async {
    await tester.runAsync(() => NavPrefs().setStyle(NavBarStyle.dock));
    await tester.pumpWidget(const MaterialApp(home: NavTabsScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('glass-visibility-slider')), findsNothing);
  });

  testWidgets('style write hang hits deadline, reverts, retry saves',
      (tester) async {
    final prefs = _HangOnceStylePrefs();
    await sl.unregister<NavPrefs>();
    sl.registerSingleton<NavPrefs>(prefs);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: NavTabsScreen(actionTimeout: Duration(milliseconds: 50)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Liquid glass'), findsOneWidget);

    await tester.tap(find.text('Liquid glass'));
    await tester.pump();
    // Deadline: honest error and the optimistic style reverted
    // (glass-only controls gone again), not claimed saved.
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.byKey(const ValueKey('glass-visibility-slider')),
        findsNothing);
    expect(prefs.style, NavBarStyle.dock);

    await tester.tap(find.text('Liquid glass'));
    await tester.pumpAndSettle();
    expect(prefs.styleCalls, 2);
    expect(prefs.style, NavBarStyle.liquid);
  });
}
