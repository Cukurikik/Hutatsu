import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/metered_download.dart';
import 'package:hutatsu/core/download/metered_download_policy.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus119 lime: DownloadPrefs._box was a plain Hive.box call and the
// global/bg/metered getters cast stored values directly — a foreign-typed
// or closed download_prefs box, or junk-typed values from a bad write or
// hand-edited backup, crashed HiveError/TypeError on read and write.
// Fail closed to the safe defaults, setters inert zero-write, the foreign
// box untouched and a closed box never reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('download_prefs119');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  DownloadPrefs prefs() => DownloadPrefs(ownerId: () => 'owner1');

  void expectDefaults(DownloadPrefs p) {
    expect(p.locationUri, isNull);
    expect(p.locationLabel, isNull);
    expect(p.keepPrivate, isFalse);
    expect(p.parallelDownloads, 3);
    expect(p.connectionsPerDownload, 4);
    expect(p.bgTasksEnabled, isFalse);
    expect(p.bgWifiOnly, isTrue);
    expect(p.metered.mode, MeteredDownloadMode.wifiOnly);
    expect(p.metered.meteredCapBytes,
        MeteredDownloadPrefs.defaultMeteredCapBytes);
    expect(p.metered.holdOnUnknown, isFalse);
    expect(p.meteredPolicy, MeteredPolicy.warn);
    expect(p.smart.enabled, isFalse);
  }

  test('foreign-typed box: safe defaults, setters inert, foreign untouched',
      () async {
    final foreign = await Hive.openBox<int>(DownloadPrefs.boxName);
    await foreign.put('keep', 7);
    final p = prefs();
    expectDefaults(p);

    await p.setLocation(ResourceUri('content://tree/x'), 'Movies');
    await p.setKeepPrivate(true);
    await p.setParallelDownloads(5);
    await p.setConnectionsPerDownload(6);
    await p.setBgTasksEnabled(true);
    await p.setBgWifiOnly(false);
    expect(await p.setMetered(const MeteredDownloadPrefs()), isFalse);
    await p.setMeteredPolicy(MeteredPolicy.allow);
    await p.clearMeteredPolicy();
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('closed box: safe defaults, setters inert without reopening',
      () async {
    await DownloadPrefs.init();
    await Hive.box(DownloadPrefs.boxName).close();
    final p = prefs();
    expectDefaults(p);

    await p.setLocation(ResourceUri('content://tree/x'), 'Movies');
    await p.setKeepPrivate(true);
    await p.setParallelDownloads(5);
    expect(Hive.isBoxOpen(DownloadPrefs.boxName), isFalse);
  });

  test('junk-typed stored values read as safe defaults', () async {
    await DownloadPrefs.init();
    final box = Hive.box(DownloadPrefs.boxName);
    await box.put('locationUri', 42);
    await box.put('locationLabel', ['Movies']);
    await box.put('keepPrivate', 'yes');
    await box.put('parallel', 'many');
    await box.put('connections', 2.5);
    await box.put(hiveKey('bg2:owner1:default:enabled'), 'on');
    await box.put(hiveKey('bg2:owner1:default:wifiOnly'), 'off');
    await box.put(hiveKey('metered:owner1:default:mode'), 42);
    await box.put(hiveKey('metered:owner1:default:capBytes'), 'lots');
    await box.put(hiveKey('metered:owner1:default:holdOnUnknown'), 'yes');
    await box.put(hiveKey('metered:owner1:default:policy'), 42);
    expectDefaults(prefs());
  });

  test('valid values round-trip', () async {
    await DownloadPrefs.init();
    final p = prefs();
    await p.setLocation(ResourceUri('content://tree/x'), 'Movies');
    await p.setKeepPrivate(true);
    await p.setParallelDownloads(5);
    await p.setConnectionsPerDownload(6);
    await p.setBgTasksEnabled(true);
    await p.setBgWifiOnly(false);
    expect(
      await p.setMetered(const MeteredDownloadPrefs(
        mode: MeteredDownloadMode.cappedMetered,
        meteredCapBytes: 1234,
        holdOnUnknown: true,
      )),
      isTrue,
    );

    expect(p.locationUri, 'content://tree/x');
    expect(p.locationLabel, 'Movies');
    expect(p.keepPrivate, isTrue);
    expect(p.parallelDownloads, 5);
    expect(p.connectionsPerDownload, 6);
    expect(p.bgTasksEnabled, isTrue);
    expect(p.bgWifiOnly, isFalse);
    expect(p.metered.mode, MeteredDownloadMode.cappedMetered);
    expect(p.metered.meteredCapBytes, 1234);
    expect(p.metered.holdOnUnknown, isTrue);
  });
}
