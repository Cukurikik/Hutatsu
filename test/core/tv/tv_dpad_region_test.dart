import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_dpad_region.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';

// A header strip over a 3x3 grid, the shape TvDpadRegion is adopted
// for (SeeAllScreenTv): leaving the grid for the header and coming
// back must land on the poster that was focused, not the
// geometrically nearest one, and no edge may trap the remote.

Widget _cell(String label, FocusNode node, {bool autofocus = false}) {
  return TvFocusable(
    focusNode: node,
    autofocus: autofocus,
    semanticLabel: label,
    onTap: () {},
    child: SizedBox(
      width: 120,
      height: 72,
      child: Center(child: Text(label)),
    ),
  );
}

Widget _harness({
  required List<FocusNode> header,
  required List<FocusNode> grid,
  required FocusNode rail,
  bool autofocusGrid = true,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Outside both regions, like the shell rail: focus must be
          // able to leave the grid sideways to reach it.
          Padding(
            padding: const EdgeInsets.only(top: 120),
            child: _cell('rail', rail),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TvDpadRegion(
                memoryKey: 'test/header',
                child: Row(
                  children: [
                    _cell('h0', header[0]),
                    const SizedBox(width: 16),
                    _cell('h1', header[1]),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TvDpadRegion(
                memoryKey: 'test/grid',
                child: Column(
                  children: [
                    for (var row = 0; row < 3; row++)
                      Row(
                        children: [
                          for (var col = 0; col < 3; col++) ...[
                            if (col > 0) const SizedBox(width: 16),
                            _cell(
                              'g${row * 3 + col}',
                              grid[row * 3 + col],
                              autofocus:
                                  autofocusGrid && row == 0 && col == 0,
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  late List<FocusNode> header;
  late List<FocusNode> grid;
  late FocusNode rail;

  setUp(() {
    TvDpadRegion.clearMemory();
    header = [FocusNode(), FocusNode()];
    grid = [for (var i = 0; i < 9; i++) FocusNode()];
    rail = FocusNode();
  });

  tearDown(() {
    for (final node in [...header, ...grid, rail]) {
      node.dispose();
    }
    TvDpadRegion.clearMemory();
  });

  testWidgets('re-entering the grid restores the last focused cell', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(header: header, grid: grid, rail: rail),
    );
    await tester.pumpAndSettle();
    expect(grid[0].hasFocus, isTrue);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(grid[2].hasFocus, isTrue);

    // Up into the header, then back down: geometric nearest below
    // the header button would be g1; memory must win and return g2.
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(header.any((n) => n.hasFocus), isTrue);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(grid[2].hasFocus, isTrue);
  });

  testWidgets('edges leave the region instead of trapping focus', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(header: header, grid: grid, rail: rail),
    );
    await tester.pumpAndSettle();
    expect(grid[0].hasFocus, isTrue);

    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(rail.hasFocus, isTrue);
  });

  testWidgets('memory survives a rebuild, clearMemory resets it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(header: header, grid: grid, rail: rail),
    );
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(grid[5].hasFocus, isTrue);

    // A fresh tree with fresh nodes (route return / section switch):
    // entering the grid from the header restores the remembered
    // position, g5, not the nearest cell below h0.
    final header2 = [FocusNode(), FocusNode()];
    final grid2 = [for (var i = 0; i < 9; i++) FocusNode()];
    final rail2 = FocusNode();
    addTearDown(() {
      for (final node in [...header2, ...grid2, rail2]) {
        node.dispose();
      }
    });
    await tester.pumpWidget(
      _harness(
        header: header2,
        grid: grid2,
        rail: rail2,
        autofocusGrid: false,
      ),
    );
    await tester.pumpAndSettle();
    header2[0].requestFocus();
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(grid2[5].hasFocus, isTrue);

    // After a hard reset and a fresh region, the same entry is
    // purely geometric again. (A live region keeps its in-session
    // memory; clearMemory drops what survives a rebuild.)
    TvDpadRegion.clearMemory('test/grid');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      _harness(
        header: header2,
        grid: grid2,
        rail: rail2,
        autofocusGrid: false,
      ),
    );
    await tester.pumpAndSettle();
    header2[0].requestFocus();
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(grid2[0].hasFocus, isTrue);
  });
}
