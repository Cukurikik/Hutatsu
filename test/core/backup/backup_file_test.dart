import 'dart:io';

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
  test('parseBackupJson returns the map / throws on non-object', () {
    expect(parseBackupJson('{"app":"hutatsu"}'), {'app': 'hutatsu'});
    expect(() => parseBackupJson('[1,2]'), throwsA(isA<FormatException>()));
    expect(() => parseBackupJson('not json'), throwsA(isA<FormatException>()));
  });
}
