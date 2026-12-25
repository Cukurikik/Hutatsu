// Siklus278: baris identitas watch_history/
// read_history dengan field numerik hadir tapi
// junk (positionMs/durationMs/updatedAt dan
// pos/total/updatedMs non-int/negatif/pecahan,
// episodeNumber/chapterNumber non-num/negatif)
// dulu tereksport lalu dibersihkan diam-diam di
// payload (field dibuang/di-clamp 0) sehingga
// riwayat rusak berpindah tampak sah; produsen
// watch_history/read_history hanya menulis
// int >= 0 + episode/chapter num >= 0.
// Fail-closed yang sama seperti read_positions
// siklus277; baris sah + metadata tanpa field
// numerik tidak disentuh.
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
  test('pin278 watch_history numerik junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1', 'positionMs': 5000, 'durationMs': 60000, 'episodeNumber': 1.5, 'updatedAt': 1000});
    await box.put('junkmeta', {'page': 1});
    expect(snap().history.length, 1);
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'positionMs': 'x', 'durationMs': 60000});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::2')['positionMs'], 'x');
    await box.delete('s::2');
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'durationMs': -1});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::2');
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'episodeNumber': -3});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::2');
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'updatedAt': 1.5});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::2');
    expect(snap().history.length, 1);
  });
  test('pin278 read_history numerik junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox('read_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1', 'pos': 5, 'total': 10, 'chapterNumber': 2.5, 'updatedMs': 1000});
    expect(snap().readHistory.length, 1);
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'pos': 'x', 'total': 10});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::2');
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'total': -1});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::2');
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'chapterNumber': 'x'});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::2');
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'updatedMs': -5});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::2');
    expect(snap().readHistory.length, 1);
  });
}
