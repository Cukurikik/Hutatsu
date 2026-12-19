import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/dock_form.dart';

void main() {
  group('dockFormFor', () {
    test('phone, even sideways, stays phone', () {
      expect(
        dockFormFor(size: const Size(400, 800), isTv: false),
        DockForm.phone,
      );
      expect(
        dockFormFor(size: const Size(800, 400), isTv: false),
        DockForm.phone,
      );
    });

    test('tablet portrait and landscape are tablet', () {
      expect(
        dockFormFor(size: const Size(800, 1280), isTv: false),
        DockForm.tablet,
      );
      expect(
        dockFormFor(size: const Size(1280, 800), isTv: false),
        DockForm.tablet,
      );
      expect(
        dockFormFor(size: const Size(600, 900), isTv: false),
        DockForm.tablet,
      );
      expect(
        dockFormFor(size: const Size(599, 900), isTv: false),
        DockForm.phone,
      );
    });

    test('TV wins over size', () {
      expect(
        dockFormFor(size: const Size(1920, 1080), isTv: true),
        DockForm.tv,
      );
      expect(dockFormFor(size: const Size(400, 800), isTv: true), DockForm.tv);
    });
  });

  group('form metrics are distinct', () {
    test('labels grow phone < tablet < tv and only phone folds', () {
      expect(DockForm.phone.labelFontSize, 10);
      expect(DockForm.tablet.labelFontSize, 12);
      expect(DockForm.tv.labelFontSize, 16);
      expect(DockForm.phone.collapsesOnScroll, isTrue);
      expect(DockForm.tablet.collapsesOnScroll, isFalse);
      expect(DockForm.tv.collapsesOnScroll, isFalse);
      expect(DockForm.tablet.labelsAlwaysVisible, isTrue);
      expect(DockForm.tv.labelsAlwaysVisible, isTrue);
    });

    test('tablet capsule wider than old 520, tv rail widths set', () {
      expect(DockForm.tablet.dockMaxWidth, 640);
      expect(DockForm.phone.dockMaxWidth, double.infinity);
      expect(DockForm.tv.railCollapsedWidth, 74);
      expect(DockForm.tv.railExpandedWidth, 224);
      expect(DockForm.phone.railCollapsedWidth, 0);
      expect(DockForm.tablet.railExpandedWidth, 0);
    });
  });

  group('dockBadgeLabel', () {
    test('hidden at zero, capped past two digits', () {
      expect(dockBadgeLabel(0), isNull);
      expect(dockBadgeLabel(-3), isNull);
      expect(dockBadgeLabel(1), '1');
      expect(dockBadgeLabel(99), '99');
      expect(dockBadgeLabel(100), '99+');
      expect(dockBadgeLabel(5000), '99+');
    });
  });

  testWidgets('badge widget hides at zero, shows capped count', (
    tester,
  ) async {
    Future<void> pump(int count) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: DockBadgeIcon(
              count: count,
              child: const Icon(Icons.download_rounded),
            ),
          ),
        ),
      ),
    );
    await pump(0);
    expect(find.byKey(const ValueKey('dockBadge')), findsNothing);
    await pump(3);
    expect(find.byKey(const ValueKey('dockBadge')), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await pump(250);
    expect(find.text('99+'), findsOneWidget);
  });
}
