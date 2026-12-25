// Siklus276: baris Map identitas sah _ownedRows
// bucket non-default bawah remainder namespace
// profil p: tanpa :: (p:a::p:xyz) dulu ikut
// tereksport diam-diam, padahal p: namespace
// scope profil lain/orphan: bucket default
// menahannya lewat profileOwnsKey dan _ownedKeyed
// menahan legacyKey p: persis sama; junk dan
// identitas-invalid bentuk sama juga tertahan.
// Baris sah + legacy tanpa prefix bertahan,
// box utuh tanpa reopen.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp(); Hive.init(dir.path); });
  tearDown(() async { await Hive.deleteFromDisk(); if (dir.existsSync()) await dir.delete(recursive: true); });
  TransferSnapshot snap() => TransferHiveStore().snapshot(profile: const {'id': 'a', 'name': 'A'});
  test('pin276 my_list Map sah remainder p tertahan sah bertahan', () async {
    final box = await Hive.openBox('my_list');
    await box.put('p:a::s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('p:a::legacy1', {'sourceId': 's', 'id': '9', 'title': 'L'});
    await box.put('p:a::p:xyz', {'sourceId': 's', 'id': '2', 'title': 'B'});
    expect(snap().myList.length, 2);
    expect(box.get('p:a::p:xyz'), {'sourceId': 's', 'id': '2', 'title': 'B'});
  });
  test('pin276 watch_history Map sah remainder p tertahan', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('p:a::s::1', {'sourceId': 's', 'showId': '1'});
    await box.put('p:a::p:xyz', {'sourceId': 's', 'showId': '2'});
    expect(snap().history.length, 1);
    expect(box.get('p:a::p:xyz'), {'sourceId': 's', 'showId': '2'});
  });
}
