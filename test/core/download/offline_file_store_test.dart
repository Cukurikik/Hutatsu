import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/offline_file_store.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('offline_file_store');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('download write -> read offline -> delete frees space', () async {
    final file = File('${dir.path}/chapter/001.jpg');
    final bytes = List<int>.generate(122549, (i) => i % 251);
    final written = await writeOfflineFileVerified(file, bytes);
    expect(written, bytes.length);
    expect(await File('${file.path}.part').exists(), isFalse);
    // Read back offline: exact bytes on disk.
    expect(await offlineFileBytes(file), bytes.length);
    expect(await file.readAsBytes(), bytes);
    expect(await offlineDirBytes(dir), bytes.length);
    // Delete: verified gone, space returns.
    final freed = await deleteOfflineFileVerified(file);
    expect(freed, bytes.length);
    expect(await file.exists(), isFalse);
    expect(await offlineDirBytes(dir), 0);
  });

  test('missing or empty downloaded file is an honest error', () async {
    expect(
      () => offlineFileBytes(File('${dir.path}/nope.jpg')),
      throwsA(isA<OfflineStorageException>()),
    );
    final empty = File('${dir.path}/empty.jpg');
    await empty.writeAsBytes(const []);
    expect(
      () => offlineFileBytes(empty),
      throwsA(
        isA<OfflineStorageException>().having(
          (e) => e.message,
          'message',
          contains('empty'),
        ),
      ),
    );
  });

  test('storage full and refused are classified honestly', () {
    final full = classifyStorageError(
      const FileSystemException(
        'write failed',
        '/x',
        OSError('No space left on device', 28),
      ),
    );
    expect(full.failure, OfflineStorageFailure.full);
    expect(full.message, contains('Storage full'));
    final refused = classifyStorageError(
      const FileSystemException(
        'write failed',
        '/x',
        OSError('Permission denied', 13),
      ),
    );
    expect(refused.failure, OfflineStorageFailure.refused);
    expect(refused.message, contains('refused'));
  });

  test('known-insufficient free space blocks, unknown never does', () {
    expect(
      () => ensureOfflineSpace(freeBytes: 10, neededBytes: 100),
      throwsA(
        isA<OfflineStorageException>().having(
          (e) => e.failure,
          'failure',
          OfflineStorageFailure.full,
        ),
      ),
    );
    ensureOfflineSpace(freeBytes: null, neededBytes: 100);
    ensureOfflineSpace(freeBytes: 100, neededBytes: 100);
  });

  test('refused write leaves no partial file behind', () async {
    // A directory where the file should land: rename/write
    // is refused by the OS on every platform.
    final blocked = Directory('${dir.path}/blocked.jpg');
    await blocked.create(recursive: true);
    await File('${blocked.path}/keep').writeAsString('x');
    expect(
      () => writeOfflineFileVerified(File(blocked.path), [1, 2, 3]),
      throwsA(isA<OfflineStorageException>()),
    );
    expect(await File('${blocked.path}.part').exists(), isFalse);
  });
}
