import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('torrent135');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed torrent_prefs fails closed, zero writes', () async {
    final foreign = await Hive.openBox<String>(TorrentPrefs.boxName);
    await foreign.put('allowMobileData', 'true');
    final p = TorrentPrefs();
    expect(p.allowMobileData, isFalse);
    await p.setAllowMobileData(true);
    expect(foreign.get('allowMobileData'), 'true');
    expect(p.allowMobileData, isFalse);
  });

  test('Object torrent_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(TorrentPrefs.boxName);
    await box.put('allowMobileData', true);
    final p = TorrentPrefs();
    expect(p.allowMobileData, isTrue);
    await p.setAllowMobileData(false);
    expect(p.allowMobileData, isFalse);
  });

  test('corrupt non-bool value reads as false', () async {
    final box = await Hive.openBox(TorrentPrefs.boxName);
    await box.put('allowMobileData', 'yes');
    expect(TorrentPrefs().allowMobileData, isFalse);
  });

  test('closed torrent_prefs reads false, set no-op tanpa reopen (semantik siklus251)', () async {
    final p = TorrentPrefs();
    expect(p.allowMobileData, isFalse);
    await p.setAllowMobileData(true);
    expect(p.allowMobileData, isFalse);
    expect(Hive.isBoxOpen(TorrentPrefs.boxName), isFalse);
  });
}
