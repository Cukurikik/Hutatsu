import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../hive/safe_box.dart';

/// Local-storage health probe (P0 PX4): the owner reported
/// "penyimpanan lokal tidak tersedia" with no way to tell
/// which surface failed. This probe proves write -> read ->
/// delete on every local surface the app depends on and
/// reports each result honestly instead of one vague error:
/// Hive (library/history/downloads records), SharedPreferences
/// (settings/session), secure storage (tokens/PIN), and the
/// download directory (`<documents>/Hutatsu`, where
/// DownloadManager writes). A probe value is unique per run
/// and always removed afterwards, even on failure.
enum StorageSurface { hive, sharedPreferences, secureStorage, downloadDir }

class StorageSurfaceResult {
  const StorageSurfaceResult({
    required this.surface,
    required this.ok,
    this.error,
  });

  final StorageSurface surface;
  final bool ok;

  /// Runtime type + message of the failure, never a value.
  final String? error;
}

class LocalStorageHealth {
  LocalStorageHealth({
    Future<Box<dynamic>> Function()? openHiveBox,
    Future<SharedPreferences> Function()? preferences,
    FlutterSecureStorage? secureStorage,
    Future<Directory> Function()? downloadDir,
    String Function()? probeValue,
  }) : _openHiveBox =
           openHiveBox ??
           (() => openBoxSafely<dynamic>('storage_health_probe')),
       _preferences = preferences ?? SharedPreferences.getInstance,
       _secureStorage = secureStorage ?? const FlutterSecureStorage(),
       _downloadDir =
           downloadDir ??
           (() async {
             final docs = await getApplicationDocumentsDirectory();
             return Directory('${docs.path}/Hutatsu');
           }),
       _probeValue =
           probeValue ??
           (() =>
               'probe-${DateTime.now().microsecondsSinceEpoch}');

  final Future<Box<dynamic>> Function() _openHiveBox;
  final Future<SharedPreferences> Function() _preferences;
  final FlutterSecureStorage _secureStorage;
  final Future<Directory> Function() _downloadDir;
  final String Function() _probeValue;

  static const String _key = 'hutatsu_storage_health_probe';

  Future<List<StorageSurfaceResult>> run() async {
    final value = _probeValue();
    return [
      await _guard(StorageSurface.hive, () => _probeHive(value)),
      await _guard(
        StorageSurface.sharedPreferences,
        () => _probePreferences(value),
      ),
      await _guard(
        StorageSurface.secureStorage,
        () => _probeSecure(value),
      ),
      await _guard(
        StorageSurface.downloadDir,
        () => _probeDownloadDir(value),
      ),
    ];
  }

  Future<StorageSurfaceResult> _guard(
    StorageSurface surface,
    Future<void> Function() probe,
  ) async {
    try {
      await probe().timeout(const Duration(seconds: 10));
      return StorageSurfaceResult(surface: surface, ok: true);
    } catch (e) {
      return StorageSurfaceResult(
        surface: surface,
        ok: false,
        error: '${e.runtimeType}: $e',
      );
    }
  }

  void _expectReadBack(String? actual, String expected, String where) {
    if (actual != expected) {
      throw StateError('$where read-back mismatch');
    }
  }

  Future<void> _probeHive(String value) async {
    final box = await _openHiveBox();
    try {
      await box.put(_key, value);
      _expectReadBack(box.get(_key) as String?, value, 'Hive');
    } finally {
      await box.delete(_key);
    }
    if (box.containsKey(_key)) {
      throw StateError('Hive delete did not remove the probe');
    }
  }

  Future<void> _probePreferences(String value) async {
    final prefs = await _preferences();
    try {
      final written = await prefs.setString(_key, value);
      if (!written) throw StateError('SharedPreferences write refused');
      _expectReadBack(prefs.getString(_key), value, 'SharedPreferences');
    } finally {
      await prefs.remove(_key);
    }
    if (prefs.containsKey(_key)) {
      throw StateError('SharedPreferences delete did not remove the probe');
    }
  }

  Future<void> _probeSecure(String value) async {
    try {
      await _secureStorage.write(key: _key, value: value);
      _expectReadBack(
        await _secureStorage.read(key: _key),
        value,
        'Secure storage',
      );
    } finally {
      await _secureStorage.delete(key: _key);
    }
    if (await _secureStorage.read(key: _key) != null) {
      throw StateError('Secure storage delete did not remove the probe');
    }
  }

  Future<void> _probeDownloadDir(String value) async {
    final dir = await _downloadDir();
    await dir.create(recursive: true);
    final file = File('${dir.path}/.hutatsu_storage_probe');
    try {
      await file.writeAsString(value, flush: true);
      _expectReadBack(await file.readAsString(), value, 'Download dir');
    } finally {
      if (await file.exists()) await file.delete();
    }
    if (await file.exists()) {
      throw StateError('Download dir delete did not remove the probe');
    }
  }
}
