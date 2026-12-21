import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/storage/local_storage_health.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = {};
  bool failWrite = false;
  bool failDelete = false;
  Future<void> Function()? onWrite;

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (onWrite != null) await onWrite!();
    if (failWrite) throw StateError('secure write exploded');
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failDelete) throw StateError('secure delete exploded');
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('storage_health_test');
    Hive.init(dir.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('all four surfaces write, read back and delete', () async {
    final secure = _FakeSecureStorage();
    final downloadDir = Directory('${dir.path}/Hutatsu');
    final health = LocalStorageHealth(
      secureStorage: secure,
      downloadDir: () async => downloadDir,
      probeValue: () => 'probe-value-1',
    );
    final results = await health.run();
    expect(results, hasLength(4));
    for (final result in results) {
      expect(result.ok, isTrue, reason: '${result.surface}: ${result.error}');
    }
    // Nothing of the probe survives on any surface.
    final box = await Hive.openBox<dynamic>('storage_health_probe');
    expect(box.isEmpty, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    expect(secure.values, isEmpty);
    expect(
      downloadDir.listSync().where(
        (e) => e.path.contains('hutatsu_storage_health_probe'),
      ),
      isEmpty,
    );
  });

  test('overlapping runs do not overwrite each other', () async {
    // Double tap on the settings tile: two runs at once with
    // different values must both pass on every surface and
    // leave nothing behind. A fixed probe key/file made the
    // runs delete each other's probe and report false
    // read-back mismatches on healthy storage.
    final secure = _FakeSecureStorage();
    final downloadDir = Directory('${dir.path}/Hutatsu');
    LocalStorageHealth health(String value) => LocalStorageHealth(
      secureStorage: secure,
      downloadDir: () async => downloadDir,
      probeValue: () => value,
    );
    final both = await Future.wait([
      health('probe-value-a').run(),
      health('probe-value-b').run(),
      health('probe-value-a').run(),
    ]);
    for (final results in both) {
      for (final result in results) {
        expect(result.ok, isTrue, reason: '${result.surface}: ${result.error}');
      }
    }
    final box = await Hive.openBox<dynamic>('storage_health_probe');
    expect(box.isEmpty, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    expect(secure.values, isEmpty);
    expect(downloadDir.listSync(), isEmpty);
  });

  test('cleanup failure never masks the primary probe failure', () async {
    // Write fails AND delete fails: the owner must see the
    // write failure (the broken surface), not the cleanup.
    final secure = _FakeSecureStorage()
      ..failWrite = true
      ..failDelete = true;
    final health = LocalStorageHealth(
      secureStorage: secure,
      downloadDir: () async => Directory('${dir.path}/Hutatsu'),
      probeValue: () => 'probe-value-cleanup',
    );
    final results = await health.run();
    final bySurface = {for (final r in results) r.surface: r};
    expect(bySurface[StorageSurface.secureStorage]!.ok, isFalse);
    expect(
      bySurface[StorageSurface.secureStorage]!.error,
      contains('secure write exploded'),
    );
    expect(
      bySurface[StorageSurface.secureStorage]!.error,
      isNot(contains('secure delete exploded')),
    );
    expect(bySurface[StorageSurface.hive]!.ok, isTrue);
  });

  test('cleanup-only failure is reported as the failure', () async {
    // Probe succeeds but delete fails: a leftover probe key
    // is the actual problem and must be reported, not hidden.
    final secure = _FakeSecureStorage()..failDelete = true;
    final health = LocalStorageHealth(
      secureStorage: secure,
      downloadDir: () async => Directory('${dir.path}/Hutatsu'),
      probeValue: () => 'probe-value-leftover',
    );
    final results = await health.run();
    final bySurface = {for (final r in results) r.surface: r};
    expect(bySurface[StorageSurface.secureStorage]!.ok, isFalse);
    expect(
      bySurface[StorageSurface.secureStorage]!.error,
      contains('secure delete exploded'),
    );
  });

  test('a failing surface is reported, others still pass', () async {
    final health = LocalStorageHealth(
      secureStorage: _FakeSecureStorage(),
      downloadDir: () async => throw const FileSystemException('no dir'),
      probeValue: () => 'probe-value-2',
    );
    final results = await health.run();
    final bySurface = {for (final r in results) r.surface: r};
    expect(bySurface[StorageSurface.hive]!.ok, isTrue);
    expect(bySurface[StorageSurface.sharedPreferences]!.ok, isTrue);
    expect(bySurface[StorageSurface.secureStorage]!.ok, isTrue);
    expect(bySurface[StorageSurface.downloadDir]!.ok, isFalse);
    expect(
      bySurface[StorageSurface.downloadDir]!.error,
      contains('FileSystemException'),
    );
  });

  test('surfaces probe concurrently, order preserved', () async {
    // Secure write blocks until the download-dir probe has
    // started. Sequential probing would never reach the
    // download dir and would burn the 10 s guard timeout;
    // concurrent probing completes promptly, in order.
    final downloadStarted = Completer<void>();
    final secure = _FakeSecureStorage()
      ..onWrite = () => downloadStarted.future;
    final health = LocalStorageHealth(
      secureStorage: secure,
      downloadDir: () async {
        if (!downloadStarted.isCompleted) downloadStarted.complete();
        return Directory('${dir.path}/Hutatsu');
      },
      probeValue: () => 'probe-value-parallel',
    );
    final results = await health.run().timeout(
      const Duration(seconds: 3),
    );
    expect(results.map((r) => r.surface), [
      StorageSurface.hive,
      StorageSurface.sharedPreferences,
      StorageSurface.secureStorage,
      StorageSurface.downloadDir,
    ]);
    for (final result in results) {
      expect(result.ok, isTrue, reason: '${result.surface}: ${result.error}');
    }
    expect(secure.values, isEmpty);
  });
}
