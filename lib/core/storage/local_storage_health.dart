import 'dart:io';
import 'dart:math';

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
/// and always removed afterwards, even on failure. The probe
/// key/file name is unique per run too: a fixed key made two
/// overlapping runs (double tap on the settings tile, two
/// screens) overwrite and delete each other's probe, so a
/// healthy surface reported a false read-back mismatch.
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

  static const String _keyPrefix = 'hutatsu_storage_health_probe';

  /// Per-run key: sanitized probe value (recognizable in a
  /// leftover) + a random suffix, so even two runs handed
  /// the same value never share a key or file name.
  String _probeKey(String value) {
    final sanitized = value
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')
        .substring(0, min(value.length, 48));
    final suffix = Random.secure()
        .nextInt(1 << 32)
        .toRadixString(16)
        .padLeft(8, '0');
    return '${_keyPrefix}_${sanitized}_$suffix';
  }

  Future<List<StorageSurfaceResult>> run() async {
    final value = _probeValue();
    final key = _probeKey(value);
    return [
      await _guard(StorageSurface.hive, () => _probeHive(key, value)),
      await _guard(
        StorageSurface.sharedPreferences,
        () => _probePreferences(key, value),
      ),
      await _guard(
        StorageSurface.secureStorage,
        () => _probeSecure(key, value),
      ),
      await _guard(
        StorageSurface.downloadDir,
        () => _probeDownloadDir(key, value),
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

  Future<void> _probeHive(String key, String value) async {
    final box = await _openHiveBox();
    try {
      await box.put(key, value);
      _expectReadBack(box.get(key) as String?, value, 'Hive');
    } finally {
      await box.delete(key);
    }
    if (box.containsKey(key)) {
      throw StateError('Hive delete did not remove the probe');
    }
  }

  Future<void> _probePreferences(String key, String value) async {
    final prefs = await _preferences();
    try {
      final written = await prefs.setString(key, value);
      if (!written) throw StateError('SharedPreferences write refused');
      _expectReadBack(prefs.getString(key), value, 'SharedPreferences');
    } finally {
      await prefs.remove(key);
    }
    if (prefs.containsKey(key)) {
      throw StateError('SharedPreferences delete did not remove the probe');
    }
  }

  Future<void> _probeSecure(String key, String value) async {
    try {
      await _secureStorage.write(key: key, value: value);
      _expectReadBack(
        await _secureStorage.read(key: key),
        value,
        'Secure storage',
      );
    } finally {
      await _secureStorage.delete(key: key);
    }
    if (await _secureStorage.read(key: key) != null) {
      throw StateError('Secure storage delete did not remove the probe');
    }
  }

  Future<void> _probeDownloadDir(String key, String value) async {
    final dir = await _downloadDir();
    await dir.create(recursive: true);
    final file = File('${dir.path}/.$key');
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
