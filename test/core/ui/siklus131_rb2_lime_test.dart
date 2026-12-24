import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/dock_visibility.dart';

// Siklus131 lime: a NaN scrollDelta poisoned DockScrollCollapse's
// accumulator forever (NaN + 70px never collapsed the dock again
// until a reset/top), and an infinite delta collapsed it in one
// absurd step. Non-finite deltas are ignored, accumulator untouched.
ScrollUpdateNotification _scroll(BuildContext c, double delta) =>
    ScrollUpdateNotification(
      metrics: FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: 4000,
        pixels: 500,
        viewportDimension: 800,
        axisDirection: AxisDirection.down,
        devicePixelRatio: 2,
      ),
      context: c,
      scrollDelta: delta,
    );

void main() {
  Future<BuildContext> boot(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    DockScrollCollapse.reset();
    return tester.element(find.byType(SizedBox));
  }

  testWidgets('NaN delta is ignored, dock still collapses', (t) async {
    final c = await boot(t);
    DockScrollCollapse.onNotification(_scroll(c, double.nan));
    expect(dockCollapsedByScroll.value, isFalse);
    DockScrollCollapse.onNotification(_scroll(c, 70));
    expect(dockCollapsedByScroll.value, isTrue);
  });

  testWidgets('NaN does not reset a partial accumulation', (t) async {
    final c = await boot(t);
    DockScrollCollapse.onNotification(_scroll(c, 50));
    DockScrollCollapse.onNotification(_scroll(c, double.nan));
    DockScrollCollapse.onNotification(_scroll(c, 20));
    expect(dockCollapsedByScroll.value, isTrue);
  });

  testWidgets('infinite deltas are ignored both ways', (t) async {
    final c = await boot(t);
    DockScrollCollapse.onNotification(_scroll(c, double.infinity));
    expect(dockCollapsedByScroll.value, isFalse);
    DockScrollCollapse.onNotification(_scroll(c, 70));
    expect(dockCollapsedByScroll.value, isTrue);
    DockScrollCollapse.onNotification(_scroll(c, double.negativeInfinity));
    expect(dockCollapsedByScroll.value, isTrue);
    DockScrollCollapse.onNotification(_scroll(c, -70));
    expect(dockCollapsedByScroll.value, isFalse);
  });
}
