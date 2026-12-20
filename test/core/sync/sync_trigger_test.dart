import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/connectivity_gate.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_trigger.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

/// Audit R12: pemicu sync connectivity-kembali + resume ter-debounce.
/// Timer debounce pendek nyata (30 ms) supaya test mengukur perilaku
/// Timer sungguhan, bukan fake clock.
void main() {
  const debounce = Duration(milliseconds: 30);

  late StreamController<ConnectivityVerdict> connectivity;
  late int flushes;
  late SyncGateBlock? block;
  late SyncRunResult result;
  late SyncTriggerController trigger;

  SyncRunResult ok({String? errorCode, SyncGateBlock? block}) =>
      SyncRunResult(
        pushed: 0,
        pulled: 0,
        conflicts: 0,
        pending: 0,
        errorCode: errorCode,
        block: block,
      );

  setUp(() {
    connectivity = StreamController<ConnectivityVerdict>.broadcast();
    flushes = 0;
    block = null;
    result = ok();
    trigger = SyncTriggerController(
      connectivityChanges: connectivity.stream,
      syncNow: () async {
        flushes++;
        return result;
      },
      gateBlock: () => block,
      debounce: debounce,
    )..start();
  });

  tearDown(() async {
    trigger.dispose();
    await connectivity.close();
  });

  Future<void> settle([int ms = 90]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  test('connectivity kembali memicu satu flush ter-debounce', () async {
    connectivity
      ..add(ConnectivityVerdict.noTransport)
      ..add(ConnectivityVerdict.transportPresent)
      // Kedip radio di dalam jendela debounce: tetap satu flush.
      ..add(ConnectivityVerdict.noTransport)
      ..add(ConnectivityVerdict.transportPresent);
    await settle();
    expect(flushes, 1);
  });

  test('tanpa transisi kembali tidak ada flush', () async {
    // Verdict pertama bukan transisi; transport tetap ada bukan
    // "kembali"; transport hilang tidak memicu.
    connectivity
      ..add(ConnectivityVerdict.transportPresent)
      ..add(ConnectivityVerdict.transportPresent)
      ..add(ConnectivityVerdict.noTransport);
    await settle();
    expect(flushes, 0);
  });

  test('unknown sesudah noTransport fail-open memicu flush', () async {
    connectivity
      ..add(ConnectivityVerdict.noTransport)
      ..add(ConnectivityVerdict.unknown);
    await settle();
    expect(flushes, 1);
  });

  test('resume beruntun ter-coalesce jadi satu flush', () async {
    trigger
      ..onResume()
      ..onResume()
      ..onResume();
    await settle();
    expect(flushes, 1);
  });

  test('resume + connectivity berdekatan satu flush', () async {
    connectivity.add(ConnectivityVerdict.noTransport);
    await settle(10);
    trigger.onResume();
    connectivity.add(ConnectivityVerdict.transportPresent);
    await settle();
    expect(flushes, 1);
  });

  test('incognito saat flush memblokir tanpa memanggil engine', () async {
    connectivity.add(ConnectivityVerdict.noTransport);
    await settle(10);
    connectivity.add(ConnectivityVerdict.transportPresent);
    // Incognito menyala di tengah debounce: gate dibaca di titik
    // flush, bukan saat pemicu dijadwalkan.
    block = SyncGateBlock.incognito;
    await settle();
    expect(flushes, 0);
    // Tidak dijadwalkan ulang diam-diam sesudah gate terbuka.
    block = null;
    await settle();
    expect(flushes, 0);
    // Pemicu eksternal berikutnya yang mencoba lagi.
    trigger.onResume();
    await settle();
    expect(flushes, 1);
  });

  test('guest memblokir resume', () async {
    block = SyncGateBlock.guest;
    trigger.onResume();
    await settle();
    expect(flushes, 0);
  });

  test('lease_held tidak di-retry-loop', () async {
    result = ok(errorCode: 'lease_held');
    trigger.onResume();
    await settle(200);
    expect(flushes, 1);
  });

  test('pemicu saat flush berjalan jadi satu flush susulan', () async {
    final gate = Completer<void>();
    var calls = 0;
    final slow = SyncTriggerController(
      connectivityChanges: const Stream<ConnectivityVerdict>.empty(),
      syncNow: () async {
        calls++;
        if (calls == 1) await gate.future;
        return ok();
      },
      gateBlock: () => null,
      debounce: debounce,
    )..start();
    addTearDown(slow.dispose);

    slow.onResume();
    await settle(60);
    expect(calls, 1);
    // Dua pemicu selama flush pertama berjalan: satu susulan.
    slow
      ..onResume()
      ..onResume();
    gate.complete();
    await settle(120);
    expect(calls, 2);
  });

  test('dispose membatalkan flush tertunda dan langganan', () async {
    connectivity.add(ConnectivityVerdict.noTransport);
    await settle(10);
    connectivity.add(ConnectivityVerdict.transportPresent);
    trigger.dispose();
    await settle();
    expect(flushes, 0);
    trigger.onResume();
    await settle();
    expect(flushes, 0);
  });

  test('instance baru mematikan pemicu lama (boot-retry DI)', () async {
    var otherFlushes = 0;
    final other = SyncTriggerController(
      connectivityChanges: const Stream<ConnectivityVerdict>.empty(),
      syncNow: () async {
        otherFlushes++;
        return ok();
      },
      gateBlock: () => null,
      debounce: debounce,
    )..start();
    addTearDown(other.dispose);
    // Pemicu setUp sudah dimatikan oleh start() instance baru.
    trigger.onResume();
    await settle();
    expect(flushes, 0);
    other.onResume();
    await settle();
    expect(otherFlushes, 1);
  });

  test('resumeActive memicu instance aktif, dispose jadi no-op', () async {
    SyncTriggerController.resumeActive();
    await settle();
    expect(flushes, 1);
    trigger.dispose();
    SyncTriggerController.resumeActive();
    await settle();
    expect(flushes, 1);
  });

  test('start kedua tidak menggandakan langganan', () async {
    trigger.start();
    connectivity
      ..add(ConnectivityVerdict.noTransport)
      ..add(ConnectivityVerdict.transportPresent);
    await settle();
    expect(flushes, 1);
  });
}
