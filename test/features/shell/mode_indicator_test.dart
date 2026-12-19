import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/shell/mode_indicator.dart';

void main() {
  group('resolvePersistentModes', () {
    test('nothing active shows nothing', () {
      expect(
        resolvePersistentModes(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          online: true,
        ),
        isEmpty,
      );
    });

    test('kids is fail-closed until identity is loaded', () {
      // The placeholder default profile must never announce Kids —
      // nor clear it — before the real identity lands.
      expect(
        resolvePersistentModes(
          identityLoaded: false,
          isKids: true,
          incognito: false,
          online: true,
        ),
        isEmpty,
      );
      expect(
        resolvePersistentModes(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          online: true,
        ),
        [PersistentMode.kids],
      );
    });

    test('offline is only claimed on a positive false, never unknown', () {
      expect(
        resolvePersistentModes(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          online: null,
        ),
        isEmpty,
      );
      expect(
        resolvePersistentModes(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          online: false,
        ),
        [PersistentMode.offline],
      );
    });

    test('incognito and offline show even while identity loads', () {
      expect(
        resolvePersistentModes(
          identityLoaded: false,
          isKids: true,
          incognito: true,
          online: false,
        ),
        [PersistentMode.incognito, PersistentMode.offline],
      );
    });

    test('suppressIncognito drops only incognito (Home header chip)', () {
      expect(
        resolvePersistentModes(
          identityLoaded: true,
          isKids: true,
          incognito: true,
          online: false,
          suppressIncognito: true,
        ),
        [PersistentMode.kids, PersistentMode.offline],
      );
    });
  });

  group('PersistentModeIndicator', () {
    Future<void> pump(
      WidgetTester t, {
      required ValueNotifier<bool> incognito,
      required ValueNotifier<bool?> online,
      bool loaded = true,
      bool kids = false,
      bool suppressIncognito = false,
    }) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              PositionedDirectional(
                top: 0,
                end: 0,
                child: PersistentModeIndicator(
                  suppressIncognito: suppressIncognito,
                  incognitoListenable: incognito,
                  onlineListenable: online,
                  identityLoaded: () => loaded,
                  isKids: () => kids,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    testWidgets('renders nothing when no mode is active', (t) async {
      await pump(
        t,
        incognito: ValueNotifier(false),
        online: ValueNotifier<bool?>(null),
      );
      expect(find.byKey(const ValueKey('mode-indicator-kids')), findsNothing);
      expect(
        find.byKey(const ValueKey('mode-indicator-incognito')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('mode-indicator-offline')),
        findsNothing,
      );
    });

    testWidgets('shows all three pills with labels and semantics', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      await pump(
        t,
        incognito: ValueNotifier(true),
        online: ValueNotifier<bool?>(false),
        kids: true,
      );
      expect(find.text('Kids'), findsOneWidget);
      expect(find.text('Incognito'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.bySemanticsLabel('Kids mode is on'), findsOneWidget);
      expect(find.bySemanticsLabel('Incognito mode'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Offline, no internet connection'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('reacts to incognito/offline flips without a rebuild', (
      t,
    ) async {
      final incognito = ValueNotifier(false);
      final online = ValueNotifier<bool?>(true);
      await pump(t, incognito: incognito, online: online);
      expect(find.text('Incognito'), findsNothing);
      incognito.value = true;
      online.value = false;
      await t.pump();
      expect(find.text('Incognito'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      incognito.value = false;
      online.value = true;
      await t.pump();
      expect(find.text('Incognito'), findsNothing);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('kids pill stays hidden while identity is unloaded', (
      t,
    ) async {
      await pump(
        t,
        incognito: ValueNotifier(false),
        online: ValueNotifier<bool?>(true),
        loaded: false,
        kids: true,
      );
      expect(find.text('Kids'), findsNothing);
    });

    testWidgets('suppressed incognito leaves kids and offline', (t) async {
      await pump(
        t,
        incognito: ValueNotifier(true),
        online: ValueNotifier<bool?>(false),
        kids: true,
        suppressIncognito: true,
      );
      expect(find.text('Kids'), findsOneWidget);
      expect(find.text('Incognito'), findsNothing);
      expect(find.text('Offline'), findsOneWidget);
    });

    testWidgets('pills never take taps meant for content below', (t) async {
      var taps = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => taps++,
                    child: const SizedBox.expand(),
                  ),
                ),
                PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: PersistentModeIndicator(
                    incognitoListenable: ValueNotifier(true),
                    onlineListenable: ValueNotifier<bool?>(false),
                    identityLoaded: () => true,
                    isKids: () => true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await t.tap(find.text('Kids'), warnIfMissed: false);
      expect(taps, 1);
    });
  });
}
