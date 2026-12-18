import 'dart:convert';
import 'dart:io';

import 'package:hutatsu/core/extensions/official_plugin_index.dart';

/// Generates `plugins/official/index.json` (schema v2, with
/// `entrySha256`) from `plugins/official/registry.json` plus the exact
/// seed artifact/entry bytes. Hashes are computed from bytes here; the
/// registry never carries a hash.
///
/// Usage (from repo root):
///   dart run tool/generate_official_plugin_index.dart
///       Regenerate index.json with a fresh generatedAt (atomic write).
///   dart run tool/generate_official_plugin_index.dart --check
///       Prove the committed index matches registry + seed hashes
///       without writing. Freshness is not judged here.
///   dart run tool/generate_official_plugin_index.dart --check-fresh
///       Exit 3 when scheduled republish is due (index age >= 21 days;
///       the app refuses indexes older than 30 days).
///
/// Fail-closed: symlink seed paths, paths escaping plugins/official,
/// oversized files, and any registry/index validation error abort
/// without writing. No credentials are read or needed.
Future<void> main(List<String> args) async {
  final mode = args.isEmpty ? 'write' : args.single;
  if (!{'write', '--check', '--check-fresh'}.contains(mode)) {
    stderr.writeln('usage: generate_official_plugin_index.dart '
        '[--check|--check-fresh]');
    exitCode = 64;
    return;
  }

  final root = Directory.current;
  final officialDir = Directory('${root.path}/plugins/official');
  try {
    final resolvedOfficial = officialDir.resolveSymbolicLinksSync();
    final expectedOfficial =
        Directory('${root.resolveSymbolicLinksSync()}/plugins/official')
            .path;
    if (resolvedOfficial != expectedOfficial) {
      throw const OfficialPluginIndexException(
        OfficialPluginIndexReject.badPath,
        'plugins/official must resolve inside the repo (no symlinks)',
      );
    }

    List<int> readSeed(String relativePath, int maxBytes) {
      final file = File('${officialDir.path}/$relativePath');
      if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        throw OfficialPluginIndexException(
          OfficialPluginIndexReject.badPath,
          'seed file missing or not a regular file: $relativePath',
        );
      }
      final resolved = file.resolveSymbolicLinksSync();
      if (!resolved.startsWith('$resolvedOfficial/')) {
        throw OfficialPluginIndexException(
          OfficialPluginIndexReject.badPath,
          'seed file escapes plugins/official: $relativePath',
        );
      }
      if (file.lengthSync() > maxBytes) {
        throw OfficialPluginIndexException(
          OfficialPluginIndexReject.tooLarge,
          'seed file exceeds size cap: $relativePath',
        );
      }
      return file.readAsBytesSync();
    }

    final registryBytes = readSeed('registry.json', officialPluginIndexMaxBytes);
    final registry = jsonDecode(utf8.decode(registryBytes));
    final artifactBytesByPath = <String, List<int>>{};
    final entryBytesByPath = <String, List<int>>{};
    if (registry is Map && registry['plugins'] is List) {
      for (final plugin in registry['plugins'] as List) {
        if (plugin is Map) {
          final artifactPath = plugin['artifactPath'];
          final entryPath = plugin['entryPath'];
          if (artifactPath is String) {
            artifactBytesByPath[artifactPath] =
                readSeed(artifactPath, officialPluginArtifactMaxBytes);
          }
          if (entryPath is String) {
            entryBytesByPath[entryPath] =
                readSeed(entryPath, officialPluginEntryMaxBytes);
          }
        }
      }
    }

    final indexFile = File('${officialDir.path}/index.json');

    if (mode == '--check-fresh') {
      final existingBytes =
          readSeed('index.json', officialPluginIndexMaxBytes);
      final raw = jsonDecode(utf8.decode(existingBytes));
      if (raw is! Map || raw['generatedAt'] is! String) {
        throw const OfficialPluginIndexException(
          OfficialPluginIndexReject.badGeneratedAt,
          'committed index has no generatedAt',
        );
      }
      // Judge staleness ourselves so an overdue index reports "due"
      // instead of throwing staleIndex: parse as of its own generatedAt.
      final existing = parseOfficialPluginIndex(
        existingBytes,
        now: DateTime.parse(raw['generatedAt'] as String),
      );
      final now = DateTime.now().toUtc();
      stdout.writeln('generatedAt=${existing.generatedAt.toIso8601String()} '
          'republishDueAt=${existing.republishDueAt.toIso8601String()} '
          'expiresAt=${existing.expiresAt.toIso8601String()}');
      if (existing.republishDue(now)) {
        stderr.writeln('REPUBLISH DUE: official index must be republished '
            'before ${existing.expiresAt.toIso8601String()}');
        exitCode = 3;
      }
      return;
    }

    if (mode == '--check') {
      final existingBytes =
          readSeed('index.json', officialPluginIndexMaxBytes);
      final existing = jsonDecode(utf8.decode(existingBytes));
      if (existing is! Map || existing['generatedAt'] is! String) {
        throw const OfficialPluginIndexException(
          OfficialPluginIndexReject.badGeneratedAt,
          'committed index has no generatedAt',
        );
      }
      final generatedAt = DateTime.parse(existing['generatedAt'] as String);
      final rebuilt = buildOfficialPluginIndex(
        registryBytes: registryBytes,
        artifactBytesByPath: artifactBytesByPath,
        entryBytesByPath: entryBytesByPath,
        generatedAt: generatedAt,
      );
      final rebuiltBytes = encodeOfficialPluginIndex(rebuilt);
      if (!_bytesEqual(rebuiltBytes, existingBytes)) {
        stderr.writeln('index.json does not match registry + seed bytes; '
            'regenerate it');
        exitCode = 1;
        return;
      }
      stdout.writeln('official index v2 check OK '
          '(${(rebuilt['plugins'] as List).length} plugin(s), '
          'entrySha256 bound)');
      return;
    }

    final document = buildOfficialPluginIndex(
      registryBytes: registryBytes,
      artifactBytesByPath: artifactBytesByPath,
      entryBytesByPath: entryBytesByPath,
      generatedAt: DateTime.now().toUtc(),
    );
    final bytes = encodeOfficialPluginIndex(document);
    // Atomic write: exclusive temp file in the same directory, flush,
    // then rename over index.json.
    final temp = File(
      '${officialDir.path}/.index.json.tmp.$pid',
    );
    temp.createSync(exclusive: true);
    try {
      temp.writeAsBytesSync(bytes, flush: true);
      temp.renameSync(indexFile.path);
    } catch (_) {
      if (temp.existsSync()) temp.deleteSync();
      rethrow;
    }
    stdout.writeln('wrote plugins/official/index.json '
        '(generatedAt=${document['generatedAt']}, '
        '${(document['plugins'] as List).length} plugin(s))');
  } on OfficialPluginIndexException catch (e) {
    stderr.writeln('official index generation refused: $e');
    exitCode = 1;
  } on FileSystemException catch (e) {
    stderr.writeln('official index generation failed: ${e.message}');
    exitCode = 1;
  }
}

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
