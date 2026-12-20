import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/plugins/plugin_surface.dart';
import 'package:hutatsu/features/plugins/plugins_screen.dart';

const _allowed = PluginSurfaceGateContext(
  identityLoaded: true,
  isKids: false,
  incognito: false,
);

void main() {
  group('plugin surface model', () {
    test('exactly 16 unique kinds, extension only core-ready', () {
      expect(pluginSurfaceEntries, hasLength(16));
      expect(
        pluginSurfaceEntries.map((e) => e.kind).toSet(),
        PluginSurfaceKind.values.toSet(),
      );
      final ready = pluginSurfaceEntries
          .where((e) => e.status == PluginSurfaceStatus.declarativeCoreReady)
          .toList();
      expect(ready, hasLength(1));
      expect(ready.single.kind, PluginSurfaceKind.extension);
      for (final entry in pluginSurfaceEntries) {
        expect(entry.title, isNotEmpty);
        expect(entry.surface, isNotEmpty);
      }
    });

    test('gate order identity, then Kids, then incognito', () {
      expect(pluginSurfaceBlock(_allowed), PluginSurfaceBlock.none);
      expect(
        pluginSurfaceBlock(
          const PluginSurfaceGateContext(
            identityLoaded: false,
            isKids: true,
            incognito: true,
          ),
        ),
        PluginSurfaceBlock.identityNotLoaded,
      );
      expect(
        pluginSurfaceBlock(
          const PluginSurfaceGateContext(
            identityLoaded: true,
            isKids: true,
            incognito: true,
          ),
        ),
        PluginSurfaceBlock.kidsProfile,
      );
      expect(
        pluginSurfaceBlock(
          const PluginSurfaceGateContext(
            identityLoaded: true,
            isKids: false,
            incognito: true,
          ),
        ),
        PluginSurfaceBlock.incognito,
      );
    });

    test('blocked context shows no entries at all', () {
      for (final context in const [
        PluginSurfaceGateContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
        ),
        PluginSurfaceGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
        ),
        PluginSurfaceGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
        ),
      ]) {
        expect(visiblePluginSurfaceEntries(context), isEmpty);
        expect(
          pluginSurfaceBlockMessage(pluginSurfaceBlock(context)),
          isNotEmpty,
        );
      }
      expect(visiblePluginSurfaceEntries(_allowed), hasLength(16));
    });
  });

  group('plugins screen', () {
    Future<void> pump(
      WidgetTester tester,
      PluginSurfaceGateContext context,
    ) async {
      await tester.pumpWidget(
        MaterialApp(home: PluginsScreen(gateContextOverride: context)),
      );
      await tester.pump();
    }

    testWidgets('allowed profile sees all 16 kinds honestly labelled', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, _allowed);
      for (final entry in pluginSurfaceEntries) {
        expect(find.text(entry.title), findsOneWidget, reason: entry.title);
      }
      expect(
        find.textContaining('Declarative core ready'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Not yet available in this build'),
        findsNWidgets(15),
      );
      expect(find.textContaining('Plugin code is never run'), findsOneWidget);
      // No install/activate affordance exists on this surface.
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('Kids profile sees block message and no plugin rows', (
      tester,
    ) async {
      await pump(
        tester,
        const PluginSurfaceGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
        ),
      );
      expect(
        find.text('Plugins are not available on a Kids profile.'),
        findsOneWidget,
      );
      expect(find.text('Extension plugins'), findsNothing);
      expect(find.text('Player plugins'), findsNothing);
    });

    testWidgets('incognito and unloaded identity are blocked too', (
      tester,
    ) async {
      await pump(
        tester,
        const PluginSurfaceGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
        ),
      );
      expect(
        find.textContaining('incognito mode is on'),
        findsOneWidget,
      );
      expect(find.text('Extension plugins'), findsNothing);

      await pump(
        tester,
        const PluginSurfaceGateContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
        ),
      );
      expect(find.textContaining('profile has loaded'), findsOneWidget);
      expect(find.text('Extension plugins'), findsNothing);
    });
  });
}
