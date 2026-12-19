import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/ui/ios_context_menu.dart';

Widget host(PlatformInfo platform, List<IosContextAction> actions) =>
    MaterialApp(
      home: Scaffold(
        body: IosContextMenu(
          platform: platform,
          actions: actions,
          child: const SizedBox(width: 240, height: 96, child: Center(child: Text('row'))),
        ),
      ),
    );

void main() {
  testWidgets('iOS wraps child in CupertinoContextMenu with actions', (
    tester,
  ) async {
    var pressed = 0;
    await tester.pumpWidget(
      host(const PlatformInfo.ios(), [
        IosContextAction(
          label: 'Resume',
          icon: Icons.play_arrow,
          onPressed: () => pressed++,
        ),
        IosContextAction(
          label: 'Remove',
          icon: Icons.delete,
          destructive: true,
          onPressed: () {},
        ),
      ]),
    );
    expect(find.byType(CupertinoContextMenu), findsOneWidget);
    expect(find.text('row'), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('row')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);

    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(pressed, 1);
  });

  testWidgets('non-iOS returns child untouched', (tester) async {
    await tester.pumpWidget(
      host(const PlatformInfo.android(), [
        IosContextAction(label: 'Resume', icon: Icons.play_arrow, onPressed: () {}),
      ]),
    );
    expect(find.byType(CupertinoContextMenu), findsNothing);
    expect(find.text('row'), findsOneWidget);
  });

  testWidgets('empty actions degrade to plain child even on iOS', (
    tester,
  ) async {
    await tester.pumpWidget(host(const PlatformInfo.ios(), const []));
    expect(find.byType(CupertinoContextMenu), findsNothing);
    expect(find.text('row'), findsOneWidget);
  });

  testWidgets('actions are capped', (tester) async {
    await tester.pumpWidget(
      host(const PlatformInfo.ios(), [
        for (var i = 0; i < 9; i++)
          IosContextAction(label: 'A$i', icon: Icons.star, onPressed: () {}),
      ]),
    );
    final menu = tester.widget<CupertinoContextMenu>(
      find.byType(CupertinoContextMenu),
    );
    expect(menu.actions, hasLength(IosContextMenu.maxActions));
  });
}
