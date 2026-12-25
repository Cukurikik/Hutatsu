// Siklus250: settings box campuran Box<String>/Box<Map>
// snapshot fail-closed, bukan settings diam-diam hilang;
// Box<String> all-String + dynamic sah tetap persis.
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

  test('pin250 playback Box<String> campuran fail-closed utuh', () async {
    final box = await Hive.openBox<String>('playback_prefs');
    await box.put('defaultQuality', '720p');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('defaultQuality'), '720p');
    expect(box.length, 1);
  });

  test('pin250 reader Box<Map> asing fail-closed utuh', () async {
    final box = await Hive.openBox<Map>('reader_prefs');
    await box.put('theme', {'name': 'sepia'});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 1);
  });

  test('pin250 locale Box<String> + playback dynamic sah persis', () async {
    final locale = await Hive.openBox<String>('locale_prefs');
    await locale.put('locale', 'en');
    final playback = await Hive.openBox('playback_prefs');
    await playback.put('autoplayNext', true);
    await playback.put('defaultSpeed', 1.5);
    final out = snap();
    expect(out.settings['locale_prefs'], {'locale': 'en'});
    expect(out.settings['playback_prefs']?['autoplayNext'], isTrue);
    expect(out.settings['playback_prefs']?['defaultSpeed'], 1.5);
  });
}
