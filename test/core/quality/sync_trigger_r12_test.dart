import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gate audit R12 (pemicu sync): wiring pemicu tidak boleh hilang
/// diam-diam — perilaku controller/transport diuji di
/// test/core/sync/, gate ini memin titik pasangnya di produksi.
String read(String path) => File(path).readAsStringSync();

void main() {
  test('connectivity stream produksi terpasang ke gerbang', () {
    final gate = read('lib/core/network/connectivity_gate.dart');
    expect(gate, contains('onConnectivityChanged'));
    expect(gate, contains('Stream<ConnectivityVerdict> get changes'));
  });

  test('DI mendaftarkan dan menyalakan pemicu sync', () {
    final injector = read('lib/core/di/injector.dart');
    expect(injector, contains('SyncTriggerController('));
    expect(injector, contains('registerSingleton<SyncTriggerController>'));
    expect(injector, contains('syncTrigger.start()'));
    // Gate pemicu = gate engine yang sama (incognito/guest/lease
    // tidak punya jalur kedua yang bisa menyimpang).
    // Rotasi RB3 vc23895: gate/syncNow lewat engine hidup
    // (liveSyncEngineOrNull) + fallback signInRequired fail-closed.
    expect(injector, contains('liveSyncEngineOrNull(syncEngine)?.gateBlock'));
    expect(injector, contains('SyncGateBlock.signInRequired'));
    expect(injector, contains('return live.syncNow();'));
  });

  test('resume aplikasi memicu flush engine ter-debounce', () {
    final controller = read('lib/core/boot/app_sync_controller.dart');
    // Resume lewat callback konstruktor ke pemicu aktif, bukan
    // lookup GetIt baru di jalur boot (ratchet DI).
    expect(controller, contains('_onResumeSync();'));
    expect(controller, contains('SyncTriggerController.resumeActive'));
    final trigger = read('lib/core/sync/sync_trigger.dart');
    expect(trigger, contains('static void resumeActive()'));
  });

  test('429 menghormati Retry-After, bukan hardcoded 30 detik', () {
    final transport = read('lib/core/sync/sync_transport.dart');
    expect(transport, contains("response.headers['retry-after']"));
    expect(transport, contains('parseRetryAfter('));
    expect(
      transport,
      isNot(contains('retryAfter: Duration(seconds: 30)')),
    );
  });

  test('gate dibaca sebelum engine dipanggil di pemicu', () {
    final trigger = read('lib/core/sync/sync_trigger.dart');
    final gateAt = trigger.indexOf('if (_gateBlock() != null) return;');
    final flushAt = trigger.indexOf('await _syncNow();');
    expect(gateAt, greaterThanOrEqualTo(0));
    expect(flushAt, greaterThan(gateAt));
  });
}
