import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:background_downloader/background_downloader.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../app_config.dart';
import '../download/offline_file_store.dart';
import '../platform/apple_tv.dart';
import '../platform/app_paths.dart';
import 'backup_payload.dart';
import '../logging/error_reporting.dart';

export 'backup_payload.dart' show decodeBackupBytes;

// ── Pure helpers (tested) ─────────────────────────────────────────────────────

/// Largest backup file restore will read into memory. The
/// picker deliberately accepts ANY file (see [BackupFile.import]),
/// and the encrypted-envelope cap (48 MiB) only ran AFTER the
/// whole file was already read - so picking a multi-GB video
/// by mistake OOM-killed the app instead of showing "couldn't
/// read that backup". Same 48 MiB ceiling as the envelope, so
/// a UTF-16 re-save (double bytes) of a max-size plaintext
/// backup still fits.
const int maxBackupFileBytes = 48 * 1024 * 1024;

/// Throws an honest [FormatException] when [length] exceeds
/// the restore cap. Checked from the file length BEFORE
/// reading, and again on the bytes actually read (a file can
/// grow between stat and read).
void ensureBackupWithinCap(int length, {int maxBytes = maxBackupFileBytes}) {
  if (length > maxBytes) {
    throw const FormatException('Backup file is too large to restore');
  }
}

/// Export-side twin of [ensureBackupWithinCap]: a backup
/// written larger than the restore cap could never be
/// restored - the TV restore list drops it (isi ulang 25)
/// and the picker refuses it (isi ulang 24) - yet export
/// reported success and the user only found out months
/// later. Refuse before anything is written, honestly.
/// Portable export is NOT capped here: its CSV/JSON tables
/// are read by other tools, not by restore.
void ensureBackupExportWithinCap(
  int length, {
  int maxBytes = maxBackupFileBytes,
}) {
  if (length > maxBytes) {
    throw const OfflineStorageException(
      OfflineStorageFailure.other,
      'Backup is too large to restore later — nothing was saved',
    );
  }
}

/// Reads [file] only when it fits the restore cap; an
/// oversized file is refused from its length, never loaded.
Future<Uint8List> readBackupFileBytes(
  File file, {
  int maxBytes = maxBackupFileBytes,
}) async {
  ensureBackupWithinCap(await file.length(), maxBytes: maxBytes);
  final bytes = await file.readAsBytes();
  ensureBackupWithinCap(bytes.length, maxBytes: maxBytes);
  return bytes;
}

/// Returns a file name like `hutatsu-backup-20260702-090507.json`, or
/// `hutatsu-backup-20260702-090507-encrypted.json` for an encrypted
/// envelope — still `.json` so pickers and the TV local scan list it.
/// Seconds are part of the name: minute precision made two backups
/// taken within one minute share one name, so the second silently
/// overwrote the first in Downloads and in the local backup dir.
String backupFileName(DateTime now, {bool encrypted = false}) {
  final y  = now.year.toString().padLeft(4, '0');
  final mo = now.month.toString().padLeft(2, '0');
  final d  = now.day.toString().padLeft(2, '0');
  final h  = now.hour.toString().padLeft(2, '0');
  final mi = now.minute.toString().padLeft(2, '0');
  final se = now.second.toString().padLeft(2, '0');
  return 'hutatsu-backup-$y$mo$d-$h$mi$se${encrypted ? '-encrypted' : ''}.json';
}

/// [name] itself when [exists] says it is free, otherwise the
/// first `name-2`, `name-3`, ... variant (suffix before the
/// extension) that is free. Two saves in the same second — a
/// double tap, a retry, an export loop — must never overwrite
/// the backup that is already on disk.
String uniqueBackupFileName(String name, bool Function(String) exists) {
  if (!exists(name)) return name;
  final dot = name.lastIndexOf('.');
  final stem = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  for (var n = 2; ; n++) {
    final candidate = '$stem-$n$ext';
    if (!exists(candidate)) return candidate;
  }
}

/// Whether [name] already sits in any of [dirs]. The save path
/// must check every place a previous save can have landed —
/// tmp staging, the app-private local copy AND public
/// Downloads — because a successful move to shared storage
/// empties tmp: checking tmp/local only let a second save in
/// the same second (double tap, retry, portable-export loop)
/// reuse the name and overwrite the backup already in
/// Downloads/Hutatsu. The match is case-insensitive: a copy
/// that passed through a Windows editor, a file manager or
/// case-insensitive shared storage can sit there as
/// `...090507.JSON` (or all-caps), and on such storage
/// saving the lower-case name overwrites it; everywhere it
/// would at least duplicate the restore-list row.
bool backupFileExistsInDirs(String name, Iterable<Directory> dirs) {
  final wanted = name.toLowerCase();
  for (final d in dirs) {
    if (File('${d.path}/$name').existsSync()) return true;
    try {
      for (final e in d.listSync()) {
        if (e.uri.pathSegments.last.toLowerCase() == wanted) {
          return true;
        }
      }
    } catch (e) {
      ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'backup');
    }
  }
  return false;
}

/// Newest-first order for backup file *names* (basenames, never
/// full paths: the restore list mixes the app-private dir with
/// public Downloads folders, and comparing full paths sorts by
/// directory prefix before the timestamp is ever reached, so an
/// older backup could sit first and take TV autofocus). Within
/// one second the `-2`/`-3` unique suffix is the newer save, but
/// plain string order puts `-2.json` after `.json` ('-' < '.'),
/// so the sequence is compared numerically. Legacy minute-only
/// names sort as second :00; undated names go last, name-desc.
int compareBackupFileNamesNewestFirst(String a, String b) {
  final ka = _backupNameKey(a);
  final kb = _backupNameKey(b);
  final byTime = kb.$1.compareTo(ka.$1);
  if (byTime != 0) return byTime;
  final bySeq = kb.$2.compareTo(ka.$2);
  if (bySeq != 0) return bySeq;
  return b.compareTo(a);
}

(String, int) _backupNameKey(String name) {
  final m = RegExp(
    r'-(\d{8})-(\d{4})(\d{2})?(?:-encrypted)?(?:-(\d+))?\.json$',
    caseSensitive: false,
  ).firstMatch(name);
  if (m == null) return ('', 0);
  final stamp = '${m[1]}${m[2]}${m[3] ?? '00'}';
  return (stamp, int.tryParse(m[4] ?? '') ?? 1);
}

/// Merges backup files found in several directories into the
/// restore list: `.json` only, non-empty and within the
/// restore cap only, de-duped by file
/// name case-insensitively (a `.JSON`/all-caps copy of the same
/// backup is the same row, not a second identical-looking
/// restore entry), newest first. A zero-byte file (interrupted copy/move)
/// must never enter the list: as the newest entry it would take
/// TV autofocus and fail restore, and as a same-name copy in a
/// higher-priority dir it would shadow a good copy below it.
/// An over-cap file is the same trap since the size cap: it
/// can never restore ([readBackupFileBytes] refuses it), so
/// listing it only autofocuses a guaranteed failure and lets
/// an oversized same-name copy shadow a restorable one.
/// A file whose size cannot be stat'ed (scoped storage) is kept:
/// listing it is no worse than before, dropping it could hide
/// the only copy. [dirsLowToHighPriority] is ordered so a later
/// directory wins a name clash. The app-private copy must win
/// over public Downloads: it is always readable without a
/// storage permission, while the Downloads copy can sit in
/// scoped storage the app cannot read back — listing that one
/// made TV restore fail with "couldn't read that backup"
/// even though a readable copy of the same backup existed.
List<File> mergeLocalBackupFiles(
  Iterable<Iterable<File>> dirsLowToHighPriority,
) {
  final found = <String, File>{};
  for (final files in dirsLowToHighPriority) {
    for (final e in files) {
      if (!e.path.toLowerCase().endsWith('.json')) continue;
      try {
        final length = e.lengthSync();
        if (length == 0 || length > maxBackupFileBytes) continue;
      } catch (e) {
        ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'backup');
      }
      found[e.uri.pathSegments.last.toLowerCase()] = e;
    }
  }
  return found.values.toList()
    ..sort(
      (a, b) => compareBackupFileNamesNewestFirst(
        a.uri.pathSegments.last,
        b.uri.pathSegments.last,
      ),
    );
}

/// Friendly label for a backup file name, e.g.
/// `2026-07-02 09:05:07`, `2026-07-02 09:05:07 #2` for a
/// same-second unique suffix, `... (encrypted)` for an
/// encrypted envelope; legacy minute-only names keep minute
/// precision and undated names fall back to the raw name.
/// Seconds/suffix/encrypted must show: the TV restore list
/// otherwise shows identical rows for backups taken within
/// one minute, and the user cannot tell which one (or which
/// kind) they are about to restore.
String backupFileLabel(String name) {
  final m = RegExp(
    r'-(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})(\d{2})?'
    r'(-encrypted)?(?:-(\d+))?\.json$',
    caseSensitive: false,
  ).firstMatch(name);
  if (m == null) return name;
  final seconds = m[6] == null ? '' : ':${m[6]}';
  final seq = m[8] == null ? '' : ' #${m[8]}';
  final encrypted = m[7] == null ? '' : ' (encrypted)';
  return '${m[1]}-${m[2]}-${m[3]} ${m[4]}:${m[5]}$seconds'
      '$seq$encrypted';
}

/// File name for one portable-export file, e.g.
/// `hutatsu-export-20260702-090507-library_myList.csv`. The exporter's
/// bare [name] is kept as the suffix so tables stay recognisable.
/// Seconds included for the same reason as [backupFileName]: two
/// exports within one minute must not overwrite each other.
String portableExportFileName(DateTime now, String name) {
  final y  = now.year.toString().padLeft(4, '0');
  final mo = now.month.toString().padLeft(2, '0');
  final d  = now.day.toString().padLeft(2, '0');
  final h  = now.hour.toString().padLeft(2, '0');
  final mi = now.minute.toString().padLeft(2, '0');
  final se = now.second.toString().padLeft(2, '0');
  return 'hutatsu-export-$y$mo$d-$h$mi$se-$name';
}

/// Decodes [raw] as JSON and asserts it is a JSON object.
/// A leading UTF-8 BOM is stripped first: backups that passed
/// through a Windows editor or another app's exporter carry one,
/// and [jsonDecode] rejects it, which made a perfectly good
/// backup report "not valid JSON" on restore.
/// Throws [FormatException] if the string is not valid JSON or not an object.
/// [parseBackupJson] over raw file bytes (see
/// [decodeBackupBytes] for the encodings accepted).
Map<String, Object?> parseBackupBytes(List<int> bytes) {
  ensureBackupWithinCap(bytes.length);
  return parseBackupJson(decodeBackupBytes(bytes));
}

Map<String, dynamic> parseBackupJson(String raw) {
  final dynamic decoded;
  try {
    decoded = jsonDecode(raw.startsWith('\uFEFF') ? raw.substring(1) : raw);
  } catch (_) {
    throw const FormatException('Backup file is not valid JSON');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Backup JSON must be a JSON object, not an array or primitive');
  }
  return decoded;
}

/// Saves portable-export [files] one by one through [save],
/// returning the paths that landed, in order. A file whose
/// save throws (empty contents, verified-write failure,
/// incomplete shared-storage copy) or returns null is
/// skipped and the rest still save: the loop this replaces
/// let the first throw abort the whole export, so files
/// after the failure never landed while the caller reported
/// "couldn't save" even though earlier files already had -
/// and a retry then duplicated those. An empty result still
/// means nothing saved, which the caller reports honestly.
Future<List<String>> savePortableExportFiles(
  List<({String name, String contents})> files,
  Future<String?> Function(String name, String contents) save,
) async {
  final saved = <String>[];
  for (final f in files) {
    try {
      final path = await save(f.name, f.contents);
      if (path != null) saved.add(path);
    } catch (e) {
      ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'backup');
    }
  }
  return saved;
}

// ── Transport class ───────────────────────────────────────────────────────────

class BackupFile {
  /// Encodes [payload] as JSON and saves it into the public
  /// **Downloads/Hutatsu** folder so the user can find it in their file
  /// manager. Returns the saved public path, or `null` if the move to shared
  /// storage failed.
  Future<String?> export(
    Map<String, dynamic> payload, {
    bool keepLocalCopy = false,

    /// Overrides the backup file name (account data export, B16);
    /// the payload is still written as one JSON document.
    String? fileName,
  }) async {
    final bytes = utf8.encode(jsonEncode(payload));
    ensureBackupExportWithinCap(bytes.length);
    return _saveBytes(
      fileName ?? backupFileName(DateTime.now()),
      bytes,
      keepLocalCopy: keepLocalCopy,
    );
  }

  /// Saves exact encrypted-envelope [bytes] (never re-encoded, so the
  /// SHA-256 pin shown to the user matches the file byte for byte).
  Future<String?> exportEncrypted(
    Uint8List bytes, {
    bool keepLocalCopy = false,
  }) async {
    // The envelope creator already caps at the same ceiling;
    // this keeps the file transport honest on its own, so no
    // caller can save an envelope restore will refuse.
    ensureBackupExportWithinCap(bytes.length);
    return _saveBytes(
      backupFileName(DateTime.now(), encrypted: true),
      bytes,
      keepLocalCopy: keepLocalCopy,
    );
  }

  /// Saves every portable-export file into Downloads/Hutatsu.
  /// Returns the saved paths; a file that cannot be saved is
  /// skipped, so the caller can report how many landed.
  Future<List<String>> exportPortable(
    List<({String name, String contents})> files, {
    bool keepLocalCopy = false,
  }) {
    final now = DateTime.now();
    return savePortableExportFiles(
      files,
      (name, contents) => _saveBytes(
        portableExportFileName(now, name),
        utf8.encode(contents),
        keepLocalCopy: keepLocalCopy,
      ),
    );
  }

  Future<String?> _saveBytes(
    String name,
    List<int> bytes, {
    bool keepLocalCopy = false,
  }) async {
    if (bytes.isEmpty) {
      throw const OfflineStorageException(
        OfflineStorageFailure.other,
        'Backup is empty — nothing was saved',
      );
    }
    final tmpDir  = await getTemporaryDirectory();
    // One name for tmp staging, the local copy and shared
    // storage, uniquified against everything already on disk
    // so this save can never overwrite an earlier backup.
    Directory? localDir;
    if (keepLocalCopy) {
      try {
        localDir = await _localBackupDir();
      } catch (e) {
        ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'backup');
      }
    }
    final uniqueName = uniqueBackupFileName(
      name,
      (candidate) => backupFileExistsInDirs(candidate, [
        tmpDir,
        ?localDir,
        // Where moveFileToSharedStorage lands the file; a
        // previous same-second save is already there even
        // though tmp was emptied by the move. Best-effort on
        // scoped storage (existsSync false when unreadable).
        Directory('/storage/emulated/0/Download/$kDownloadsFolder'),
      ]),
    );
    final file    = File('${tmpDir.path}/$uniqueName');
    // Verified write (.part -> flush -> rename -> read-back length):
    // a truncated or refused backup must fail here, honestly, not
    // surface months later as an unrestorable file in Downloads.
    await writeOfflineFileVerified(file, bytes);

    // TV boxes usually have no document-picker UI, so restore-from-file can't
    // browse public Downloads. Keep an app-private, always-readable copy (no
    // storage permission needed) that [listLocalBackups] can enumerate. Only
    // done when the caller asks (TV) — phone exports are byte-identical.
    String? localCopyPath;
    if (localDir != null) {
      try {
        final copy = File('${localDir.path}/$uniqueName');
        await writeOfflineFileVerified(copy, bytes);
        localCopyPath = copy.path;
      } catch (e) {
        ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'backup');
      }
    }

    // Move into public Downloads/Hutatsu for the user's file manager. On TV
    // boxes this often has no shared-storage target and returns null/throws —
    // in which case the app-private copy above is the saved backup, so report
    // its path (restore-from-file lists it) instead of failing. On a phone
    // (keepLocalCopy == false) localCopyPath is null, so this is byte-identical.
    if (isAppleTv) return localCopyPath;
    try {
      final shared = await FileDownloader().moveFileToSharedStorage(
        file.path,
        SharedStorage.downloads,
        directory: kDownloadsFolder,
      );
      if (shared != null && shared.isNotEmpty) {
        // A plain path can be read back: only claim success when the
        // file in shared storage really holds every byte. A content://
        // result cannot be stat'ed from Dart and is taken as-is.
        if (!shared.contains('://')) {
          final onDisk = await offlineFileBytes(File(shared));
          if (onDisk != bytes.length) {
            throw OfflineStorageException(
              OfflineStorageFailure.other,
              'Backup file is incomplete ($onDisk of ${bytes.length} bytes)',
            );
          }
        }
        return shared;
      }
    } catch (e) {
      ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'backup');
    }
    return localCopyPath;
  }

  /// App-private backups directory (Caches on Apple TV, external storage on Android).
  Future<Directory?> _localBackupDir() async {
    if (isAppleTv) {
      return writableAppSubdir('backups');
    }
    final ext = await getExternalStorageDirectory();
    if (ext == null) return null;
    final dir = Directory('${ext.path}/backups');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// Backup files this app can read back without a document picker, newest
  /// first. Scans the public Downloads folders (legacy, then Hutatsu) plus
  /// the app-private backups dir, merged by [mergeLocalBackupFiles] with
  /// the app-private copy winning a name clash: it is always readable,
  /// while a Downloads copy may be scoped-storage unreadable on TV.
  /// Used by the TV restore flow in place of the (usually absent)
  /// system file picker.
  Future<List<File>> listLocalBackups() async {
    List<File> scan(Directory? d) {
      if (d == null || !d.existsSync()) return const [];
      try {
        return [for (final e in d.listSync()) if (e is File) e];
      } catch (_) {
        return const []; // unreadable dir (scoped storage) — skip
      }
    }

    return mergeLocalBackupFiles([
      scan(Directory('/storage/emulated/0/Download/$kLegacyDownloadsFolder')),
      scan(Directory('/storage/emulated/0/Download/$kDownloadsFolder')),
      scan(await _localBackupDir()),
    ]);
  }

  /// Reads and parses a backup [file] chosen from [listLocalBackups].
  Future<Map<String, dynamic>> readBackup(File file) async =>
      {...parseBackupBytes(await readBackupFileBytes(file))};

  /// Exact bytes of a backup [file] (encrypted envelope or legacy).
  Future<Uint8List> readBackupBytes(File file) => readBackupFileBytes(file);

  /// Opens the system file picker (JSON filter), reads the chosen file, and
  /// returns the parsed map. Returns `null` if the user cancels.
  Future<Map<String, dynamic>?> import() async {
    // Pick ANY file rather than FileType.custom + ['json']: Android's document
    // picker greys out .json on many devices (its MIME map doesn't tag them),
    // which makes the backup impossible to select — the #1 "restore doesn't
    // work" cause. The content is validated by parseBackupJson/unwrapPayload
    // right after reading, so allowing any file is safe (bad picks get a clear
    // "isn't a Hutatsu backup" error).
    final picked = await FilePicker.pickFile();
    if (picked == null) return null;

    final bytes = picked.path != null
        ? await readBackupFileBytes(File(picked.path!))
        : await _pickedBytesCapped(picked);
    return {...parseBackupBytes(bytes)};
  }

  /// Like [import] but returns the exact picked bytes, so the caller
  /// can route an encrypted envelope vs a legacy plaintext backup
  /// without re-encoding (the SHA-256 pin must match the file).
  /// Returns `null` if the user cancels.
  Future<Uint8List?> importRaw() async {
    final picked = await FilePicker.pickFile();
    if (picked == null) return null;
    if (picked.path != null) {
      return readBackupFileBytes(File(picked.path!));
    }
    return _pickedBytesCapped(picked);
  }

  /// Picker bytes with no file path (web/content-uri): the
  /// declared size is checked before loading, and the loaded
  /// length again after, so an oversized pick is refused
  /// instead of OOM-killing restore.
  Future<Uint8List> _pickedBytesCapped(PlatformFile picked) async {
    ensureBackupWithinCap(await picked.length());
    final bytes = await picked.readAsBytes();
    ensureBackupWithinCap(bytes.length);
    return bytes;
  }
}
