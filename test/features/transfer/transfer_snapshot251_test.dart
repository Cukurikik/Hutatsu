// Siklus251: nilai settings allowlist berbentuk asing
// (Map/List/num non-finite) di box dynamic snapshot
// fail-closed, bukan dibersihkan diam-diam di payload;
// skalar sah + nav tabs stringList tetap persis.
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

  test('pin251 settings Map/List asing fail-closed utuh', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('autoplayNext', {'x': 1});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 1);
    await box.put('autoplayNext', true);
    await box.put('defaultSpeed', [1, 2]);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 2);
  });

  test('pin251 settings num non-finite fail-closed utuh', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('seekSeconds', double.nan);
    expect(snap, throwsA(isA<TransferException>()));
    await box.put('seekSeconds', double.infinity);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 1);
  });

  test('pin251 skalar sah + nav tabs stringList persis', () async {
    final box = await Hive.openBox('playback_prefs');
    await box.put('autoplayNext', true);
    await box.put('defaultSpeed', 1.5);
    await box.put('defaultQuality', '720p');
    final nav = await Hive.openBox('nav_prefs');
    await nav.put('tabs', ['home', 'search']);
    final out = snap();
    expect(out.settings['playback_prefs']?['autoplayNext'], isTrue);
    expect(out.settings['playback_prefs']?['defaultSpeed'], 1.5);
    expect(out.settings['playback_prefs']?['defaultQuality'], '720p');
    expect(out.settings['nav_prefs']?['tabs'], ['home', 'search']);
  });
}
