import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('torrent251');
    Hive.init(tmp.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('box dynamic sah: semua nilai round-trip persis', () async {
    await Hive.openBox(TorrentPrefs.boxName);
    final p = TorrentPrefs();
    expect(p.allowMobileData, isFalse);
    expect(p.dhtEnabled, isTrue);
    expect(p.lsdEnabled, isFalse);
    expect(p.requireVpn, isFalse);
    expect(p.downloadLimitKbps, 0);
    await p.setAllowMobileData(true);
    await p.setDhtEnabled(false);
    await p.setLsdEnabled(true);
    await p.setRequireVpn(true);
    await p.setDownloadLimitKbps(512);
    await p.setUploadLimitKbps(256);
    expect(p.allowMobileData, isTrue);
    expect(p.dhtEnabled, isFalse);
    expect(p.lsdEnabled, isTrue);
    expect(p.requireVpn, isTrue);
    expect(p.downloadLimitKbps, 512);
    expect(p.uploadLimitKbps, 256);
  });

  test('Box<Object?> sah: round-trip', () async {
    await Hive.openBox<Object?>(TorrentPrefs.boxName);
    final p = TorrentPrefs();
    await p.setRequireVpn(true);
    await p.setDownloadLimitKbps(128);
    expect(p.requireVpn, isTrue);
    expect(p.downloadLimitKbps, 128);
  });

  test('Box<bool> sah sebagian: requireVpn terbaca, tulis int ditolak utuh',
      () async {
    final box = await Hive.openBox<bool>(TorrentPrefs.boxName);
    await box.put('requireVpn', true);
    final p = TorrentPrefs();
    expect(p.requireVpn, isTrue);
    await p.setDownloadLimitKbps(512);
    expect(p.downloadLimitKbps, 0);
    expect(box.length, 1);
    expect(box.get('requireVpn'), isTrue);
  });

  test('Box<int> sah sebagian: limit terbaca, tulis bool ditolak utuh',
      () async {
    final box = await Hive.openBox<int>(TorrentPrefs.boxName);
    await box.put('downloadLimitKbps', 384);
    final p = TorrentPrefs();
    expect(p.downloadLimitKbps, 384);
    await p.setRequireVpn(true);
    expect(box.length, 1);
    expect(box.get('downloadLimitKbps'), 384);
  });

  test('box asing String: default + zero-write utuh', () async {
    final box = await Hive.openBox<String>(TorrentPrefs.boxName);
    await box.put('lain', 'tetap');
    final p = TorrentPrefs();
    expect(p.allowMobileData, isFalse);
    expect(p.dhtEnabled, isTrue);
    expect(p.requireVpn, isFalse);
    expect(p.downloadLimitKbps, 0);
    await p.setAllowMobileData(true);
    await p.setRequireVpn(true);
    await p.setDownloadLimitKbps(512);
    expect(box.length, 1);
    expect(box.get('lain'), 'tetap');
  });

  test('box asing double: default tanpa throw, utuh', () async {
    final box = await Hive.openBox<double>(TorrentPrefs.boxName);
    await box.put('lain', 1.5);
    final p = TorrentPrefs();
    expect(p.allowMobileData, isFalse);
    expect(p.uploadLimitKbps, 0);
    await p.setUploadLimitKbps(64);
    expect(box.length, 1);
    expect(box.get('lain'), 1.5);
  });

  test('nilai junk: default persis, requireVpn fail-closed', () async {
    final box = await Hive.openBox(TorrentPrefs.boxName);
    await box.put('allowMobileData', 'yes');
    await box.put('dhtEnabled', 1);
    await box.put('lsdEnabled', 'x');
    await box.put('requireVpn', 'true');
    await box.put('downloadLimitKbps', 'fast');
    await box.put('uploadLimitKbps', true);
    final p = TorrentPrefs();
    expect(p.allowMobileData, isFalse);
    expect(p.dhtEnabled, isTrue);
    expect(p.lsdEnabled, isFalse);
    expect(p.requireVpn, isTrue);
    expect(p.downloadLimitKbps, 0);
    expect(p.uploadLimitKbps, 0);
  });

  test('box tertutup: default, setter no-op tanpa reopen', () async {
    final p = TorrentPrefs();
    expect(p.allowMobileData, isFalse);
    expect(p.dhtEnabled, isTrue);
    expect(p.requireVpn, isFalse);
    await p.setAllowMobileData(true);
    await p.setDownloadLimitKbps(512);
    expect(Hive.isBoxOpen(TorrentPrefs.boxName), isFalse);
  });
}
