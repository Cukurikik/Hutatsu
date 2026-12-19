import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/background/index_retry_os_scheduler.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_retry.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

class _FakeBridge implements IndexRetryOsBridge {
  final List<IndexRetryOsPlan> scheduled = [];
  int cancels = 0;
  IndexRetryOsDue? due;
  bool scheduleResult = true;

  @override
  Future<bool> schedule(IndexRetryOsPlan plan) async {
    scheduled.add(plan);
    return scheduleResult;
  }

  @override
  Future<bool> cancel() async {
    cancels++;
    return true;
  }

  @override
  Future<IndexRetryOsDue?> takeDue() async {
    final value = due;
    due = null;
    return value;
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 19, 12);
  const adultGate = IndexRetryOsGate(
    identityLoaded: true,
    isKids: false,
    isIncognito: false,
  );

  IndexRetryDurableRecord record({
    int attempt = 2,
    Duration inFuture = const Duration(hours: 2),
    bool exhausted = false,
  }) => IndexRetryDurableRecord(
    nextAttempt: exhausted ? 0 : attempt,
    retryAt: now.add(inFuture),
    exhausted: exhausted,
  );

  group('record persisten', () {
    test('encode/decode roundtrip tanpa data pengguna', () {
      final value = record();
      final decoded = IndexRetryDurableRecord.tryDecode(
        value.encode(),
        now: now,
      );
      expect(decoded, value);
      expect(value.encode(), isNot(contains('http')));
    });

    test('record rusak ditolak, bukan ditebak', () {
      for (final raw in [
        null,
        '',
        'bukan json',
        '{"v":2,"attempt":1,"retryAtMs":1766145600000,"exhausted":false}',
        '{"v":1,"attempt":99,"retryAtMs":1766145600000,"exhausted":false}',
        '{"v":1,"attempt":0,"retryAtMs":1766145600000,"exhausted":false}',
        '{"v":1,"attempt":1,"retryAtMs":"besok","exhausted":false}',
        '{"v":1,"attempt":1,"retryAtMs":123,"exhausted":false}',
      ]) {
        expect(
          IndexRetryDurableRecord.tryDecode(raw, now: now),
          isNull,
          reason: '$raw',
        );
      }
    });

    test('retryAt raksasa dijepit cap 7 hari', () {
      final decoded = IndexRetryDurableRecord.tryDecode(
        record(inFuture: const Duration(days: 365)).encode(),
        now: now,
      );
      expect(decoded!.retryAt, now.add(indexRetryOsMaxDelay));
    });

    test('store berkas atomik + baca ulang', () async {
      final dir = await Directory.systemTemp.createTemp('b4');
      addTearDown(() => dir.delete(recursive: true));
      final store = FileIndexRetryDurableStore(
        directoryProvider: () async => dir,
      );
      expect(await store.read(now: now), isNull);
      await store.write(record());
      expect(await store.read(now: now), record());
      await store.clear();
      expect(await store.read(now: now), isNull);
    });
  });

  group('planner kontrak OS', () {
    test('android dewasa: schedule unik + constraint', () {
      final plan = planIndexRetryOs(
        record: record(),
        capability: IndexRetryOsCapability.androidWorkManager,
        gate: adultGate,
        now: now,
      );
      expect(plan.decision, IndexRetryOsDecision.scheduleOs);
      expect(plan.uniqueName, indexRetryOsUniqueName);
      expect(plan.earliestDelay, const Duration(hours: 2));
      expect(plan.requiresNetwork, isTrue);
      expect(plan.requiresBatteryNotLow, isTrue);
    });

    test('retryAt lewat: delay minimum anti-stampede', () {
      final plan = planIndexRetryOs(
        record: record(inFuture: const Duration(hours: -5)),
        capability: IndexRetryOsCapability.iosBgTask,
        gate: adultGate,
        now: now,
      );
      expect(plan.earliestDelay, indexRetryOsMinDelay);
    });

    test('Kids/incognito/identitas: batalkan OS', () {
      for (final gate in [
        const IndexRetryOsGate(
          identityLoaded: true,
          isKids: true,
          isIncognito: false,
        ),
        const IndexRetryOsGate(
          identityLoaded: true,
          isKids: false,
          isIncognito: true,
        ),
        const IndexRetryOsGate.blocked(),
      ]) {
        final plan = planIndexRetryOs(
          record: record(),
          capability: IndexRetryOsCapability.androidWorkManager,
          gate: gate,
          now: now,
        );
        expect(
          plan.decision,
          IndexRetryOsDecision.holdGateCancelOs,
        );
      }
    });

    test('exhausted/clear/in-process jujur', () {
      expect(
        planIndexRetryOs(
          record: record(exhausted: true),
          capability: IndexRetryOsCapability.androidWorkManager,
          gate: adultGate,
          now: now,
        ).decision,
        IndexRetryOsDecision.exhaustedKeepCooldown,
      );
      expect(
        planIndexRetryOs(
          record: null,
          capability: IndexRetryOsCapability.androidWorkManager,
          gate: adultGate,
          now: now,
        ).decision,
        IndexRetryOsDecision.clearAll,
      );
      expect(
        planIndexRetryOs(
          record: record(),
          capability: IndexRetryOsCapability.inProcessOnly,
          gate: adultGate,
          now: now,
        ).decision,
        IndexRetryOsDecision.inProcessOnly,
      );
    });

    test('kemampuan platform: tvOS tidak dijanjikan BGTask', () {
      expect(
        indexRetryOsCapabilityFor(const PlatformInfo.android()),
        IndexRetryOsCapability.androidWorkManager,
      );
      expect(
        indexRetryOsCapabilityFor(const PlatformInfo.ios()),
        IndexRetryOsCapability.iosBgTask,
      );
      expect(
        indexRetryOsCapabilityFor(
          const PlatformInfo.ios(),
          isTv: true,
        ),
        IndexRetryOsCapability.inProcessOnly,
      );
      expect(
        indexRetryOsCapabilityFor(const PlatformInfo.linux()),
        IndexRetryOsCapability.inProcessOnly,
      );
    });
  });

  group('scheduler + lapis persisten/OS', () {
    HutatsuPluginIndexRetryScheduler scheduler({
      required _FakeBridge bridge,
      required MemoryIndexRetryDurableStore store,
      IndexRetryOsGate gate = adultGate,
      List<Duration>? delays,
    }) {
      return HutatsuPluginIndexRetryScheduler(
        retry: (_) async => const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
        ),
        now: () => now,
        timerFactory: (delay, fire) {
          delays?.add(delay);
          return HutatsuPluginIndexRetryTimer(() {});
        },
        osBridge: bridge,
        durableStore: store,
        osCapability: IndexRetryOsCapability.androidWorkManager,
        osGateProvider: () => gate,
      );
    }

    Future<void> flush() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('gagal: record persisten + kerja OS terjadwal', () async {
      final bridge = _FakeBridge();
      final store = MemoryIndexRetryDurableStore();
      final s = scheduler(bridge: bridge, store: store);
      s.observe(
        HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.rateLimited,
          retryAt: now.add(const Duration(hours: 1)),
        ),
        attempt: 0,
      );
      await flush();
      expect(store.record?.nextAttempt, 1);
      expect(bridge.scheduled, hasLength(1));
      expect(s.state.osScheduled, isTrue);
      s.dispose();
    });

    test('sukses: record dihapus + kerja OS dibatalkan', () async {
      final bridge = _FakeBridge();
      final store = MemoryIndexRetryDurableStore();
      final s = scheduler(bridge: bridge, store: store);
      s.observe(
        HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.networkFailed,
          retryAt: now.add(const Duration(minutes: 5)),
        ),
        attempt: 0,
      );
      await flush();
      s.observe(
        const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
        ),
        attempt: 1,
      );
      await flush();
      expect(store.record, isNull);
      expect(bridge.cancels, greaterThan(0));
      expect(s.state.osScheduled, isFalse);
      s.dispose();
    });

    test('gate Kids: nol kerja OS, cooldown tetap persisten',
        () async {
      final bridge = _FakeBridge();
      final store = MemoryIndexRetryDurableStore();
      final s = scheduler(
        bridge: bridge,
        store: store,
        gate: const IndexRetryOsGate(
          identityLoaded: true,
          isKids: true,
          isIncognito: false,
        ),
      );
      s.observe(
        HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.rateLimited,
          retryAt: now.add(const Duration(hours: 1)),
        ),
        attempt: 0,
      );
      await flush();
      expect(bridge.scheduled, isEmpty);
      expect(bridge.cancels, greaterThan(0));
      expect(store.record?.nextAttempt, 1);
      expect(s.state.osScheduled, isFalse);
      s.dispose();
    });

    test('OS menolak: osScheduled jujur false, timer tetap',
        () async {
      final bridge = _FakeBridge()..scheduleResult = false;
      final store = MemoryIndexRetryDurableStore();
      final delays = <Duration>[];
      final s = scheduler(
        bridge: bridge,
        store: store,
        delays: delays,
      );
      s.observe(
        HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.networkFailed,
          retryAt: now.add(const Duration(minutes: 5)),
        ),
        attempt: 0,
      );
      await flush();
      expect(s.state.osScheduled, isFalse);
      expect(delays, hasLength(1));
      expect(store.record, isNotNull);
      s.dispose();
    });

    test('restore sesudah kill: cooldown + attempt pulih',
        () async {
      final bridge = _FakeBridge()
        ..due = IndexRetryOsDue(attempt: 3, at: now);
      final store = MemoryIndexRetryDurableStore()
        ..record = record(attempt: 3);
      final delays = <Duration>[];
      final s = scheduler(
        bridge: bridge,
        store: store,
        delays: delays,
      );
      await s.restore();
      await flush();
      expect(s.state.phase, HutatsuPluginIndexRetryPhase.scheduled);
      expect(s.state.nextAttempt, 3);
      expect(s.cooldownResult(), isNotNull);
      expect(bridge.due, isNull, reason: 'tanda due dikonsumsi');
      expect(bridge.scheduled, hasLength(1));
      s.dispose();
    });

    test('restore exhausted: cooldown tanpa timer/OS', () async {
      final bridge = _FakeBridge();
      final store = MemoryIndexRetryDurableStore()
        ..record = record(exhausted: true);
      final delays = <Duration>[];
      final s = scheduler(
        bridge: bridge,
        store: store,
        delays: delays,
      );
      await s.restore();
      await flush();
      expect(s.state.phase, HutatsuPluginIndexRetryPhase.exhausted);
      expect(s.cooldownResult(), isNotNull);
      expect(delays, isEmpty);
      expect(bridge.scheduled, isEmpty);
      s.dispose();
    });

    test('restore kalah dari muat manual yang sudah jalan',
        () async {
      final bridge = _FakeBridge();
      final store = MemoryIndexRetryDurableStore()
        ..record = record(attempt: 3);
      final s = scheduler(bridge: bridge, store: store);
      s.observe(
        const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
        ),
        attempt: 0,
      );
      await s.restore();
      await flush();
      expect(s.state.phase, HutatsuPluginIndexRetryPhase.idle);
      s.dispose();
    });

    test('purge: OS dibatalkan, cooldown persisten tetap',
        () async {
      final bridge = _FakeBridge();
      final store = MemoryIndexRetryDurableStore();
      final s = scheduler(bridge: bridge, store: store);
      s.observe(
        HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.rateLimited,
          retryAt: now.add(const Duration(hours: 1)),
        ),
        attempt: 0,
      );
      await flush();
      final cancelsBefore = bridge.cancels;
      s.purge();
      await flush();
      expect(bridge.cancels, greaterThan(cancelsBefore));
      expect(store.record?.nextAttempt, 1);
      expect(s.state.osScheduled, isFalse);
      s.dispose();
    });
  });
}
