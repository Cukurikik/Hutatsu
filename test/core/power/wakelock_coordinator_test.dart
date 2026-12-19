import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/power/wakelock_coordinator.dart';

void main() {
  late List<String> calls;
  late WakelockCoordinator coordinator;

  setUp(() {
    calls = <String>[];
    coordinator = WakelockCoordinator(
      enable: () async => calls.add('enable'),
      disable: () async => calls.add('disable'),
    );
  });

  test('pemilik pertama enable, terakhir disable', () async {
    final reader = Object();
    final player = Object();
    coordinator.setWanted(reader, true);
    coordinator.setWanted(player, true);
    expect(coordinator.ownerCount, 2);
    expect(coordinator.held, isTrue);

    // Reader ditutup saat player masih memutar: wakelock TIDAK boleh mati.
    coordinator.release(reader);
    expect(coordinator.held, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['enable']);

    coordinator.release(player);
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['enable', 'disable']);
    expect(coordinator.held, isFalse);
  });

  test('setWanted idempoten dan release tanpa milik aman', () async {
    final owner = Object();
    coordinator.setWanted(owner, true);
    coordinator.setWanted(owner, true);
    coordinator.release(Object());
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['enable']);
    expect(coordinator.ownerCount, 1);

    coordinator.setWanted(owner, false);
    coordinator.setWanted(owner, false);
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['enable', 'disable']);
  });

  test('jeda satu pemilik tidak mematikan pemilik lain', () async {
    final player = Object();
    final reader = Object();
    coordinator.setWanted(player, true);
    coordinator.setWanted(reader, true);
    coordinator.setWanted(player, false); // player jeda
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['enable']);
    expect(coordinator.held, isTrue);
  });

  test('kegagalan platform tidak menjatuhkan pemanggil', () async {
    final failing = WakelockCoordinator(
      enable: () async => throw StateError('channel mati'),
      disable: () async => throw StateError('channel mati'),
    );
    final owner = Object();
    failing.setWanted(owner, true);
    failing.release(owner);
    await Future<void>.delayed(Duration.zero);
    expect(failing.held, isFalse);
  });
}
