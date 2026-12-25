// Siklus277: posisi Map kunci identitas
// read_positions dengan pos/total/sentenceIndex
// hadir tapi junk (non-int/negatif/pecahan) atau
// read non-bool dulu tereksport lalu dibersihkan
// diam-diam di payload (field dibuang/di-clamp
// 0/truncate) sehingga posisi rusak berpindah
// tampak sah; produsen read_store hanya menulis
// int >= 0 + read bool. Fail-closed yang sama
// seperti junk-row keyed; posisi sah + metadata
// tanpa field posisi tidak disentuh.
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
  test('pin277 read_positions pos/total junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::c1', {'pos': 5, 'total': 10, 'sentenceIndex': 2, 'read': true});
    await box.put('junkmeta', {'page': 1});
    expect(snap().readPositions.length, 2);
    await box.put('s::show::c2', {'pos': 'x', 'total': 10});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::show::c2'), {'pos': 'x', 'total': 10});
    await box.delete('s::show::c2');
    await box.put('s::show::c2', {'pos': 5, 'total': -1});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::show::c2');
    expect(snap().readPositions.length, 2);
  });
  test('pin277 read_positions sentenceIndex/read junk fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('bookmark:h:0123456789abcdef0123456789abcdef', {'pos': 5, 'total': 10});
    expect(snap().readPositions.length, 1);
    await box.put('s::show::c2', {'pos': 5, 'total': 10, 'sentenceIndex': 1.5});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::show::c2');
    await box.put('s::show::c2', {'pos': 5, 'total': 10, 'read': 'yes'});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::show::c2');
    expect(snap().readPositions.length, 1);
  });
}
