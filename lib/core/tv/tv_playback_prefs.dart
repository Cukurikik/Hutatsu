/// Per-profile TV playback choices (Audit Skills C8).
///
/// Owner+profile scoped like the download opt-in: profile ids
/// collide across accounts (`default` everywhere), so an account
/// switch must not inherit the previous account's Watch Next
/// opt-in or passthrough choice. While identity is unloaded the
/// owner id is empty and every choice reads as the safe default;
/// writes in that state are dropped rather than parked under a
/// bucket a later identity might claim.
library;

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'tv_capabilities.dart';

class TvPlaybackPrefs {
  TvPlaybackPrefs({
    required String Function() currentProfileId,
    required String Function() ownerId,
  }) : _currentProfileId = currentProfileId,
       _ownerId = ownerId;

  final String Function() _currentProfileId;
  final String Function() _ownerId;

  static const String boxName = 'tv_playback_prefs';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  /// Null while identity is unloaded: no bucket is read or written.
  String? get _scope {
    final owner = _ownerId();
    if (owner.isEmpty) return null;
    return hiveKey('$owner:${_currentProfileId()}', maxBytes: 200);
  }

  bool _read(String field) {
    final scope = _scope;
    if (scope == null) return false;
    return _getOrNull()?.call('$scope::$field') == true;
  }

  Future<void> _write(String field, bool value) async {
    final scope = _scope;
    if (scope == null) return;
    await _putOrFalse('$scope::$field', value);
  }

  TvPlaybackChoices get choices => TvPlaybackChoices(
    matchFrameRate: _read('matchFrameRate'),
    preferHdr: _read('preferHdr'),
    audioPassthrough: _read('audioPassthrough'),
    watchNextOptIn: _read('watchNextOptIn'),
    launcherChannelOptIn: _read('launcherChannelOptIn'),
  );

  Future<void> setMatchFrameRate(bool value) =>
      _write('matchFrameRate', value);
  Future<void> setPreferHdr(bool value) => _write('preferHdr', value);
  Future<void> setAudioPassthrough(bool value) =>
      _write('audioPassthrough', value);
  Future<void> setWatchNextOptIn(bool value) =>
      _write('watchNextOptIn', value);
  Future<void> setLauncherChannelOptIn(bool value) =>
      _write('launcherChannelOptIn', value);

  /// Drops every choice for the current owner+profile (profile
  /// deletion / opt-out hygiene). No-op while identity is unloaded.
  Future<void> clearCurrentProfile() async {
    final scope = _scope;
    if (scope == null) return;
    for (final field in const [
      'matchFrameRate',
      'preferHdr',
      'audioPassthrough',
      'watchNextOptIn',
      'launcherChannelOptIn',
    ]) {
      await _deleteOrFalse('$scope::$field');
    }
  }
  /// Box tv_playback_prefs yang terbuka sebagai
  /// dynamic/Object?/Object dari jalur lain tetap terbaca
  /// (whitelist saja); tipe asing/tertutup fail-closed (null
  /// di pemanggil: safe default false) tanpa menyentuh box
  /// asing. `Hive.box` polos throw pada tipe asing.
  Object? Function(String key)? _getOrNull() {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Object? Function(String) Function()>[
      () => Hive.box<dynamic>(boxName).get,
      () => Hive.box<Object?>(boxName).get,
      () => Hive.box<Object>(boxName).get,
    ]) {
      try {
        return open();
      } catch (_) {}
    }
    return null;
  }

  /// Pasangan tulis [_getOrNull]: whitelist
  /// dynamic/Object?/Object saja; tipe asing/tertutup
  /// fail-closed (false, zero write).
  Future<bool> _putOrFalse(String key, Object value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String, Object) Function()>[
      () => Hive.box<dynamic>(boxName).put,
      () => Hive.box<Object?>(boxName).put,
      () => Hive.box<Object>(boxName).put,
    ]) {
      try {
        await open()(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }

  /// Pasangan hapus [_getOrNull], fail-closed yang sama.
  Future<bool> _deleteOrFalse(String key) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String) Function()>[
      () => Hive.box<dynamic>(boxName).delete,
      () => Hive.box<Object?>(boxName).delete,
      () => Hive.box<Object>(boxName).delete,
    ]) {
      try {
        await open()(key);
        return true;
      } catch (_) {}
    }
    return false;
  }

}

