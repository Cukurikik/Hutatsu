// Siklus245: journal transfer box asing/bertipelain fail-closed
// TransferException, box asing utuh, recover inert, journal sah terbaca.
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

  test('pin245 journal int asing fail-closed utuh recover inert', () async {
    final box = await Hive.openBox<int>('transfer_journal');
    await box.put('applied:x', 7);
    final store = TransferHiveStore();
    await expectLater(
      store.alreadyApplied('x'),
      throwsA(isA<TransferException>()),
    );
    expect(await store.recoverPending(), isNull);
    expect(box.get('applied:x'), 7);
    expect(box.length, 1);
  });

  test('pin245 journal String bertipelain fail-closed utuh', () async {
    final box = await Hive.openBox<String>('transfer_journal');
    await box.put('applied:x', 'yes');
    final store = TransferHiveStore();
    await expectLater(
      store.alreadyApplied('x'),
      throwsA(isA<TransferException>()),
    );
    expect(await store.recoverPending(), isNull);
    expect(box.get('applied:x'), 'yes');
    expect(box.length, 1);
  });

  test('pin245 journal Object? sah terbaca', () async {
    final box = await Hive.openBox<Object?>('transfer_journal');
    await box.put('applied:x', true);
    final store = TransferHiveStore();
    expect(await store.alreadyApplied('x'), isTrue);
    expect(await store.alreadyApplied('y'), isFalse);
  });
}
