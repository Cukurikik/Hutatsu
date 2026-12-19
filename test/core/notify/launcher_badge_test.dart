import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/launcher_badge.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Launcher badge wiring (audit skills B2): the number is the unseen
/// total behind the in-app bell, capped, and the gate is total and
/// fail-closed — a closed gate clears the badge whole, never shows a
/// reduced "safe" remainder.
void main() {
  const open = LauncherBadgeGate(supported: true, identityLoaded: true);
  const adultOpen = LauncherBadgeGate(
    supported: true,
    identityLoaded: true,
    adultContentEnabled: true,
  );

  group('resolveLauncherBadgeCount', () {
    test('open gate shows the unseen total, capped at 99', () {
      expect(
        resolveLauncherBadgeCount(
          open,
          (unseenTotal: 3, hasUnseenContentAlert: false),
        ),
        3,
      );
      expect(
        resolveLauncherBadgeCount(
          open,
          (unseenTotal: 250, hasUnseenContentAlert: false),
        ),
        launcherBadgeCap,
      );
      expect(
        resolveLauncherBadgeCount(
          open,
          (unseenTotal: 0, hasUnseenContentAlert: false),
        ),
        0,
      );
      expect(
        resolveLauncherBadgeCount(
          open,
          (unseenTotal: -2, hasUnseenContentAlert: false),
        ),
        0,
      );
    });

    test('unloaded identity, Kids, incognito and unsupported clear', () {
      const summary = (unseenTotal: 5, hasUnseenContentAlert: false);
      expect(resolveLauncherBadgeCount(const LauncherBadgeGate(), summary), 0);
      expect(
        resolveLauncherBadgeCount(
          const LauncherBadgeGate(supported: true),
          summary,
        ),
        0,
        reason: 'identity not loaded yet',
      );
      expect(
        resolveLauncherBadgeCount(
          const LauncherBadgeGate(
            supported: true,
            identityLoaded: true,
            isKids: true,
            adultContentEnabled: true,
          ),
          summary,
        ),
        0,
      );
      expect(
        resolveLauncherBadgeCount(
          const LauncherBadgeGate(
            supported: true,
            identityLoaded: true,
            incognito: true,
            adultContentEnabled: true,
          ),
          summary,
        ),
        0,
      );
      expect(
        resolveLauncherBadgeCount(
          const LauncherBadgeGate(identityLoaded: true),
          summary,
        ),
        0,
        reason: 'TV / unsupported surface resolves to clear',
      );
    });

    test('content alert of unknown adult status clears whole without 18+',
        () {
      const mixed = (unseenTotal: 4, hasUnseenContentAlert: true);
      expect(
        resolveLauncherBadgeCount(open, mixed),
        0,
        reason: 'never a partial safe remainder',
      );
      expect(resolveLauncherBadgeCount(adultOpen, mixed), 4);
    });
  });

  group('LauncherBadgeService', () {
    test('refresh applies, dedupes, and clearNow forces zero', () async {
      final sent = <int>[];
      var total = 2;
      final service = LauncherBadgeService(
        gate: () => open,
        summary: () => (unseenTotal: total, hasUnseenContentAlert: false),
        sender: (count) async => sent.add(count),
      );
      await service.refresh();
      await service.refresh();
      expect(sent, [2], reason: 'unchanged number is not resent');
      total = 3;
      await service.refresh();
      await service.clearNow();
      await service.clearNow();
      expect(sent, [2, 3, 0]);
    });

    test('gate closing mid-session clears on next refresh', () async {
      final sent = <int>[];
      var gate = adultOpen;
      final service = LauncherBadgeService(
        gate: () => gate,
        summary: () => (unseenTotal: 7, hasUnseenContentAlert: true),
        sender: (count) async => sent.add(count),
      );
      await service.refresh();
      gate = open; // 18+ toggled off
      await service.refresh();
      expect(sent, [7, 0]);
    });

    test('clear queued behind an in-flight refresh wins last', () async {
      final sent = <int>[];
      final gateOpen = Completer<void>();
      var first = true;
      final service = LauncherBadgeService(
        gate: () => open,
        summary: () => (unseenTotal: 9, hasUnseenContentAlert: false),
        sender: (count) async {
          if (first) {
            first = false;
            await gateOpen.future;
          }
          sent.add(count);
        },
      );
      final refresh = service.refresh();
      final clear = service.clearNow();
      gateOpen.complete();
      await Future.wait([refresh, clear]);
      expect(sent, [9, 0], reason: 'serialized: clear lands after refresh');
    });

    test('sender failure is swallowed and retried on next refresh',
        () async {
      final sent = <int>[];
      var fail = true;
      final service = LauncherBadgeService(
        gate: () => open,
        summary: () => (unseenTotal: 1, hasUnseenContentAlert: false),
        sender: (count) async {
          if (fail) throw StateError('launcher unsupported');
          sent.add(count);
        },
      );
      await service.refresh(); // must not throw
      fail = false;
      await service.refresh();
      expect(sent, [1], reason: 'failed apply forgets the signature');
    });

    test('throwing gate or summary fails closed to zero', () async {
      final sent = <int>[];
      final service = LauncherBadgeService(
        gate: () => throw StateError('identity store gone'),
        summary: () => (unseenTotal: 4, hasUnseenContentAlert: false),
        sender: (count) async => sent.add(count),
      );
      await service.refresh();
      expect(sent, [0]);
    });

    test('clearAndRefresh clears before rebuilding', () async {
      final sent = <int>[];
      final service = LauncherBadgeService(
        gate: () => open,
        summary: () => (unseenTotal: 6, hasUnseenContentAlert: false),
        sender: (count) async => sent.add(count),
      );
      await service.refresh();
      await service.clearAndRefresh();
      expect(sent, [6, 0, 6]);
    });
  });

  group('AnnouncementStore.unseenSummary', () {
    late Directory dir;
    late AnnouncementStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('launcher-badge');
      Hive.init(dir.path);
      await AnnouncementStore.init();
      store = AnnouncementStore();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Announcement dev(String id, [String type = 'info']) =>
        Announcement(id: EntityId(id), title: 'T', body: 'B', type: type);

    test('developer announcements are known-safe', () async {
      await store.saveNew(dev('a'), 1);
      await store.saveNew(dev('b', 'warning'), 2);
      await store.saveNew(dev('c', 'update'), 3);
      final summary = store.unseenSummary();
      expect(summary.unseenTotal, 3);
      expect(summary.hasUnseenContentAlert, isFalse);
      expect(summary.unseenTotal, store.unseenCount());
    });

    test('episode, push and unknown types are content alerts', () async {
      await store.saveNew(dev('a'), 1);
      await store.saveNew(
        Announcement(
          id: EntityId('ep:s|u|1'),
          title: 'Show',
          body: 'Episode 1 is out',
          type: 'episode',
          sourceId: SourceId('s'),
          showUrl: ShowUrl('u'),
        ),
        2,
      );
      var summary = store.unseenSummary();
      expect(summary.unseenTotal, 2);
      expect(summary.hasUnseenContentAlert, isTrue);

      await store.markAllSeen();
      summary = store.unseenSummary();
      expect(summary.unseenTotal, 0);
      expect(summary.hasUnseenContentAlert, isFalse);

      await store.saveNew(dev('push_123'), 3);
      await store.saveNew(dev('weird', 'mystery'), 4);
      summary = store.unseenSummary();
      expect(summary.unseenTotal, 2);
      expect(
        summary.hasUnseenContentAlert,
        isTrue,
        reason: 'push content and unknown types are not known-safe',
      );
    });

    test('seen and deleted rows do not count', () async {
      await store.saveNew(dev('a'), 1);
      await store.saveNew(dev('ep:x', 'episode'), 2);
      await store.markSeen(EntityId('ep:x'));
      await store.remove(EntityId('a'));
      final summary = store.unseenSummary();
      expect(summary.unseenTotal, 0);
      expect(summary.hasUnseenContentAlert, isFalse);
    });
  });
}
