// Siklus284: field numerik history di atas max spec
// payload (positionMs/durationMs >604800000,
// episodeNumber/chapterNumber >100000, pos/total
// >10000000) dulu tereksport lalu di-clamp diam-diam
// di payload sehingga riwayat rusak berpindah tampak
// sah; produsen hanya menulis nilai dalam rentang
// spec. Nilai persis max/null/absen utuh. Kandidat
// sourceId/showId/id junk ditolak jujur: sudah
// fail-closed jalur identitas (pin probe hijau).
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
  test('pin284 numerik history over-max fail-closed max persis bertahan', () async {
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'showTitle': 'A', 'positionMs': 604800000, 'durationMs': 604800000, 'episodeNumber': 100000});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'title': 'A', 'pos': 10000000, 'total': 10000000, 'chapterNumber': 100000});
    expect(snap().history.length, 1);
    expect(snap().readHistory.length, 1);
    final watchJunk = <Map<String, dynamic>>[
      {'positionMs': 604800001},
      {'durationMs': 999999999999},
      {'episodeNumber': 100001},
      {'episodeNumber': 100000.5},
    ];
    for (final junk in watchJunk) {
      await watch.put('s::3', {'sourceId': 's', 'showId': '3', 'showTitle': 'C', ...junk});
      expect(snap, throwsA(isA<TransferException>()), reason: 'watch $junk');
      await watch.delete('s::3');
    }
    final readJunk = <Map<String, dynamic>>[
      {'pos': 10000001},
      {'total': 999999999},
      {'chapterNumber': 100001},
    ];
    for (final junk in readJunk) {
      await read.put('s::3', {'sourceId': 's', 'showId': '3', 'title': 'C', ...junk});
      expect(snap, throwsA(isA<TransferException>()), reason: 'read $junk');
      await read.delete('s::3');
    }
    expect(snap().history.length, 1);
  });
}
