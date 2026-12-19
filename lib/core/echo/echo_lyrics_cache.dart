import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'echo_lyrics.dart';

/// On-device `.lrc` sidecar cache for Echo lyrics (B7).
///
/// One file per track, named by a SHA-256 hash of
/// profile + extension + track id: the filename reveals
/// nothing about what was played, and another profile's
/// entry cannot be read through this profile's key (the
/// profile id is inside the hash). Callers must check
/// [echoLyricsCacheAllowed] first — incognito, guest and
/// unloaded-identity contexts never touch this cache.
///
/// Bounds: each entry is capped at [echoLyricsMaxBytes],
/// the whole cache at [maxEntries] / [maxTotalBytes] with
/// least-recently-modified eviction. Writes are atomic
/// (temp file + rename) so a crash cannot leave a torn
/// sidecar; a corrupt entry is deleted on read and treated
/// as absent. No network, no logging of lyric text.
class EchoLyricsSidecarCache {
  EchoLyricsSidecarCache({
    required Future<Directory> Function() directoryProvider,
    this.maxEntries = 200,
    this.maxTotalBytes = 8 * 1024 * 1024,
  }) : _directoryProvider = directoryProvider;

  final Future<Directory> Function() _directoryProvider;
  final int maxEntries;
  final int maxTotalBytes;

  static final _keyRe = RegExp(r'^[0-9a-f]{64}$');

  /// Profile-scoped cache key. Inputs are hashed, never
  /// stored: the sidecar contains lyric text only.
  static String keyFor({
    required String profileId,
    required String extensionKey,
    required String trackId,
  }) => sha256
      .convert(utf8.encode('v1\u0000$profileId\u0000$extensionKey\u0000$trackId'))
      .toString();

  Future<File?> _fileFor(String key) async {
    // The key is a hash we minted; anything else is refused
    // outright so a crafted key can never traverse paths.
    if (!_keyRe.hasMatch(key)) return null;
    final dir = await _directoryProvider();
    return File('${dir.path}/$key.lrc');
  }

  Future<EchoLyrics?> read(String key) async {
    final file = await _fileFor(key);
    if (file == null) return null;
    try {
      if (!await file.exists()) return null;
      // Size is checked before reading: a bloated or
      // replaced file is never loaded into memory whole.
      if (await file.length() > echoLyricsMaxBytes) {
        await file.delete();
        return null;
      }
      final parsed = parseEchoLyricsBytes(await file.readAsBytes());
      if (parsed == null) {
        await file.delete(); // self-heal a corrupt sidecar
      }
      return parsed;
    } on FileSystemException {
      return null;
    }
  }

  /// Stores [lyrics] as a canonical `.lrc` sidecar.
  /// Returns false when the serialised form exceeds the
  /// per-entry cap or the write fails; the previous entry,
  /// if any, is left untouched on failure.
  Future<bool> write(String key, EchoLyrics lyrics) async {
    final file = await _fileFor(key);
    if (file == null) return false;
    final body = utf8.encode(lyrics.toLrc());
    if (body.length > echoLyricsMaxBytes) return false;
    try {
      await file.parent.create(recursive: true);
      final tmp = File(
        '${file.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
      );
      await tmp.writeAsBytes(body, flush: true);
      await tmp.rename(file.path);
      await _prune(file.parent);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> remove(String key) async {
    final file = await _fileFor(key);
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Best effort: a stuck file is bounded by prune.
    }
  }

  Future<void> _prune(Directory dir) async {
    final entries = <(File, int, DateTime)>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.lrc')) continue;
      final stat = await entity.stat();
      entries.add((entity, stat.size, stat.modified));
    }
    entries.sort((a, b) => a.$3.compareTo(b.$3)); // oldest first
    var total = entries.fold<int>(0, (sum, e) => sum + e.$2);
    var count = entries.length;
    for (final (file, size, _) in entries) {
      if (count <= maxEntries && total <= maxTotalBytes) break;
      try {
        await file.delete();
        count--;
        total -= size;
      } on FileSystemException {
        // Keep pruning the rest.
      }
    }
  }
}
