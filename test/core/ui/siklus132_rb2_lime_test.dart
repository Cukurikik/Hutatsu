import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/dock_visibility.dart';

// Siklus132 lime: siklus131 ignored non-finite scroll deltas, but a
// non-finite scroll position (pixels NaN/Infinity) still let a finite
// delta collapse/expand the dock from an unknown position. A corrupt
// position report is ignored, accumulator and state untouched.
ScrollUpdateNotification _scroll(
  BuildContext c,
  double delta,
  double pixels,
) =>
    ScrollUpdateNotification(
      metrics: FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: 4000,
        pixels: pixels,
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

  testWidgets('NaN pixels ignored, dock still collapses after', (t) async {
    final c = await boot(t);
    DockScrollCollapse.onNotification(_scroll(c, 70, double.nan));
    expect(dockCollapsedByScroll.value, isFalse);
    DockScrollCollapse.onNotification(_scroll(c, 70, 500));
    expect(dockCollapsedByScroll.value, isTrue);
  });

  testWidgets('infinite pixels ignored both ways', (t) async {
    final c = await boot(t);
    DockScrollCollapse.onNotification(_scroll(c, 70, double.infinity));
    expect(dockCollapsedByScroll.value, isFalse);
    DockScrollCollapse.onNotification(_scroll(c, 70, 500));
    expect(dockCollapsedByScroll.value, isTrue);
    DockScrollCollapse.onNotification(
      _scroll(c, -70, double.negativeInfinity),
    );
    expect(dockCollapsedByScroll.value, isTrue);
    DockScrollCollapse.onNotification(_scroll(c, -70, 500));
    expect(dockCollapsedByScroll.value, isFalse);
  });

  testWidgets('NaN pixels does not reset partial accumulation', (t) async {
    final c = await boot(t);
    DockScrollCollapse.onNotification(_scroll(c, 50, 500));
    DockScrollCollapse.onNotification(_scroll(c, 70, double.nan));
    DockScrollCollapse.onNotification(_scroll(c, 20, 500));
    expect(dockCollapsedByScroll.value, isTrue);
  });
}
