// jarum154: DownloadPrefs atas box download_prefs yang
// terbuka tipe asing/tertutup tidak boleh throw HiveError
// mentah. Doc: smart readers fail safe corrupt box, defaults
// aman opt-in OFF + wifiOnly ON, metered fail-safe warn, bg
// opt-in fail-closed. Tulis ke box asing/tertutup zero-write,
// box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/metered_download.dart';
import 'package:hutatsu/core/download/metered_download_policy.dart';
import 'package:hutatsu/core/download/smart_download.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum154');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  DownloadPrefs prefs() => DownloadPrefs(ownerId: () => 'owner-1');

  group('jarum154 download prefs box tipe asing fail-closed', () {
    test('Box<String> asing: default aman, setter zero-write utuh',
        () async {
      final foreign = await Hive.openBox<String>(DownloadPrefs.boxName);
      await foreign.put('foreign', 'keep');
      final p = prefs();

      expect(p.locationUri, isNull);
      expect(p.locationLabel, isNull);
      expect(p.keepPrivate, isFalse);
      expect(p.parallelDownloads, 3);
      expect(p.connectionsPerDownload, 4);
      expect(p.smart.enabled, isFalse);
      expect(p.smart.wifiOnly, isTrue);
      expect(p.bgTasksEnabled, isFalse);
      expect(p.bgWifiOnly, isTrue);
      expect(p.meteredPolicy, MeteredPolicy.warn);
      expect(p.metered.mode, MeteredDownloadMode.wifiOnly);

      await p.setLocation(ResourceUri('content://tree/x'), 'X');
      await p.setKeepPrivate(true);
      await p.setParallelDownloads(7);
      await p.setSmart(const SmartDownloadPrefs(enabled: true));
      await p.setBgTasksEnabled(true);
      expect(await p.setMetered(const MeteredDownloadPrefs()), isFalse);
      await p.setMeteredPolicy(MeteredPolicy.allow);
      await p.clearMeteredPolicy();

      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
      expect(p.keepPrivate, isFalse);
      expect(p.meteredPolicy, MeteredPolicy.warn);
    });

    test('tertutup: default aman, setter zero-write tidak throw',
        () async {
      final p = prefs();

      expect(p.locationUri, isNull);
      expect(p.keepPrivate, isFalse);
      expect(p.parallelDownloads, 3);
      expect(p.smart.enabled, isFalse);
      expect(p.smart.wifiOnly, isTrue);
      expect(p.bgTasksEnabled, isFalse);
      expect(p.bgWifiOnly, isTrue);
      expect(p.meteredPolicy, MeteredPolicy.warn);

      await p.setKeepPrivate(true);
      await p.setLocation(null, null);
      await p.setSmart(const SmartDownloadPrefs(enabled: true));
      expect(await p.setMetered(const MeteredDownloadPrefs()), isFalse);
      await p.clearMeteredPolicy();

      expect(Hive.isBoxOpen(DownloadPrefs.boxName), isFalse);
    });

    test('Box<Object?> sah terbaca-tertulis-terhapus', () async {
      final box = await Hive.openBox<Object?>(DownloadPrefs.boxName);
      await box.put('keepPrivate', true);
      await box.put('parallel', 6);
      final p = prefs();

      expect(p.keepPrivate, isTrue);
      expect(p.parallelDownloads, 6);

      await p.setKeepPrivate(false);
      expect(box.get('keepPrivate'), isFalse);
      await p.setLocation(ResourceUri('content://tree/y'), 'Y');
      expect(p.locationLabel, 'Y');
      await p.setLocation(null, null);
      expect(box.get('locationUri'), isNull);
      expect(box.get('locationLabel'), isNull);
    });

    test('Box<Object> sah terbaca-tertulis', () async {
      final box = await Hive.openBox<Object>(DownloadPrefs.boxName);
      await box.put('keepPrivate', true);
      final p = prefs();

      expect(p.keepPrivate, isTrue);
      await p.setKeepPrivate(false);
      expect(box.get('keepPrivate'), isFalse);
    });
  });
}
