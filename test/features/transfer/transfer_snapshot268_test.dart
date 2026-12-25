// Siklus268: baris Map identitas sah bawah kunci
// bucket default segmen-kosong (s::::b / s::c::)
// dulu terlewat diam-diam di cabang mismatch
// _ownedRows sehingga ekspor tampak lengkap
// padahal baris rusak hilang; segmen kosong tak
// pernah source/id sah, fail-closed yang sama
// hanya bucket default mismatch+kosong. Mismatch
// semua-non-kosong, legacy tanpa ::, baris sah utuh.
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
  test('pin268 my_list Map sah kunci segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('legacy1', {'sourceId': 's', 'id': 'legacy1', 'title': 'L'});
    await box.put('x::y::z', {'sourceId': 'x', 'id': 'y', 'title': 'O'});
    await box.put('meta_marker', {'note': 'm'});
    expect(snap().myList.length, 2);
    await box.put('s::::b', {'sourceId': 's', 'id': 'b', 'title': 'B'});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::::b'), {'sourceId': 's', 'id': 'b', 'title': 'B'});
    await box.delete('s::::b');
    await box.put('s::c::', {'sourceId': 's', 'id': 'c', 'title': 'C'});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::c::');
    expect(snap().myList.length, 2);
  });
  test('pin268 watch_history Map sah kunci segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::show1', {'sourceId': 's', 'showId': 'show1'});
    expect(snap().history.length, 1);
    await box.put('::show2', {'sourceId': 's', 'showId': 'show2'});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('::show2');
    expect(snap().history.length, 1);
  });
}
