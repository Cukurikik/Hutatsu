import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dlp156');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed download_prefs defaults zero-write', () async {
    final foreign = await Hive.openBox<String>('download_prefs');
    await foreign.put('k', 'v');
    final prefs = DownloadPrefs(ownerId: () => 'u1');
    expect(prefs.locationUri, isNull);
    expect(prefs.locationLabel, isNull);
    expect(prefs.keepPrivate, isFalse);
    expect(prefs.parallelDownloads, 3);
    expect(prefs.connectionsPerDownload, 4);
    expect(prefs.smart.enabled, isFalse);
    expect(prefs.bgTasksEnabled, isFalse);
    expect(prefs.bgWifiOnly, isTrue);
    await prefs.setKeepPrivate(true);
    await prefs.setParallelDownloads(5);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object download_prefs stored read, write round-trip', () async {
    final box = await Hive.openBox<Object>('download_prefs');
    await box.put('keepPrivate', true);
    await box.put('parallel', 7);
    final prefs = DownloadPrefs(ownerId: () => 'u1');
    expect(prefs.keepPrivate, isTrue);
    expect(prefs.parallelDownloads, 7);
    await prefs.setConnectionsPerDownload(2);
    expect(prefs.connectionsPerDownload, 2);
  });
  test('mistyped dynamic defaults, overwrite; closed defaults', () async {
    final box = await Hive.openBox<dynamic>('download_prefs');
    await box.put('keepPrivate', 'yes');
    await box.put('parallel', 'many');
    await box.put('locationLabel', 42);
    final prefs = DownloadPrefs(ownerId: () => 'u1');
    expect(prefs.keepPrivate, isFalse);
    expect(prefs.parallelDownloads, 3);
    expect(prefs.locationLabel, isNull);
    await prefs.setKeepPrivate(true);
    expect(prefs.keepPrivate, isTrue);
    await box.close();
    expect(prefs.keepPrivate, isFalse);
    expect(prefs.parallelDownloads, 3);
    await prefs.setKeepPrivate(true);
  });
}
