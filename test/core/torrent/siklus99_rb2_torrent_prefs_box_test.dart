import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';

// Siklus99 RB2 lime: a closed or foreign-typed open
// 'torrent_prefs' box, or junk values, must fail closed
// (allowMobileData false, writes inert) instead of crashing.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('torrent99_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('closed box: false, write inert, no reopen', () async {
    expect(TorrentPrefs().allowMobileData, isFalse);
    await TorrentPrefs().setAllowMobileData(true);
    expect(Hive.isBoxOpen(TorrentPrefs.boxName), isFalse);
    expect(TorrentPrefs().allowMobileData, isFalse);
  });

  test('foreign-typed open box: false, init no crash', () async {
    await Hive.openBox<int>(TorrentPrefs.boxName);
    expect(TorrentPrefs().allowMobileData, isFalse);
    await TorrentPrefs.init();
    expect(TorrentPrefs().allowMobileData, isFalse);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(TorrentPrefs.boxName);
    await foreign.put('keep', 7);
    await TorrentPrefs().setAllowMobileData(true);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(TorrentPrefs().allowMobileData, isFalse);
  });

  test('normal box: junk false, real value still round-trips', () async {
    await TorrentPrefs.init();
    final box = Hive.box(TorrentPrefs.boxName);
    await box.put('allowMobileData', 'yes');
    expect(TorrentPrefs().allowMobileData, isFalse);
    await TorrentPrefs().setAllowMobileData(true);
    expect(TorrentPrefs().allowMobileData, isTrue);
    await TorrentPrefs().setAllowMobileData(false);
    expect(TorrentPrefs().allowMobileData, isFalse);
  });
}
