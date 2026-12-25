import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_lease.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lease178');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed cloud_sync_v1 generates id zero-write', () async {
    final foreign = await Hive.openBox<String>('cloud_sync_v1');
    await foreign.put('k', 'v');
    await expectLater(ProfileSyncLeaseGate.persistedDeviceId(), throwsA(isA<SyncException>()));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(foreign.containsKey('device_id'), isFalse);
  });
  test('Object cloud_sync_v1 stored id read', () async {
    final box = await Hive.openBox<Object>('cloud_sync_v1');
    await box.put('device_id', 'dev-stored');
    expect(await ProfileSyncLeaseGate.persistedDeviceId(), 'dev-stored');
  });
  test('Object? cloud_sync_v1 generated id written', () async {
    final box = await Hive.openBox<Object?>('cloud_sync_v1');
    final id = await ProfileSyncLeaseGate.persistedDeviceId();
    expect(id, startsWith('dev-'));
    expect(box.get('device_id'), id);
  });
  test('mistyped dynamic id regenerated and overwritten', () async {
    final box = await Hive.openBox<dynamic>('cloud_sync_v1');
    await box.put('device_id', 42);
    final id = await ProfileSyncLeaseGate.persistedDeviceId();
    expect(id, startsWith('dev-'));
    expect(box.get('device_id'), id);
    expect(await ProfileSyncLeaseGate.persistedDeviceId(), id);
  });
}
