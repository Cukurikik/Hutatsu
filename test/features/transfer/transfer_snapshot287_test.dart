// Siklus287: read_positions keyed pos/total/
// sentenceIndex di atas max spec payload _pos
// 10000000 dulu tereksport lalu di-clamp diam-diam
// di payload; junkCount277 tanpa max, read_history
// pos/total sudah siklus284. Nilai persis max utuh.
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
  test('pin287 read_positions over-max fail-closed max persis bertahan', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::c1', {'pos': 10000000, 'total': 10000000, 'sentenceIndex': 10000000, 'read': true});
    expect(snap().readPositions.length, 1);
    for (final field in ['pos', 'total', 'sentenceIndex']) {
      await box.put('s::show::c2', {field: 10000001});
      expect(snap, throwsA(isA<TransferException>()), reason: field);
      await box.delete('s::show::c2');
    }
    expect(snap().readPositions.length, 1);
  });
}
