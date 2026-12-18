import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/widget/home_widget_status.dart';

void main() {
  group('HomeWidgetInstalledStatus.fromCount', () {
    test('null and negative are unknown, never zero', () {
      expect(
        HomeWidgetInstalledStatus.fromCount(null).kind,
        HomeWidgetStatusKind.unknown,
      );
      expect(HomeWidgetInstalledStatus.fromCount(null).count, isNull);
      expect(
        HomeWidgetInstalledStatus.fromCount(-1).kind,
        HomeWidgetStatusKind.unknown,
      );
    });

    test('zero is a real installed answer, distinct from unknown', () {
      final status = HomeWidgetInstalledStatus.fromCount(0);
      expect(status.kind, HomeWidgetStatusKind.installed);
      expect(status.count, 0);
      expect(status, isNot(const HomeWidgetInstalledStatus.unknown()));
      expect(status, isNot(const HomeWidgetInstalledStatus.loading()));
    });

    test('positive counts pass through', () {
      expect(HomeWidgetInstalledStatus.fromCount(3).count, 3);
    });
  });

  group('HomeWidgetStatusController', () {
    test('starts loading, refresh applies the count', () async {
      final controller = HomeWidgetStatusController(load: () async => 2);
      addTearDown(controller.dispose);
      expect(controller.status.kind, HomeWidgetStatusKind.loading);
      await controller.refresh();
      expect(
        controller.status,
        const HomeWidgetInstalledStatus.installed(2),
      );
    });

    test('gated/failed loader answers unknown, never zero', () async {
      final gated = HomeWidgetStatusController(load: () async => null);
      addTearDown(gated.dispose);
      await gated.refresh();
      expect(gated.status, const HomeWidgetInstalledStatus.unknown());

      final throwing = HomeWidgetStatusController(
        load: () async => throw StateError('launcher gone'),
      );
      addTearDown(throwing.dispose);
      await throwing.refresh();
      expect(throwing.status, const HomeWidgetInstalledStatus.unknown());
    });

    test('invalidate drops a shown count back to loading', () async {
      final controller = HomeWidgetStatusController(load: () async => 1);
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.status.count, 1);
      controller.invalidate();
      expect(controller.status, const HomeWidgetInstalledStatus.loading());
    });

    test('gate flip during an in-flight check drops the stale '
        'count', () async {
      final gate = Completer<int?>();
      var calls = 0;
      final controller = HomeWidgetStatusController(
        load: () {
          calls++;
          // First check hangs (launcher slow); the post-flip
          // check answers gated-unknown immediately.
          return calls == 1 ? gate.future : Future<int?>.value(null);
        },
      );
      addTearDown(controller.dispose);

      final stale = controller.refresh();
      // Kids/incognito flip while the first check is in flight.
      controller.invalidate();
      await controller.refresh();
      expect(controller.status, const HomeWidgetInstalledStatus.unknown());

      // The pre-flip answer finally lands: it must not
      // overwrite the post-flip unknown with its count.
      gate.complete(5);
      await stale;
      expect(controller.status, const HomeWidgetInstalledStatus.unknown());
    });

    test('only the newest overlapping refresh applies', () async {
      final first = Completer<int?>();
      var calls = 0;
      final controller = HomeWidgetStatusController(
        load: () {
          calls++;
          return calls == 1 ? first.future : Future<int?>.value(1);
        },
      );
      addTearDown(controller.dispose);

      final older = controller.refresh();
      await controller.refresh();
      expect(controller.status.count, 1);
      first.complete(9);
      await older;
      expect(controller.status.count, 1);
    });

    test('dispose drops late answers and stops notifications',
        () async {
      final gate = Completer<int?>();
      var notifications = 0;
      final controller = HomeWidgetStatusController(
        load: () => gate.future,
        onChanged: () => notifications++,
      );
      final pending = controller.refresh();
      controller.dispose();
      gate.complete(4);
      await pending;
      expect(controller.status.kind, HomeWidgetStatusKind.loading);
      expect(notifications, 0);
      // Refresh/invalidate after dispose are inert.
      await controller.refresh();
      controller.invalidate();
      expect(controller.status.kind, HomeWidgetStatusKind.loading);
    });

    test('onChanged fires only on real status changes', () async {
      var count = 1;
      var notifications = 0;
      final controller = HomeWidgetStatusController(
        load: () async => count,
        onChanged: () => notifications++,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      await controller.refresh();
      expect(notifications, 1);
      count = 2;
      await controller.refresh();
      expect(notifications, 2);
    });
  });
}
