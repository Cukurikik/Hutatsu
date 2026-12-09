// Ronde 4: HutatsuApp listeners/sync extracted into controllers.
// Unit tests for HutatsuAppLifecycleController in isolation: a spy sync
// controller records the resume work, no widget needed.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/app_lifecycle_controller.dart';
import 'package:hutatsu/core/boot/app_sync_controller.dart';
import 'package:hutatsu/core/network/network_status.dart';

class _SpySyncController extends HutatsuAppSyncController {
  final calls = <String>[];

  @override
  void syncOnResume() => calls.add('syncOnResume');

  @override
  Future<void> checkSubscriptions({bool syncCloudStream = false}) async =>
      calls.add('checkSubscriptions sync=$syncCloudStream');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _SpySyncController sync;
  late HutatsuAppLifecycleController controller;

  setUp(() {
    // No real network in tests: the resume timer refreshes NetworkStatus.
    NetworkStatus.probe = () async => true;
    NetworkStatus.confirmDelay = Duration.zero;
    sync = _SpySyncController();
    controller = HutatsuAppLifecycleController(
      sync: sync,
      resumeDelay: Duration.zero,
    );
  });

  tearDown(() {
    controller.dispose();
    NetworkStatus.online.value = null;
  });

  Future<void> settle() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  test('resume schedules sync + subscription check after the delay', () async {
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(sync.calls, isEmpty); // nothing runs synchronously
    await settle();
    expect(sync.calls, ['syncOnResume', 'checkSubscriptions sync=false']);
  });

  test('a second resume re-arms the timer instead of stacking work', () async {
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await settle();
    expect(sync.calls, ['syncOnResume', 'checkSubscriptions sync=false']);
  });

  test('paused and detached do not schedule resume work', () async {
    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    controller.didChangeAppLifecycleState(AppLifecycleState.detached);
    await settle();
    expect(sync.calls, isEmpty);
  });

  test('dispose cancels pending resume work', () async {
    final slow = HutatsuAppLifecycleController(
      sync: sync,
      resumeDelay: const Duration(seconds: 30),
    );
    slow.didChangeAppLifecycleState(AppLifecycleState.resumed);
    slow.dispose();
    await settle();
    expect(sync.calls, isEmpty);
  });

  test('resume still works with no AuthCubit or Discord registered', () async {
    // No sl registrations at all in this file: every branch must no-op
    // instead of throwing on a missing singleton.
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await settle();
    expect(sync.calls, ['syncOnResume', 'checkSubscriptions sync=false']);
  });
}
