// Siklus274: baris junk _ownedRows (my_list/
// watch_history) bawah namespace identitas h:
// bentuk non-md5 (h:xyz) dan bookmark: dulu
// terlewat diam-diam, padahal produsen library
// hanya menulis source::id + h:<md5> dan
// bookmark: hanya produsen read_positions;
// cabang keyed bentuk sama fail-closed270/272.
// Metadata tanpa prefix + baris sah bertahan.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp(); Hive.init(dir.path); });
  tearDown(() async { await Hive.deleteFromDisk(); if (dir.existsSync()) await dir.delete(recursive: true); });
  TransferSnapshot snap() => TransferHiveStore().snapshot(profile: const {'id': 'default', 'name': 'Home'});
  test('pin274 my_list junk h non-md5 dan bookmark fail-closed', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('meta_marker', {'seed': true});
    expect(snap().myList.length, 1);
    await box.put('h:xyz', 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('h:xyz'), 42);
    await box.delete('h:xyz');
    await box.put('bookmark:xyz', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('bookmark:xyz');
    expect(snap().myList.length, 1);
  });
  test('pin274 watch_history Map identitas-invalid h non-md5 fail-closed', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1'});
    await box.put('h:0123456789abcdef0123456789abcdef', {'sourceId': 's', 'showId': '2'});
    expect(snap().history.length, 2);
    await box.put('h:xyz', {'sourceId': 42, 'showId': ''});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('h:xyz'), {'sourceId': 42, 'showId': ''});
    await box.delete('h:xyz');
    await box.put('bookmark:h:0123456789abcdef0123456789abcdef', {'title': 'B'});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('bookmark:h:0123456789abcdef0123456789abcdef');
    expect(snap().history.length, 2);
  });
}
