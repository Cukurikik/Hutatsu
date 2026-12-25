// Siklus254: enum settings salah-isi (defaultQuality di
// luar allowlist payload) dulu lolos snapshot lalu
// dibuang payload diam-diam; fail-closed yang sama
// seperti salah-tipe252, nilai sah bertahan persis.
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

  test('pin254 enum salah-isi fail-closed sah bertahan', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('defaultQuality', 'bogus');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('defaultQuality'), 'bogus');
    await box.put('defaultQuality', '720p');
    expect(snap().settings['playback_prefs']?['defaultQuality'], '720p');
  });

  test('pin254 locale dan start salah-isi fail-closed', () async {
    final locale = await Hive.openBox('locale_prefs');
    await locale.put('locale', 'xx');
    expect(snap, throwsA(isA<TransferException>()));
    await locale.put('locale', 'id');
    expect(snap().settings['locale_prefs']?['locale'], 'id');
    final nav = await Hive.openBox('nav_prefs');
    await nav.put('start', 'bogus');
    expect(snap, throwsA(isA<TransferException>()));
    await nav.put('start', 'home');
    expect(snap().settings['nav_prefs']?['start'], 'home');
  });
}
