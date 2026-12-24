// S122 jarum122: device_id persisten spasi/>128 dari box
// diterima persistedDeviceId, tapi lease remote menolak
// bentuk itu invalid_request permanen — sync lease tidak
// pernah self-heal. Bentuk rusak regenerasi pola jarum
// sebelumnya; id sah utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_lease.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum122');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('jarum122: device_id rusak regenerasi, sah utuh', () async {
    final box = await Hive.openBox('cloud_sync_v1');
    for (final bad in ['   ', ' dev-abc ', 'x' * 129]) {
      await box.put('device_id', bad);
      final id = await ProfileSyncLeaseGate.persistedDeviceId();
      expect(id.trim(), isNotEmpty);
      expect(id, id.trim());
      expect(id.length, lessThanOrEqualTo(128));
      expect(box.get('device_id'), id);
    }
    await box.put('device_id', 'dev-sah-123');
    expect(
      await ProfileSyncLeaseGate.persistedDeviceId(),
      'dev-sah-123',
    );
  });
}
