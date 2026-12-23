// RB4 siklus68 (jarum68): scanner pin completeness for
// the 82 names added siklus65+66+67 (incl. onInvoke, the
// 22nd siklus67 name missing from its enumeration), empty
// view intrinsic width, voice live-region label == visual
// text, skeleton live-region stability across rebuilds.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/ui/skeleton.dart';
import 'package:hutatsu/core/ui/states.dart';
import 'package:hutatsu/features/home/home_screen.dart'
    show HomeLoadedEmptyView;

const _names82 = [
  // siklus65 (25)
  'onActiveThumbImageError', 'onInactiveThumbImageError',
  'onBackgroundImageError', 'onForegroundImageError',
  'onAttach', 'onDetach', 'onHide', 'onShow', 'onInactive',
  'onRestart', 'onStateChange', 'onDateSaved',
  'onDateSubmitted', 'onNavigationNotification',
  'onNodeToggle', 'onPop', 'onPopWithResult', 'onReset',
  'onStatusChange', 'onStretchTrigger', 'onSuffixTap',
  'onTapMove', 'onTertiaryLongPress', 'onTransform',
  'onSearchableBottomTap',
  // siklus66 (35)
  'onDatePickerModeChange', 'onSystemHide', 'onPresent',
  'onRemoved', 'onShowFocusHighlight',
  'onShowHoverHighlight', 'onBuildScheduled',
  'onNeedVisualUpdate', 'onSemanticsOwnerCreated',
  'onSemanticsUpdate', 'onSemanticsOwnerDisposed',
  'onSwitchedTrain', 'onFocusNodeCreated', 'onDragCanceled',
  'onHoldCanceled', 'onSingleLongTapStart',
  'onSingleLongTapCancel', 'onSingleLongTapEnd',
  'onSingleLongTapMoveUpdate', 'onTripleTapDown',
  'onTapTrackStart', 'onTapTrackReset', 'onDragSelectionStart',
  'onDragSelectionEnd', 'onDragSelectionUpdate',
  'onSelectedIntent', 'onStartHandleDragStart',
  'onStartHandleDragUpdate', 'onStartHandleDragEnd',
  'onEndHandleDragStart', 'onEndHandleDragUpdate',
  'onEndHandleDragEnd', 'onSelectionHandleTapped',
  'onScrollViewScrolled', 'onFocusChanged',
  // siklus67 (22, incl. onInvoke)
  'onBuild', 'onUnmount', 'onScrollLeft', 'onScrollRight',
  'onScrollUp', 'onScrollDown', 'onIncrease', 'onDecrease',
  'onCopy', 'onCut', 'onPaste',
  'onMoveCursorForwardByCharacter',
  'onMoveCursorBackwardByCharacter',
  'onMoveCursorForwardByWord', 'onMoveCursorBackwardByWord',
  'onSetSelection', 'onSetText',
  'onDidGainAccessibilityFocus',
  'onDidLoseAccessibilityFocus', 'onExpand', 'onCollapse',
  'onInvoke',
];

void main() {
  test('scanner siklus68 block pins all 82 names both ways', () {
    expect(_names82.length, 82);
    expect(_names82.toSet().length, 82);
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus68');
    expect(start, isNonNegative,
        reason: 'siklus68 consolidated pin block must exist');
    final block = src.substring(start);
    for (final name in _names82) {
      expect(block, contains("'$name'"),
          reason: '$name must be pinned by name in siklus68');
    }
    // Positive + four innocent forms + late/static storage.
    for (final form in [
      'W(\$name: set);',
      'obj.\$name = set;',
      'ValueChanged<bool>? \$name;',
      "'\$name': set",
      '\${name}Count: 1',
      'bool \$name = true;',
      "String \$name = 'x';",
      'late VoidCallback? \$name = set;',
      'static VoidCallback? \$name = set;',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
  });

  testWidgets('empty view intrinsic width does not throw',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: IntrinsicWidth(
              child: HomeLoadedEmptyView(
                mode: ContentMode.anime,
                sourceName: 'allanime',
                onRetry: () {},
                onInstallSources: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull,
        reason: 'LayoutBuilder has no intrinsic width either; '
            'the zero-intrinsic proxy must cover width, not '
            'only height');
  });

  test('voice live-region label is the rendered status text', () {
    final src =
        File('lib/core/ui/phone_voice_search_sheet.dart')
            .readAsStringSync();
    final live = src.substring(src.indexOf('liveRegion: true'));
    expect(live, contains('label: status'),
        reason: 'announced label is the status variable');
    expect(live, contains('child: Text(\n                    status,'),
        reason: 'visual text renders the same status variable, '
            'so TalkBack and eyes cannot diverge and a status '
            'change updates both together');
  });

  testWidgets(
      'skeleton live region: one stable node across rebuilds, '
      'label change updates it', (tester) async {
    final handle = tester.ensureSemantics();
    Widget host(String label) => MaterialApp(
          home: Scaffold(
            body: SkeletonPulse(
              semanticsLabel: label,
              builder: (_, color) => ColoredBox(color: color),
            ),
          ),
        );
    await tester.pumpWidget(host('Loading…'));
    expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
    // Rebuild with the same label (pulse/rebuild churn): the
    // live region must stay a single node with the same
    // label, not stack announcements.
    await tester.pumpWidget(host('Loading…'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
    final semantics = tester.widget<Semantics>(
      find.descendant(
        of: find.byType(SkeletonPulse),
        matching: find.byType(Semantics),
      ),
    );
    expect(semantics.properties.liveRegion, isTrue);
    expect(semantics.properties.label, 'Loading…');
    await tester.pumpWidget(host('Loading episodes…'));
    expect(find.bySemanticsLabel('Loading…'), findsNothing);
    expect(find.bySemanticsLabel('Loading episodes…'),
        findsOneWidget);
    handle.dispose();
  });

  testWidgets(
      'EmptyState LayoutBuilder intrinsic class: sliver fill '
      'and intrinsic width do not throw', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.inbox_outlined,
                  message: 'Nothing here',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull,
        reason: 'SliverFillRemaining queries intrinsic '
            'height of the LayoutBuilder');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: IntrinsicWidth(
              child: EmptyState(
                icon: Icons.inbox_outlined,
                message: 'Nothing here',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull,
        reason: 'IntrinsicWidth queries intrinsic width '
            'of the LayoutBuilder');
  });
}
