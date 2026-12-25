// Siklus255: num settings luar rentang spec/non-finite/
// integer pecahan dulu lolos snapshot lalu diclamp/
// dipotong/dibuang payload diam-diam; fail-closed yang
// sama seperti salah-tipe252/enum254, sah bertahan persis.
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

  test('pin255 num luar rentang fail-closed sah bertahan', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('defaultSpeed', 999.0);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('defaultSpeed'), 999.0);
    await box.put('defaultSpeed', 1.5);
    expect(snap().settings['playback_prefs']?['defaultSpeed'], 1.5);
    await box.put('seekSeconds', 0);
    expect(snap, throwsA(isA<TransferException>()));
    await box.put('seekSeconds', 10);
    expect(snap().settings['playback_prefs']?['seekSeconds'], 10);
  });

  test('pin255 non-finite dan integer pecahan fail-closed', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('defaultSpeed', double.infinity);
    expect(snap, throwsA(isA<TransferException>()));
    await box.put('defaultSpeed', 2.0);
    await box.put('seekSeconds', 10.5);
    expect(snap, throwsA(isA<TransferException>()));
    await box.put('seekSeconds', 10.0);
    expect(snap().settings['playback_prefs']?['seekSeconds'], 10);
  });
}
