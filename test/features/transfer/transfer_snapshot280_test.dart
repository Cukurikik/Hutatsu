// Siklus280: baris identitas my_list dengan field
// String/List hadir non-null tapi junk dulu
// tereksport lalu dibersihkan diam-diam di payload
// (field dibuang) sehingga baris rusak berpindah
// tampak sah; produsen MediaItem.toJson hanya
// menulis String/null + genres List<String>.
// score/releaseYear merge cloud ambigu tidak dinilai.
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
  test('pin280 my_list string list junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A', 'englishTitle': 'B', 'cover': 'https://example.com/c.jpg', 'url': 'https://example.com/1', 'type': 'anime', 'dubBadge': 'SUB', 'imdbId': 'tt1234567', 'savedFrom': 'mal', 'status': 'completed', 'genres': ['Action', 'Drama']});
    await box.put('junkmeta', {'page': 1});
    expect(snap().myList.length, 1);
    for (final junk in <Map<String, dynamic>>[
      {'title': 123}, {'englishTitle': true}, {'cover': 42},
      {'banner': ['x']}, {'url': 42}, {'type': 7},
      {'dubBadge': 1}, {'imdbId': 123}, {'savedFrom': false},
      {'status': 3}, {'genres': 'Action'}, {'genres': ['Action', 7]},
    ]) {
      await box.put('s::2', {'sourceId': 's', 'id': '2', 'title': 'B', ...junk});
      expect(snap, throwsA(isA<TransferException>()), reason: '$junk');
      await box.delete('s::2');
    }
    expect(snap().myList.length, 1);
  });
  test('pin280 my_list null absen score year ambigu bertahan', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A', 'englishTitle': null, 'cover': null, 'genres': <String>[], 'score': 'x', 'releaseYear': '2020'});
    expect(snap().myList.length, 1);
  });
}
