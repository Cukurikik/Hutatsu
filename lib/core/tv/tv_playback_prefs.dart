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

  _TvPlaybackBox get _box => const _TvPlaybackBox();

  /// Null while identity is unloaded: no bucket is read or written.
  String? get _scope {
    final owner = _ownerId();
    if (owner.isEmpty) return null;
    return hiveKey('$owner:${_currentProfileId()}', maxBytes: 200);
  }

  /// Closed box writes stay inert without reopen (siklus94);
  /// a foreign-typed open box stays zero-write (null).
  Future<_TvPlaybackBox?> _boxForWrite() async {
    if (!Hive.isBoxOpen(boxName)) return null;
    return _box._raw == null ? null : _box;
  }

  bool _read(String field) {
    final scope = _scope;
    if (scope == null) return false;
    return _box.get('$scope::$field') == true;
  }

  Future<void> _write(String field, bool value) async {
    final scope = _scope;
    if (scope == null) return;
    await (await _boxForWrite())?.put('$scope::$field', value);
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
    final box = await _boxForWrite();
    if (box == null) return;
    for (final field in const [
      'matchFrameRate',
      'preferHdr',
      'audioPassthrough',
      'watchNextOptIn',
      'launcherChannelOptIn',
    ]) {
      await box.delete('$scope::$field');
    }
  }
}

// Siklus157: box tv_playback_prefs yang terbuka tipe
// asing/tertutup fail-closed safe default, bukan throw
// HiveError mentah dari Hive.box polos. Hanya ejaan
// dynamic/Object?/Object yang sah dibaca-ditulis; tipe
// asing zero-write, box asing utuh.
class _TvPlaybackBox {
  const _TvPlaybackBox();

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(TvPlaybackPrefs.boxName)) return null;
    try {
      return Hive.box<dynamic>(TvPlaybackPrefs.boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(TvPlaybackPrefs.boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(TvPlaybackPrefs.boxName);
    } on HiveError {
      // Fall through to the bool spelling (siklus240).
    }
    try {
      return Hive.box<bool>(TvPlaybackPrefs.boxName);
    } on HiveError {
      return null;
    }
  }

  dynamic get(dynamic key) => _raw?.get(key);

  Future<void> put(dynamic key, dynamic value) async {
    await _raw?.put(key, value);
  }

  Future<void> delete(dynamic key) async {
    await _raw?.delete(key);
  }
}
