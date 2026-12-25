// Siklus256: nav tabs duplikat/>5/kosong dulu lolos
// snapshot lalu didedupe/dipotong/dibuang payload
// diam-diam; fail-closed yang sama seperti enum254/
// rentang255, tabs sah bertahan persis.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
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

  TransferSnapshot snap() => TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
      );

  test('pin256 tabs duplikat dan kosong fail-closed', () async {
    final box = await Hive.openBox('nav_prefs');
    await box.put('tabs', ['home', 'search', 'home']);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('tabs'), ['home', 'search', 'home']);
    await box.put('tabs', <String>[]);
    expect(snap, throwsA(isA<TransferException>()));
    await box.put('tabs', ['home', 'search']);
    expect(snap().settings['nav_prefs']?['tabs'], ['home', 'search']);
  });

  test('pin256 tabs lebih dari lima fail-closed lima sah', () async {
    final box = await Hive.openBox('nav_prefs');
    await box.put('tabs', [
      'home',
      'myList',
      'downloads',
      'history',
      'sources',
      'search',
    ]);
    expect(snap, throwsA(isA<TransferException>()));
    await box.put('tabs', [
      'home',
      'myList',
      'downloads',
      'history',
      'sources',
    ]);
    expect(snap().settings['nav_prefs']?['tabs'], [
      'home',
      'myList',
      'downloads',
      'history',
      'sources',
    ]);
  });
}
