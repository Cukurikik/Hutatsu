import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('torrent170');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int torrent_prefs defaults zero-write', () async {
    final foreign = await Hive.openBox<int>(TorrentPrefs.boxName);
    await foreign.put('k', 7);
    final prefs = TorrentPrefs();
    expect(prefs.allowMobileData, isFalse);
    await prefs.setAllowMobileData(true);
    expect(prefs.allowMobileData, isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('typed bool torrent_prefs terbaca/ditulis (semantik siklus251)', () async {
    final foreign = await Hive.openBox<bool>(TorrentPrefs.boxName);
    await foreign.put('allowMobileData', true);
    final prefs = TorrentPrefs();
    expect(prefs.allowMobileData, isTrue);
    await prefs.setAllowMobileData(false);
    expect(foreign.length, 1);
    expect(foreign.get('allowMobileData'), isFalse);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(TorrentPrefs.boxName);
    await box.put('allowMobileData', 'yes');
    final prefs = TorrentPrefs();
    expect(prefs.allowMobileData, isFalse);
    await prefs.setAllowMobileData(true);
    expect(prefs.allowMobileData, isTrue);
    await prefs.setAllowMobileData(false);
    expect(prefs.allowMobileData, isFalse);
  });
  test('Object torrent_prefs read write round-trip', () async {
    await Hive.openBox<Object>(TorrentPrefs.boxName);
    final prefs = TorrentPrefs();
    expect(prefs.allowMobileData, isFalse);
    await prefs.setAllowMobileData(true);
    expect(prefs.allowMobileData, isTrue);
  });
  test('Object? torrent_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(TorrentPrefs.boxName);
    final prefs = TorrentPrefs();
    await prefs.setAllowMobileData(true);
    expect(prefs.allowMobileData, isTrue);
    await prefs.setAllowMobileData(false);
    expect(prefs.allowMobileData, isFalse);
  });
}
