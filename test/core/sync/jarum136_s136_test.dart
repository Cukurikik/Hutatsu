// jarum136: numerik non-finite tersimpan sync tidak boleh throw
// dan mengabort HiveSyncStateStore.load() utuh. Cursor/last_sync
// adalah nilai Hive mentah (save menulis int); nilai double
// non-finite asing/korup degradasi sama seperti absen/mistyped.
// Entri queue/mirror korup non-finite -> null seperti mistyped.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  group('jarum136 non-finite tersimpan sync tidak throw', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('jarum136');
      Hive.init(dir.path);
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('cursor/last_sync Hive non-finite degradasi 0/null', () async {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      for (final bad in [
        double.infinity,
        double.negativeInfinity,
        double.nan,
      ]) {
        await box.put('user-1:cursor', bad);
        await box.put('user-1:last_sync', bad);
        final state = await HiveSyncStateStore().load('user-1');
        expect(state.cursor, 0, reason: 'bad=$bad');
        expect(state.lastSyncAtMs, isNull, reason: 'bad=$bad');
      }
      await box.put('user-1:cursor', 42);
      await box.put('user-1:last_sync', 123456);
      final ok = await HiveSyncStateStore().load('user-1');
      expect(ok.cursor, 42);
      expect(ok.lastSyncAtMs, 123456);
    });

    test('SyncMutation/SyncMirrorItem non-finite -> null, sah utuh', () {
      Map<String, Object?> mutation() => {
            'id': 'mut-1',
            'collection': 'mylist',
            'item_id': 'item-1',
            'base_version': 7,
            'payload': {'title': 'Local'},
            'deleted': false,
            'enqueued_at_ms': 123456,
            'attempted': false,
          };
      Map<String, Object?> mirror() => {
            'collection': 'mylist',
            'item_id': 'item-1',
            'payload': {'title': 'Server'},
            'version': 7,
            'server_seq': 42,
            'deleted': false,
          };
      for (final bad in [
        double.infinity,
        double.negativeInfinity,
        double.nan,
      ]) {
        expect(
          SyncMutation.fromJson({...mutation(), 'base_version': bad}),
          isNull,
          reason: 'base bad=$bad',
        );
        expect(
          SyncMutation.fromJson({...mutation(), 'enqueued_at_ms': bad}),
          isNull,
          reason: 'enqueued bad=$bad',
        );
        expect(
          SyncMirrorItem.fromJson({...mirror(), 'version': bad}),
          isNull,
          reason: 'version bad=$bad',
        );
        expect(
          SyncMirrorItem.fromJson({...mirror(), 'server_seq': bad}),
          isNull,
          reason: 'seq bad=$bad',
        );
      }
      final m = SyncMutation.fromJson({
        ...mutation(),
        'base_version': 7.9,
        'enqueued_at_ms': 123456.0,
      });
      expect(m!.baseVersion, 7);
      expect(m.enqueuedAtMs, 123456);
      final i = SyncMirrorItem.fromJson({
        ...mirror(),
        'version': 7.9,
        'server_seq': 42.0,
      });
      expect(i!.version, 7);
      expect(i.serverSeq, 42);
    });
  });
}
