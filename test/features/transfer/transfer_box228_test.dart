import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('pin228 snapshot reads my_list opened as Object?', () async {
    final box = await Hive.openBox<Object?>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'Row'});
    final snap = TransferHiveStore().snapshot(
      profile: const {'id': 'default', 'name': 'Home'},
    );
    expect(snap.myList.length, 1);
    expect(snap.myList.single['title'], 'Row');
  });

  test('pin228 snapshot reads watch_history opened as Object', () async {
    final box = await Hive.openBox<Object>('watch_history');
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'title': 'Hist'});
    final snap = TransferHiveStore().snapshot(
      profile: const {'id': 'default', 'name': 'Home'},
    );
    expect(snap.history.length, 1);
    expect(snap.history.single['title'], 'Hist');
  });

  // Siklus247: inert-kosong diganti fail-closed; box asing
  // utuh dan box tertutup tetap tidak dibuka ulang.
  test('pin228 foreign int box fail-closed, closed box not reopened',
      () async {
    final box = await Hive.openBox<int>('my_list');
    await box.put('s::1', 7);
    expect(
      () => TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
      ),
      throwsA(isA<TransferException>()),
    );
    expect(box.get('s::1'), 7);
    expect(Hive.isBoxOpen('read_history'), isFalse);
  });
}
