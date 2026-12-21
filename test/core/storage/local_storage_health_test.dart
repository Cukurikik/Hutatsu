import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/storage/local_storage_health.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = {};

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
}
