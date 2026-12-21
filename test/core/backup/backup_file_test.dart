import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_file.dart';
import 'package:hutatsu/core/download/offline_file_store.dart';

void main() {
  test('backupFileName formats date + time with seconds', () {
    expect(backupFileName(DateTime(2026, 7, 2, 9, 5, 7)),
        'hutatsu-backup-20260702-090507.json');
    // Two backups in one minute no longer share a name.
    expect(
      backupFileName(DateTime(2026, 7, 2, 9, 5, 7)),
      isNot(backupFileName(DateTime(2026, 7, 2, 9, 5, 8))),
    );
  });
  test('encrypted backupFileName is marked but still .json', () {
    expect(
      backupFileName(DateTime(2026, 7, 2, 9, 5, 7), encrypted: true),
      'hutatsu-backup-20260702-090507-encrypted.json',
    );
  });
  test('portableExportFileName carries seconds too', () {
    expect(
      portableExportFileName(
        DateTime(2026, 7, 2, 9, 5, 7),
        'library_myList.csv',
      ),
      'hutatsu-export-20260702-090507-library_myList.csv',
    );
  });
  test('uniqueBackupFileName suffixes before the extension', () {
    final taken = {
      'hutatsu-backup-20260702-090507.json',
      'hutatsu-backup-20260702-090507-2.json',
    };
    expect(
      uniqueBackupFileName(
        'hutatsu-backup-20260702-090507.json',
        taken.contains,
      ),
      'hutatsu-backup-20260702-090507-3.json',
    );
    expect(
      uniqueBackupFileName('free.json', taken.contains),
      'free.json',
    );
    expect(
      uniqueBackupFileName('noext', {'noext'}.contains),
      'noext-2',
    );
  });
  test('same-second backups both survive on real disk', () async {
    final dir = await Directory.systemTemp.createTemp('hutatsu-bk-');
    addTearDown(() => dir.delete(recursive: true));
    final name = backupFileName(DateTime(2026, 7, 2, 9, 5, 7));
    Future<String> save(List<int> bytes) async {
      final unique = uniqueBackupFileName(
        name,
        (c) => File('${dir.path}/$c').existsSync(),
      );
      await writeOfflineFileVerified(File('${dir.path}/$unique'), bytes);
      return unique;
    }

    final first = await save([1, 2, 3]);
    final second = await save([4, 5, 6, 7]);
    expect(first, name);
    expect(second, 'hutatsu-backup-20260702-090507-2.json');
    expect(await File('${dir.path}/$first').readAsBytes(), [1, 2, 3]);
    expect(
      await File('${dir.path}/$second').readAsBytes(),
      [4, 5, 6, 7],
    );
  });
  test('same-second save does not overwrite Downloads copy', () async {
    // First save already moved to public Downloads (tmp staging
    // emptied by the move, no local copy on a phone): the
    // second same-second save must still pick a fresh name.
    final root = await Directory.systemTemp.createTemp('hutatsu-bk-dl-');
    addTearDown(() => root.delete(recursive: true));
    final tmpDir = await Directory('${root.path}/tmp').create();
    final dlDir = await Directory('${root.path}/Download/Hutatsu')
        .create(recursive: true);
    final name = backupFileName(DateTime(2026, 7, 2, 9, 5, 7));
    await writeOfflineFileVerified(File('${dlDir.path}/$name'), [1, 2, 3]);
    final unique = uniqueBackupFileName(
      name,
      (c) => backupFileExistsInDirs(c, [tmpDir, dlDir]),
    );
    expect(unique, 'hutatsu-backup-20260702-090507-2.json');
    await writeOfflineFileVerified(File('${dlDir.path}/$unique'), [4, 5]);
    expect(await File('${dlDir.path}/$name').readAsBytes(), [1, 2, 3]);
    expect(await File('${dlDir.path}/$unique').readAsBytes(), [4, 5]);
    await File('${dlDir.path}/$name').delete();
    await File('${dlDir.path}/$unique').delete();
    expect(await dlDir.list().isEmpty, isTrue);
  });
  test('backup label shows seconds, suffix and encrypted', () async {
    // Real files on disk, as the TV restore list enumerates
    // them: same-minute rows must not read identically.
    final dir = await Directory.systemTemp.createTemp('hutatsu-bk-lbl-');
    addTearDown(() => dir.delete(recursive: true));
    final names = [
      'hutatsu-backup-20260702-090507.json',
      'hutatsu-backup-20260702-090508.json',
      'hutatsu-backup-20260702-090508-2.json',
      'hutatsu-backup-20260702-090508-encrypted.json',
      'hutatsu-backup-20260702-090508-encrypted-2.json',
      'hutatsu-backup-20260702-0905.json',
      'random.json',
    ];
    final labels = <String>[];
    for (final name in names) {
      final file = File('${dir.path}/$name');
      await writeOfflineFileVerified(file, [1, 2, 3]);
      expect(await file.readAsBytes(), [1, 2, 3]);
      labels.add(backupFileLabel(file.uri.pathSegments.last));
      await file.delete();
      expect(await file.exists(), isFalse);
    }
    expect(labels, [
      '2026-07-02 09:05:07',
      '2026-07-02 09:05:08',
      '2026-07-02 09:05:08 #2',
      '2026-07-02 09:05:08 (encrypted)',
      '2026-07-02 09:05:08 #2 (encrypted)',
      '2026-07-02 09:05',
      'random.json',
    ]);
    expect(labels.toSet(), hasLength(labels.length));
  });
  test('parseBackupJson returns the map / throws on non-object', () {
    expect(parseBackupJson('{"app":"hutatsu"}'), {'app': 'hutatsu'});
    expect(() => parseBackupJson('[1,2]'), throwsA(isA<FormatException>()));
    expect(() => parseBackupJson('not json'), throwsA(isA<FormatException>()));
    // BOM from a Windows editor / foreign exporter still restores.
    expect(parseBackupJson('\uFEFF{"app":"hutatsu"}'), {'app': 'hutatsu'});
    expect(
      () => parseBackupJson('\uFEFF[1,2]'),
      throwsA(isA<FormatException>()),
    );
  });

  test('UTF-16 backup from a Windows editor still restores',
      () async {
    // Real files: Notepad "Unicode" (UTF-16LE + BOM) and
    // UTF-16BE + BOM re-saves of the same backup. readAsString
    // / utf8.decode threw on both, so restore reported a good
    // backup as unreadable. Non-ASCII survives the round trip.
    final dir = await Directory.systemTemp.createTemp('hutatsu-bk-u16-');
    addTearDown(() => dir.delete(recursive: true));
    const json = '{"app":"hutatsu","note":"caf\u00e9 \u65e5\u672c"}';
    List<int> utf16(bool littleEndian) => [
          if (littleEndian) ...[0xFF, 0xFE] else ...[0xFE, 0xFF],
          for (final u in json.codeUnits)
            if (littleEndian) ...[u & 0xFF, u >> 8] else ...[u >> 8, u & 0xFF],
        ];
    for (final (name, bytes) in [
      ('le.json', utf16(true)),
      ('be.json', utf16(false)),
      ('bom.json', [0xEF, 0xBB, 0xBF, ...utf8.encode(json)]),
    ]) {
      final f = File('${dir.path}/$name');
      await f.writeAsBytes(bytes);
      expect(await BackupFile().readBackup(f), {
        'app': 'hutatsu',
        'note': 'caf\u00e9 \u65e5\u672c',
      }, reason: name);
    }
    // Truncated UTF-16 / undecodable bytes: honest FormatException,
    // never a half-decoded map.
    expect(
      () => parseBackupBytes([0xFF, 0xFE, 0x7B]),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => parseBackupBytes([0x7B, 0xFF, 0x7D]),
      throwsA(isA<FormatException>()),
    );
  });

  test('oversized backup is refused from length, never loaded', () async {
    // The picker accepts ANY file and the envelope cap only
    // ran after the whole file was in memory: picking a
    // multi-GB video OOM-killed restore instead of showing
    // an honest error. Real sparse file past the cap.
    final dir = await Directory.systemTemp.createTemp('hutatsu-bk-cap-');
    addTearDown(() => dir.delete(recursive: true));
    final big = File('${dir.path}/huge.json');
    final raf = await big.open(mode: FileMode.write);
    await raf.truncate(maxBackupFileBytes + 1);
    await raf.close();
    expect(await big.length(), maxBackupFileBytes + 1);
    await expectLater(
      BackupFile().readBackupBytes(big),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      BackupFile().readBackup(big),
      throwsA(isA<FormatException>()),
    );
    // Boundary: exactly at a (test) cap reads, one byte over refuses.
    final small = File('${dir.path}/small.json');
    await small.writeAsBytes(utf8.encode('{"app":"hutatsu"}'));
    expect(
      await readBackupFileBytes(small, maxBytes: await small.length()),
      hasLength(await small.length()),
    );
    await expectLater(
      readBackupFileBytes(small, maxBytes: (await small.length()) - 1),
      throwsA(isA<FormatException>()),
    );
    expect(() => ensureBackupWithinCap(maxBackupFileBytes), returnsNormally);
    expect(
      () => ensureBackupWithinCap(maxBackupFileBytes + 1),
      throwsA(isA<FormatException>()),
    );
    // A normal backup still restores through the capped path.
    expect(await BackupFile().readBackup(small), {'app': 'hutatsu'});
    await big.delete();
    expect(await big.exists(), isFalse);
  });

  test('backup list order is newest first across dirs and suffixes',
      () async {
    // Real files in two dirs, as listLocalBackups mixes app-private
    // and Downloads copies: full-path string order would put the
    // Downloads copy first whatever its timestamp.
    final root = await Directory.systemTemp.createTemp('hutatsu-bk-ord-');
    addTearDown(() => root.delete(recursive: true));
    final appDir = await Directory('${root.path}/app/backups').create(
      recursive: true,
    );
    final dlDir = await Directory('${root.path}/Download/Hutatsu').create(
      recursive: true,
    );
    Future<File> touch(Directory d, String name) =>
        File('${d.path}/$name').writeAsBytes([1]);
    final files = [
      await touch(dlDir, 'hutatsu-backup-20260701-090507.json'),
      await touch(appDir, 'hutatsu-backup-20260702-090507.json'),
      await touch(appDir, 'hutatsu-backup-20260702-090507-2.json'),
      await touch(dlDir, 'hutatsu-backup-20260702-090507-10.json'),
      await touch(appDir, 'hutatsu-backup-20260702-090508-encrypted.json'),
      await touch(dlDir, 'hutatsu-backup-20260702-0905.json'),
      await touch(appDir, 'random.json'),
    ]..sort(
        (a, b) => compareBackupFileNamesNewestFirst(
          a.uri.pathSegments.last,
          b.uri.pathSegments.last,
        ),
      );
    expect(
      files.map((f) => f.uri.pathSegments.last).toList(),
      [
        'hutatsu-backup-20260702-090508-encrypted.json',
        'hutatsu-backup-20260702-090507-10.json',
        'hutatsu-backup-20260702-090507-2.json',
        'hutatsu-backup-20260702-090507.json',
        'hutatsu-backup-20260702-0905.json',
        'hutatsu-backup-20260701-090507.json',
        'random.json',
      ],
    );
  });

  test('merge prefers app-private copy over Downloads same name', () async {
    // Real files in three dirs: legacy Downloads, Hutatsu
    // Downloads and the app-private dir all hold the same
    // backup name with different bytes (pre-uniquify saves).
    // The restore list must hand back the app-private copy —
    // always readable — not a scoped-storage Downloads copy
    // whose read fails on TV.
    final root = await Directory.systemTemp.createTemp('hutatsu-bk-merge-');
    addTearDown(() => root.delete(recursive: true));
    Future<Directory> mk(String rel) =>
        Directory('${root.path}/$rel').create(recursive: true);
    final legacyDir = await mk('Download/Legacy');
    final dlDir = await mk('Download/Hutatsu');
    final appDir = await mk('app/backups');
    const name = 'hutatsu-backup-20260702-090507.json';
    await File('${legacyDir.path}/$name').writeAsString('{"from":"legacy"}');
    await File('${dlDir.path}/$name').writeAsString('{"from":"downloads"}');
    await File('${appDir.path}/$name').writeAsString('{"from":"app-private"}');
    await File('${dlDir.path}/hutatsu-backup-20260702-090508.json')
        .writeAsString('{"from":"newer-downloads"}');
    await File('${appDir.path}/notes.txt').writeAsString('bukan backup');
    List<File> scan(Directory d) =>
        [for (final e in d.listSync()) if (e is File) e];
    final merged = mergeLocalBackupFiles(
      [scan(legacyDir), scan(dlDir), scan(appDir)],
    );
    expect(
      merged.map((f) => f.uri.pathSegments.last).toList(),
      ['hutatsu-backup-20260702-090508.json', name],
    );
    // The same-name entry is the app-private file, read back
    // byte for byte; the .txt never enters the restore list.
    expect(merged.last.path, '${appDir.path}/$name');
    expect(await merged.last.readAsString(), '{"from":"app-private"}');
  });

  test('merge drops zero-byte backups, good same-name copy survives',
      () async {
    // Real files: an interrupted copy left a zero-byte newest
    // backup in Downloads and a zero-byte same-name file in the
    // app-private dir. Neither may enter the restore list: the
    // newest would take TV autofocus and fail, the app-private
    // one would shadow the good Downloads copy of that name.
    final root = await Directory.systemTemp.createTemp('hutatsu-bk-empty-');
    addTearDown(() => root.delete(recursive: true));
    Future<Directory> mk(String rel) =>
        Directory('${root.path}/$rel').create(recursive: true);
    final dlDir = await mk('Download/Hutatsu');
    final appDir = await mk('app/backups');
    const name = 'hutatsu-backup-20260702-090507.json';
    await File('${dlDir.path}/$name').writeAsString('{"from":"downloads"}');
    await File('${appDir.path}/$name').writeAsBytes(const []);
    await File('${dlDir.path}/hutatsu-backup-20260702-090508.json')
        .writeAsBytes(const []);
    // BOM backup written as real bytes, read back and parsed.
    final bomFile = File('${appDir.path}/hutatsu-backup-20260702-090506.json');
    await bomFile.writeAsBytes([
      0xEF, 0xBB, 0xBF, ...'{"app":"hutatsu"}'.codeUnits,
    ]);
    List<File> scan(Directory d) =>
        [for (final e in d.listSync()) if (e is File) e];
    final merged = mergeLocalBackupFiles([scan(dlDir), scan(appDir)]);
    expect(
      merged.map((f) => f.uri.pathSegments.last).toList(),
      [name, 'hutatsu-backup-20260702-090506.json'],
    );
    expect(merged.first.path, '${dlDir.path}/$name');
    expect(await merged.first.readAsString(), '{"from":"downloads"}');
    expect(parseBackupJson(await bomFile.readAsString()), {'app': 'hutatsu'});
  });

  test('case-variant copy is the same backup, not a second row',
      () async {
    // Real files: Downloads holds an all-caps copy (Windows
    // editor / file-manager rename), app-private the original.
    // The restore list must show one row — the app-private
    // copy — and a same-second save must not reuse the name
    // and overwrite the caps copy on case-insensitive storage.
    final root = await Directory.systemTemp.createTemp('hutatsu-bk-case-');
    addTearDown(() => root.delete(recursive: true));
    final dlDir = await Directory('${root.path}/Download/Hutatsu')
        .create(recursive: true);
    final appDir = await Directory('${root.path}/app/backups')
        .create(recursive: true);
    const name = 'hutatsu-backup-20260702-090507.json';
    await File('${dlDir.path}/HUTATSU-BACKUP-20260702-090507.JSON')
        .writeAsString('{"from":"downloads-caps"}');
    await File('${appDir.path}/$name')
        .writeAsString('{"from":"app-private"}');
    List<File> scan(Directory d) =>
        [for (final e in d.listSync()) if (e is File) e];
    final merged = mergeLocalBackupFiles([scan(dlDir), scan(appDir)]);
    expect(merged, hasLength(1));
    expect(merged.single.path, '${appDir.path}/$name');
    expect(await merged.single.readAsString(), '{"from":"app-private"}');
    // Exists-check sees the caps copy in Downloads alone, so
    // uniquify picks -2 instead of the taken name.
    expect(backupFileExistsInDirs(name, [dlDir]), isTrue);
    expect(
      uniqueBackupFileName(
        name,
        (c) => backupFileExistsInDirs(c, [dlDir]),
      ),
      'hutatsu-backup-20260702-090507-2.json',
    );
    // A genuinely free name still passes, and a missing dir
    // never blocks the check.
    expect(
      backupFileExistsInDirs(
        'hutatsu-backup-20260702-090508.json',
        [dlDir, Directory('${root.path}/nope')],
      ),
      isFalse,
    );
  });

  test('merge drops over-cap backups, good same-name copy survives',
      () async {
    // Real sparse files past the restore cap: an oversized
    // newest backup in Downloads and an oversized same-name
    // copy in the app-private dir. Neither can ever restore
    // (readBackupFileBytes refuses over-cap), so neither may
    // enter the list, autofocus, or shadow the good copy.
    final root = await Directory.systemTemp.createTemp('hutatsu-bk-big-');
    addTearDown(() => root.delete(recursive: true));
    Future<Directory> mk(String rel) =>
        Directory('${root.path}/$rel').create(recursive: true);
    final dlDir = await mk('Download/Hutatsu');
    final appDir = await mk('app/backups');
    const name = 'hutatsu-backup-20260702-090507.json';
    await File('${dlDir.path}/$name').writeAsString('{"from":"downloads"}');
    Future<void> sparse(File f, int length) async {
      final raf = await f.open(mode: FileMode.write);
      await raf.truncate(length);
      await raf.close();
    }

    await sparse(File('${appDir.path}/$name'), maxBackupFileBytes + 1);
    await sparse(
      File('${dlDir.path}/hutatsu-backup-20260702-090508.json'),
      maxBackupFileBytes + 1,
    );
    // Boundary: exactly at the cap still lists (it restores).
    await sparse(
      File('${appDir.path}/hutatsu-backup-20260702-090506.json'),
      maxBackupFileBytes,
    );
    List<File> scan(Directory d) =>
        [for (final e in d.listSync()) if (e is File) e];
    final merged = mergeLocalBackupFiles([scan(dlDir), scan(appDir)]);
    expect(
      merged.map((f) => f.uri.pathSegments.last).toList(),
      [name, 'hutatsu-backup-20260702-090506.json'],
    );
    expect(merged.first.path, '${dlDir.path}/$name');
    expect(await BackupFile().readBackup(merged.first),
        {'from': 'downloads'});
    await File('${appDir.path}/$name').delete();
    expect(await File('${appDir.path}/$name').exists(), isFalse);
  });

  test('export over the restore cap is refused before saving', () async {
    // Boundary: exactly at the cap still exports (it restores).
    expect(
      () => ensureBackupExportWithinCap(maxBackupFileBytes),
      returnsNormally,
    );
    expect(
      () => ensureBackupExportWithinCap(maxBackupFileBytes + 1),
      throwsA(isA<OfflineStorageException>()),
    );
    // Plaintext export: a payload encoding past the cap must
    // fail here, not land in Downloads as an unrestorable
    // file the restore list hides and the picker refuses.
    await expectLater(
      BackupFile().export({'blob': 'x' * (maxBackupFileBytes + 1)}),
      throwsA(
        isA<OfflineStorageException>().having(
          (e) => e.message,
          'message',
          contains('too large to restore'),
        ),
      ),
    );
    // Encrypted transport is honest on its own too.
    await expectLater(
      BackupFile().exportEncrypted(
        Uint8List(maxBackupFileBytes + 1),
      ),
      throwsA(isA<OfflineStorageException>()),
    );
    // A normal backup still round-trips through the capped
    // read path on real disk.
    final dir = await Directory.systemTemp.createTemp('hutatsu-bk-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/hutatsu-backup-20260702-090507.json');
    await file.writeAsString(jsonEncode({'ok': true}));
    expect(await BackupFile().readBackup(file), {'ok': true});
    await file.delete();
    expect(await file.exists(), isFalse);
  });

  test('portable export skips a failing file, saves the rest', () async {
    // Before: the first throw aborted the whole loop - files
    // after it never landed, and the caller reported
    // "couldn't save" even though earlier files already had.
    final dir = await Directory.systemTemp.createTemp('hutatsu-bk-');
    addTearDown(() => dir.delete(recursive: true));
    Future<String?> save(String name, String contents) async {
      if (contents.isEmpty) {
        throw const OfflineStorageException(
          OfflineStorageFailure.other,
          'Backup is empty — nothing was saved',
        );
      }
      if (name == 'gone.csv') return null; // shared storage refused
      final file = File('${dir.path}/$name');
      await writeOfflineFileVerified(file, utf8.encode(contents));
      return file.path;
    }

    final saved = await savePortableExportFiles(
      [
        (name: 'manifest.json', contents: '{"ok":true}'),
        (name: 'empty.csv', contents: ''),
        (name: 'gone.csv', contents: 'a,b'),
        (name: 'library.csv', contents: 'title\nHalo'),
      ],
      save,
    );
    expect(saved, [
      '${dir.path}/manifest.json',
      '${dir.path}/library.csv',
    ]);
    expect(
      await File('${dir.path}/manifest.json').readAsString(),
      '{"ok":true}',
    );
    expect(
      await File('${dir.path}/library.csv').readAsString(),
      'title\nHalo',
    );
    expect(await File('${dir.path}/empty.csv').exists(), isFalse);
    // Nothing landing is still an honest empty result.
    final none = await savePortableExportFiles(
      [(name: 'empty.csv', contents: '')],
      save,
    );
    expect(none, isEmpty);
  });
}
