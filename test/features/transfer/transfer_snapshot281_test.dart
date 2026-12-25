// Siklus281: baris identitas watch_history/
// read_history dengan field String hadir non-null
// tapi junk dulu tereksport lalu dibersihkan
// diam-diam di payload (field dibuang) sehingga
// riwayat rusak berpindah tampak sah; produsen
// watch_history/read_history hanya menulis
// String/null untuk field ini. coverHeaders ambigu tidak dinilai;
// malId junk dinilai siklus282; null/absen utuh.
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
  test('pin281 watch_history string junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1', 'showTitle': 'A', 'cover': 'https://example.com/c.jpg', 'thumbnail': null, 'showUrl': 'https://example.com/1', 'category': 'sub', 'episodeId': 'e1', 'episodeUrl': 'https://example.com/e1', 'positionMs': 5000, 'durationMs': 60000, 'updatedAt': 1000});
    await box.put('junkmeta', {'page': 1});
    expect(snap().history.length, 1);
    for (final junk in <Map<String, dynamic>>[
      {'showTitle': 123}, {'cover': 42}, {'thumbnail': ['x']},
      {'showUrl': 42}, {'category': 7}, {'episodeId': 1},
      {'episodeUrl': false},
    ]) {
      await box.put('s::2', {'sourceId': 's', 'showId': '2', 'showTitle': 'B', ...junk});
      expect(snap, throwsA(isA<TransferException>()), reason: '$junk');
      await box.delete('s::2');
    }
    expect(snap().history.length, 1);
  });
  test('pin281 read_history string junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox('read_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1', 'showUrl': 'https://example.com/1', 'title': 'A', 'cover': null, 'chapterId': 'c1', 'chapterUrl': 'https://example.com/c1', 'type': 'manga', 'pos': 5, 'total': 10, 'updatedMs': 1000});
    expect(snap().readHistory.length, 1);
    for (final junk in <Map<String, dynamic>>[
      {'showUrl': 42}, {'title': 123}, {'cover': 42},
      {'chapterId': 1}, {'chapterUrl': ['x']}, {'type': 7},
    ]) {
      await box.put('s::2', {'sourceId': 's', 'showId': '2', 'title': 'B', ...junk});
      expect(snap, throwsA(isA<TransferException>()), reason: '$junk');
      await box.delete('s::2');
    }
    expect(snap().readHistory.length, 1);
  });
  test('pin281 history null absen ambigu bertahan', () async {
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'showTitle': null, 'cover': null});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'title': null, 'cover': null});
    expect(snap().history.length, 1);
    expect(snap().readHistory.length, 1);
  });
}
