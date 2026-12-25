// Siklus252: nilai settings allowlist skalar salah-tipe
// per kunci (String di kunci bool/number, bool/num di
// kunci string, String di kunci integer) di box dynamic
// snapshot fail-closed, bukan dibersihkan diam-diam di
// payload; skalar sah + nav tabs tetap persis.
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

  test('pin252 skalar salah-tipe bool/number fail-closed utuh', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('autoplayNext', 'yes');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 1);
    await box.put('autoplayNext', true);
    await box.put('defaultSpeed', 'fast');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 2);
    await box.put('defaultSpeed', 1.5);
    await box.put('seekSeconds', 'ten');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 3);
  });

  test('pin252 skalar salah-tipe string fail-closed utuh', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('defaultQuality', true);
    expect(snap, throwsA(isA<TransferException>()));
    await box.put('defaultQuality', 720);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 1);
    final locale = await Hive.openBox('locale_prefs');
    await box.put('defaultQuality', '720p');
    await locale.put('locale', 42);
    expect(snap, throwsA(isA<TransferException>()));
  });

  test('pin252 skalar sah + nav tabs stringList persis', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('autoplayNext', true);
    await box.put('defaultSpeed', 2);
    await box.put('seekSeconds', 10);
    await box.put('defaultQuality', '720p');
    final nav = await Hive.openBox('nav_prefs');
    await nav.put('tabs', ['home', 'search']);
    await nav.put('keepDockExpanded', false);
    final out = snap();
    expect(out.settings['playback_prefs']?['autoplayNext'], isTrue);
    expect(out.settings['playback_prefs']?['defaultSpeed'], 2);
    expect(out.settings['playback_prefs']?['seekSeconds'], 10);
    expect(out.settings['playback_prefs']?['defaultQuality'], '720p');
    expect(out.settings['nav_prefs']?['tabs'], ['home', 'search']);
    expect(out.settings['nav_prefs']?['keepDockExpanded'], isFalse);
  });
}
