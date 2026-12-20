import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/row_skeleton.dart';
import 'package:hutatsu/core/ui/skeleton.dart';
import 'package:hutatsu/core/ui/states.dart';

Widget _host(Widget child, {bool reducedMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reducedMotion),
    child: Scaffold(body: child),
  ),
);

List<Color> _boneColors(WidgetTester tester) => tester
    .widgetList<ColoredBox>(find.byType(ColoredBox))
    .map((b) => b.color).where((c) => c.a > 0)
    .toList();

void main() {
  group('T5 shared skeleton', () {
    testWidgets('pulse animates bone colour over time', (tester) async {
      await tester.pumpWidget(_host(const SkeletonList(rows: 2)));
      final first = _boneColors(tester).first;
      await tester.pump(const Duration(milliseconds: 600));
      final later = _boneColors(tester).first;
      expect(later, isNot(first));
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion: static bones, no ticker churn', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const SkeletonList(rows: 2), reducedMotion: true),
      );
      final first = _boneColors(tester).first;
      await tester.pump(const Duration(milliseconds: 600));
      expect(_boneColors(tester).first, first);
      // A repeating ticker would keep frames scheduled forever.
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('one localised loading label, bones excluded', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(const SkeletonList(rows: 3)));
      expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('SkeletonList rows render without overflow when narrow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(const SkeletonList()));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('RowSkeleton + SkeletonGrid keep their shapes on the '
        'shared pulse', (tester) async {
      await tester.pumpWidget(
        _host(
          const SingleChildScrollView(
            child: Column(children: [RowSkeleton(), SkeletonGrid()]),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SkeletonPulse), findsNWidgets(2));
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('RowSkeleton honours reduced motion too', (tester) async {
      await tester.pumpWidget(
        _host(const RowSkeleton(), reducedMotion: true),
      );
      final first = _boneColors(tester).first;
      await tester.pump(const Duration(milliseconds: 600));
      expect(_boneColors(tester).first, first);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}
