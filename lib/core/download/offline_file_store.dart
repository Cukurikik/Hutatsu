import 'dart:io';
import '../logging/error_reporting.dart';

/// Verified offline-file primitives (P0 RB5 download/storage).
///
/// The chapter/episode downloaders already stage into `.part`
/// and rename, but three honest-state gaps remained: a write
/// that fails because storage is full or refused surfaced as
/// a raw OS message, a "done" file was never read back, and a
/// delete that left the file behind still removed the record
/// so the space never came back and nobody was told. These
/// helpers close exactly those gaps and are shared by the
/// download paths; they never swallow a storage failure.

enum OfflineStorageFailure { full, refused, other }

class OfflineStorageException implements Exception {
  const OfflineStorageException(this.failure, this.message);

  final OfflineStorageFailure failure;
  final String message;

  @override
  String toString() => message;
}

/// Maps a filesystem failure to an honest, user-readable
/// storage error. ENOSPC (28) is full; EACCES/EPERM (13/1)
/// and read-only filesystem (30) are refused. Anything else
/// keeps its OS message, trimmed.
OfflineStorageException classifyStorageError(Object error) {
  if (error is OfflineStorageException) return error;
  if (error is FileSystemException) {
    final code = error.osError?.errorCode;
    if (code == 28) {
      return const OfflineStorageException(
        OfflineStorageFailure.full,
        'Storage full — free up space and retry',
      );
    }
    if (code == 13 || code == 1 || code == 30) {
      return const OfflineStorageException(
        OfflineStorageFailure.refused,
        'Storage refused the write — check the download folder',
      );
    }
  }
  final msg = error.toString().replaceFirst('Exception: ', '');
  final first = msg.split('\n').first;
  return OfflineStorageException(
    OfflineStorageFailure.other,
    first.length > 120 ? '${first.substring(0, 117)}…' : first,
  );
}

/// Writes [bytes] to [file] via a `.part` sibling, flushes,
/// renames into place and reads the length back. A truncated
/// or refused write throws [OfflineStorageException] and
/// leaves no `.part` behind, so a retry never mistakes a
/// partial file for a finished download. Returns bytes on
/// disk, verified equal to [bytes] length.
int _partCounter = 0;

Future<int> writeOfflineFileVerified(File file, List<int> bytes) async {
  if (bytes.isEmpty) {
    // An empty payload renamed into place used to survive as
    // a phantom download after the read-back threw.
    throw const OfflineStorageException(
      OfflineStorageFailure.other,
      'Downloaded file is empty',
    );
  }
  // Unique staging name: concurrent writes to the same target
  // (chapter retry + backup copy) must not share one `.part`
  // and rename each other's bytes into place.
  final part = File(
    '${file.path}.${DateTime.now().microsecondsSinceEpoch}'
    '-${_partCounter++}.part',
  );
  try {
    await file.parent.create(recursive: true);
    await part.writeAsBytes(bytes, flush: true);
    // Verify the staging file before the rename: verifying
    // the target afterwards races a concurrent writer that
    // legitimately replaced it with a different payload.
    final onDisk = await offlineFileBytes(part);
    if (onDisk != bytes.length) {
      throw OfflineStorageException(
        OfflineStorageFailure.other,
        'Downloaded file is incomplete ($onDisk of ${bytes.length} bytes)',
      );
    }
    await part.rename(file.path);
    return onDisk;
  } catch (e) {
    try {
      if (await part.exists()) await part.delete();
    } catch (e) {
      ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'download');
    }
    throw classifyStorageError(e);
  }
}

/// Bytes of a downloaded file read back from disk; throws an
/// honest error when the file is missing or empty, so
/// "downloaded" never means a phantom record.
Future<int> offlineFileBytes(File file) async {
  try {
    if (!await file.exists()) {
      throw const OfflineStorageException(
        OfflineStorageFailure.other,
        'Downloaded file is missing from storage',
      );
    }
    final length = await file.length();
    if (length <= 0) {
      throw const OfflineStorageException(
        OfflineStorageFailure.other,
        'Downloaded file is empty',
      );
    }
    return length;
  } on OfflineStorageException {
    rethrow;
  } catch (e) {
    throw classifyStorageError(e);
  }
}

/// Deletes [file] and verifies it is gone, returning the
/// bytes freed. A file that survives the delete throws, so
/// callers keep the record and tell the user instead of
/// claiming the space came back.
Future<int> deleteOfflineFileVerified(File file) async {
  int freed;
  try {
    freed = await file.exists() ? await file.length() : 0;
    if (freed > 0 || await file.exists()) await file.delete();
    // Staging leftovers beside the file are the same
    // download's space; deleting the record must return
    // it. Only this file's own staging shapes count: the
    // legacy bare `<name>.part` and the verified-write
    // `<name>.<micros>-<counter>.part`. A loose prefix
    // match also deleted another download's staging
    // (`ep1.mp4.extra.<micros>-0.part` belongs to
    // `ep1.mp4.extra`, not `ep1.mp4`), killing its
    // in-flight write and crediting its bytes here.
    final parent = file.parent;
    if (await parent.exists()) {
      final name = file.uri.pathSegments.last;
      final staging = RegExp(
        '^${RegExp.escape(name)}(?:\\.\\d+-\\d+)?\\.part\$',
      );
      await for (final entity in parent.list()) {
        if (entity is File &&
            staging.hasMatch(entity.uri.pathSegments.last)) {
          try {
            final stagingBytes = await entity.length();
            await entity.delete();
            freed += stagingBytes;
          } on FileSystemException {
            // Vanished under us (its writer renamed or
            // cleaned it): not this delete's failure, and
            // its bytes were never freed by us.
          }
        }
      }
    }
  } catch (e) {
    throw classifyStorageError(e);
  }
  if (await file.exists()) {
    throw const OfflineStorageException(
      OfflineStorageFailure.refused,
      'Storage refused the delete — the file is still there',
    );
  }
  return freed;
}

/// Total bytes under [dir], 0 when missing/unreadable. Used
/// to prove space actually returns after a delete.
Future<int> offlineDirBytes(Directory dir) async {
  var total = 0;
  try {
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (e) {
          ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'download');
        }
      }
    }
  } catch (_) {
    return 0;
  }
  return total;
}

/// Throws an honest full-storage error when [freeBytes] is
/// known and smaller than [neededBytes]. Unknown free space
/// (null) never blocks a download on a guess.
void ensureOfflineSpace({int? freeBytes, required int neededBytes}) {
  if (freeBytes != null && neededBytes > 0 && freeBytes < neededBytes) {
    throw const OfflineStorageException(
      OfflineStorageFailure.full,
      'Storage full — free up space and retry',
    );
  }
}

/// Plain-path file still on disk after a delete attempt, or
/// null when gone / not a plain path (SAF content:// existence
/// is the native side's word, not guessed here).
Future<File?> survivingPlainFile(String? fp) async {
  if (fp == null || fp.isEmpty || fp.startsWith('content://')) {
    return null;
  }
  try {
    final f = File(fp);
    return await f.exists() ? f : null;
  } catch (_) {
    return null;
  }
}
