import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/core/tv/tv_rail_focus.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/home_screen_tv.dart';

HomeSection _section(String title, int count) => HomeSection(
  title: title,
  items: [
    for (var i = 0; i < count; i++)
      MediaItem(
        id: EntityId('$title-$i'),
        title: '$title $i',
        url: WebUrl('u-$title-$i'),
        type: ProviderType.anime,
        sourceId: SourceId('s'),
      ),
  ],
);

TvRail _rail(
  String title,
  int count, {
  bool autofocus = false,
  VoidCallback? onSeeAll,
  required void Function(String) onFocus,
}) => TvRail(
  section: _section(title, count),
  onTap: (_) {},
  onSeeAll: onSeeAll,
  firstAutofocus: autofocus,
  focusScrollDuration: Duration.zero,
  onFocusItem: (item) => onFocus(item.title),
);

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
    view.physicalSize = const Size(1920, 1080);
    view.devicePixelRatio = 1;
  });

  test('memory clamps and prunes after the row shrinks', () {
    final memory = TvRailFocusMemory();
    memory.noteFocused(4);
    expect(memory.hasMemory, isTrue);
    expect(memory.rememberedIndex, 4);
    memory.prune(2);
    expect(memory.rememberedIndex, 1);
    memory.dispose();
  });

  testWidgets('down/up between rails restores each row remembered card', (
    tester,
  ) async {
    final focused = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                _rail('A', 6, autofocus: true, onFocus: focused.add),
                _rail('B', 6, onFocus: focused.add),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(focused.last, 'A 0');

    await _key(tester, LogicalKeyboardKey.arrowRight);
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(focused.last, 'A 2');

    // First entry into B: nearest card to A 2.
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(focused.last, 'B 2');

    await _key(tester, LogicalKeyboardKey.arrowRight);
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(focused.last, 'B 4');

    // Back up: A remembers card 2, not the geometric column under B 4.
    await _key(tester, LogicalKeyboardKey.arrowUp);
    expect(focused.last, 'A 2');

    // And down again: B remembers card 4.
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(focused.last, 'B 4');
  });

  testWidgets('a non-rail row between rails is never skipped', (tester) async {
    final focused = <String>[];
    final buttonNode = FocusNode(debugLabel: 'between-button');
    addTearDown(buttonNode.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _rail('A', 4, autofocus: true, onFocus: focused.add),
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: TvFocusable(
                    focusNode: buttonNode,
                    onTap: () {},
                    child: const SizedBox(width: 200, height: 56),
                  ),
                ),
                _rail('B', 4, onFocus: focused.add),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(focused.last, 'A 0');

    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(buttonNode.hasFocus, isTrue, reason: 'down must land on the row between the rails');

    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(focused.last, startsWith('B '));
  });

  testWidgets('down from the only rail still reaches controls below it', (
    tester,
  ) async {
    final focused = <String>[];
    final buttonNode = FocusNode(debugLabel: 'below-button');
    addTearDown(buttonNode.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _rail('A', 4, autofocus: true, onFocus: focused.add),
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: TvFocusable(
                  focusNode: buttonNode,
                  onTap: () {},
                  child: const SizedBox(width: 200, height: 56),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(buttonNode.hasFocus, isTrue);
  });

  testWidgets('the trailing See all card is remembered too', (tester) async {
    final focused = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                _rail('A', 3, autofocus: true, onSeeAll: () {}, onFocus: focused.add),
                _rail('B', 4, onFocus: focused.add),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _key(tester, LogicalKeyboardKey.arrowRight);
    await _key(tester, LogicalKeyboardKey.arrowRight);
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tv-rail-card-3',
      reason: 'three rights from card 0 land on See all (index 3)',
    );

    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(focused.last, startsWith('B '));

    await _key(tester, LogicalKeyboardKey.arrowUp);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tv-rail-card-3',
      reason: 'returning to A restores See all, not a poster',
    );
  });

  testWidgets('remembered card clamps when the row shrinks', (tester) async {
    final focused = <String>[];
    Widget app(int bCount) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              _rail('A', 4, autofocus: true, onFocus: focused.add),
              _rail('B', bCount, onFocus: focused.add),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(6));
    await tester.pump();
    await _key(tester, LogicalKeyboardKey.arrowDown);
    for (var i = 0; i < 4; i++) {
      await _key(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(focused.last, 'B 4');
    await _key(tester, LogicalKeyboardKey.arrowUp);
    expect(focused.last, startsWith('A '));

    await tester.pumpWidget(app(2));
    await tester.pump();
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(focused.last, 'B 1', reason: 'memory at 4 clamps to the new last card');
  });

  testWidgets('an offstage rail never takes the beam', (tester) async {
    final focused = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                _rail('A', 4, autofocus: true, onFocus: focused.add),
                Offstage(
                  offstage: true,
                  child: _rail('C', 4, onFocus: focused.add),
                ),
                _rail('B', 4, onFocus: focused.add),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(focused.last, startsWith('B '));
    expect(focused.where((t) => t.startsWith('C ')), isEmpty);
  });

  testWidgets('an ExcludeFocus rail (inactive shell tab) never takes the beam', (
    tester,
  ) async {
    final focused = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                _rail('A', 4, autofocus: true, onFocus: focused.add),
                ExcludeFocus(
                  excluding: true,
                  child: _rail('C', 4, onFocus: focused.add),
                ),
                _rail('B', 4, onFocus: focused.add),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(focused.last, startsWith('B '));
    expect(focused.where((t) => t.startsWith('C ')), isEmpty);
  });

  testWidgets('shrinking under the focused card lands on the new last card', (
    tester,
  ) async {
    final focused = <String>[];
    Widget app(int count) => MaterialApp(
      home: Scaffold(
        body: _rail('A', count, autofocus: true, onFocus: focused.add),
      ),
    );
    await tester.pumpWidget(app(6));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await _key(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(focused.last, 'A 4');
    await tester.pumpWidget(app(2));
    await tester.pump();
    await tester.pump();
    expect(focused.last, 'A 1');
    expect(tester.takeException(), isNull);
  });
}
