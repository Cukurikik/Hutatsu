import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dlprefs180');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed download_prefs defaults and zero-write', () async {
    final foreign = await Hive.openBox<String>('download_prefs');
    await foreign.put('k', 'v');
    final prefs = DownloadPrefs();
    expect(prefs.locationUri, isNull);
    expect(prefs.keepPrivate, isFalse);
    expect(prefs.parallelDownloads, 3);
    expect(prefs.bgWifiOnly, isTrue);
    await prefs.setKeepPrivate(true);
    await prefs.setLocation(ResourceUri('content://x'), 'X');
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(prefs.keepPrivate, isFalse);
  });
  test('Object download_prefs stored values read and overwritten', () async {
    final box = await Hive.openBox<Object>('download_prefs');
    await box.put('keepPrivate', true);
    await box.put('parallel', 5);
    final prefs = DownloadPrefs();
    expect(prefs.keepPrivate, isTrue);
    expect(prefs.parallelDownloads, 5);
    await prefs.setKeepPrivate(false);
    expect(box.get('keepPrivate'), isFalse);
  });
  test('Object? download_prefs values written and read back', () async {
    final box = await Hive.openBox<Object?>('download_prefs');
    final prefs = DownloadPrefs();
    await prefs.setKeepPrivate(true);
    await prefs.setParallelDownloads(7);
    expect(box.get('keepPrivate'), isTrue);
    expect(prefs.parallelDownloads, 7);
  });
  test('mistyped dynamic values read defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>('download_prefs');
    await box.put('locationUri', 42);
    await box.put('keepPrivate', 'yes');
    await box.put('parallel', 'x');
    final prefs = DownloadPrefs();
    expect(prefs.locationUri, isNull);
    expect(prefs.keepPrivate, isFalse);
    expect(prefs.parallelDownloads, 3);
    await prefs.setKeepPrivate(true);
    expect(prefs.keepPrivate, isTrue);
  });
  test('closed download_prefs defaults and writes no-op', () async {
    final prefs = DownloadPrefs();
    expect(prefs.bgWifiOnly, isTrue);
    await prefs.setKeepPrivate(true);
    expect(prefs.keepPrivate, isFalse);
  });
}
