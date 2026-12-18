import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/player/danmaku_quick_button.dart';
import 'package:hutatsu/features/player/player_controls_config.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  group('danmaku arrangeable control', () {
    test('registered once, hidden by default, survives sanitise', () {
      final matches = kPlayerControls.where((c) => c.id == 'danmaku');
      expect(matches, hasLength(1));
      // A new control must not change anyone's existing player: it
      // starts Hidden until the user places it on a bar.
      expect(
        PlayerControlsConfig.defaults.slotOf(const EntityId('danmaku')),
        ControlSlot.hidden,
      );
      expect(PlayerControlsConfig.defaults.hidden, contains('danmaku'));
      const placed = PlayerControlsConfig(
        top: [],
        left: ['danmaku', 'more'],
        right: [],
      );
      expect(placed.sanitised().left, ['danmaku', 'more']);
    });
  });

  group('DanmakuQuickButtonView bar', () {
    testWidgets('off + gate open: tap toggles, label says Off', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.bar,
            value: false,
            canEnable: true,
            onToggle: () => taps++,
          ),
        ),
      );
      expect(find.byIcon(Icons.comment_outlined), findsOneWidget);
      expect(
        find.bySemanticsLabel('Danmaku comments: Off'),
        findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.comment_outlined));
      expect(taps, 1);
    });

    testWidgets('off + gate closed: tap does nothing', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.bar,
            value: false,
            canEnable: false,
            onToggle: () => taps++,
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.comment_outlined));
      expect(taps, 0);
    });

    testWidgets('on + gate closed: still tappable to turn off', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.bar,
            value: true,
            canEnable: false,
            onToggle: () => taps++,
          ),
        ),
      );
      expect(find.byIcon(Icons.comment_rounded), findsOneWidget);
      expect(find.bySemanticsLabel('Danmaku comments: On'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.comment_rounded));
      expect(taps, 1);
    });
  });

  group('DanmakuQuickButtonView topBar', () {
    testWidgets('off + gate closed: IconButton disabled', (tester) async {
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.topBar,
            value: false,
            canEnable: false,
            onToggle: () {},
          ),
        ),
      );
      final button = tester.widget<IconButton>(find.byType(IconButton));
      expect(button.onPressed, isNull);
      expect(
        button.tooltip,
        'Danmaku comments: Off. Unavailable for Kids profiles, in '
        'incognito, or before your profile loads.',
      );
    });

    testWidgets('on: IconButton enabled with On tooltip', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.topBar,
            value: true,
            canEnable: true,
            onToggle: () => taps++,
          ),
        ),
      );
      final button = tester.widget<IconButton>(find.byType(IconButton));
      expect(button.onPressed, isNotNull);
      expect(button.tooltip, 'Danmaku comments: On');
      await tester.tap(find.byType(IconButton));
      expect(taps, 1);
    });
  });

  group('DanmakuQuickButtonView moreRow', () {
    testWidgets('off + gate open: row and switch both toggle', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.moreRow,
            value: false,
            canEnable: true,
            onToggle: () => taps++,
          ),
        ),
      );
      expect(find.text('Danmaku comments: Off'), findsOneWidget);
      final sw = tester.widget<Switch>(find.byType(Switch));
      expect(sw.value, isFalse);
      expect(sw.onChanged, isNotNull);
      await tester.tap(find.text('Danmaku comments: Off'));
      expect(taps, 1);
      await tester.tap(find.byType(Switch));
      expect(taps, 2);
    });

    testWidgets('off + gate closed: switch disabled, reason shown, '
        'tap does nothing', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.moreRow,
            value: false,
            canEnable: false,
            onToggle: () => taps++,
          ),
        ),
      );
      final sw = tester.widget<Switch>(find.byType(Switch));
      expect(sw.onChanged, isNull);
      expect(
        find.text(
          'Unavailable for Kids profiles, in incognito, or before '
          'your profile loads.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Danmaku comments: Off'));
      expect(taps, 0);
    });

    testWidgets('on + gate closed: switch stays enabled to turn off', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.moreRow,
            value: true,
            canEnable: false,
            onToggle: () => taps++,
          ),
        ),
      );
      expect(find.text('Danmaku comments: On'), findsOneWidget);
      final sw = tester.widget<Switch>(find.byType(Switch));
      expect(sw.value, isTrue);
      expect(sw.onChanged, isNotNull);
      await tester.tap(find.byType(Switch));
      expect(taps, 1);
    });
  });
  group('DanmakuQuickButtonView tvBar (TV D-pad)', () {
    testWidgets('off + gate open: labelled Danmaku, tap toggles', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.tvBar,
            value: false,
            canEnable: true,
            onToggle: () => taps++,
          ),
        ),
      );
      expect(find.text('Danmaku'), findsOneWidget);
      expect(find.byIcon(Icons.comment_outlined), findsOneWidget);
      expect(
        find.bySemanticsLabel('Danmaku comments: Off'),
        findsOneWidget,
      );
      await tester.tap(find.text('Danmaku'));
      expect(taps, 1);
    });

    testWidgets('off + gate closed: tap is a no-op, semantics say why', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.tvBar,
            value: false,
            canEnable: false,
            onToggle: () => taps++,
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(
          'Danmaku comments: Off. Unavailable for Kids profiles, in '
          'incognito, or before your profile loads.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Danmaku'));
      expect(taps, 0);
    });

    testWidgets('on + gate closed: still toggles off', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DanmakuQuickButtonView(
            style: DanmakuQuickStyle.tvBar,
            value: true,
            canEnable: false,
            onToggle: () => taps++,
          ),
        ),
      );
      expect(find.byIcon(Icons.comment_rounded), findsOneWidget);
      expect(find.bySemanticsLabel('Danmaku comments: On'), findsOneWidget);
      await tester.tap(find.text('Danmaku'));
      expect(taps, 1);
    });
  });
}
