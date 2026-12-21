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
  test('empty payload leaves no phantom file behind', () async {
    final file = File('${dir.path}/empty-download.jpg');
    await expectLater(
      writeOfflineFileVerified(file, const []),
      throwsA(isA<OfflineStorageException>()),
    );
    expect(await file.exists(), isFalse);
    expect(await offlineDirBytes(dir), 0);
  });

  test('concurrent writes to same target keep one intact payload',
      () async {
    final file = File('${dir.path}/race/page.jpg');
    final a = List<int>.filled(50000, 7);
    final b = List<int>.filled(70000, 9);
    final results = await Future.wait([
      writeOfflineFileVerified(file, a),
      writeOfflineFileVerified(file, b),
    ]);
    expect(results, [a.length, b.length]);
    final onDisk = await file.readAsBytes();
    bool intact(List<int> payload) =>
        onDisk.length == payload.length &&
        onDisk.every((byte) => byte == payload.first);
    expect(intact(a) || intact(b), isTrue);
    final leftovers = await dir
        .list(recursive: true)
        .where((e) => e.path.endsWith('.part'))
        .length;
    expect(leftovers, 0);
  });

  test('delete also returns staging .part space', () async {
    final file = File('${dir.path}/chapter/002.jpg');
    await writeOfflineFileVerified(file, List<int>.filled(1000, 3));
    await File('${file.path}.123-0.part')
        .writeAsBytes(List<int>.filled(400, 4));
    await File('${file.path}.part')
        .writeAsBytes(List<int>.filled(100, 5));
    final freed = await deleteOfflineFileVerified(file);
    expect(freed, 1500);
    expect(await offlineDirBytes(dir), 0);
  });

  test('delete never touches another download staging', () async {
    final file = File('${dir.path}/chapter/ep1.mp4');
    await writeOfflineFileVerified(file, List<int>.filled(1000, 3));
    // Own staging: legacy bare + verified-write shape.
    await File('${file.path}.part')
        .writeAsBytes(List<int>.filled(100, 4));
    await File('${file.path}.123456-0.part')
        .writeAsBytes(List<int>.filled(200, 5));
    // Another download's staging and unrelated .part files
    // share the loose prefix but are not this file's space.
    final other = File('${file.path}.extra.123456-0.part');
    await other.writeAsBytes(List<int>.filled(400, 6));
    final unrelated = File('${dir.path}/chapter/ep1.mp4.bak.part');
    await unrelated.writeAsBytes(List<int>.filled(800, 7));
    final freed = await deleteOfflineFileVerified(file);
    expect(freed, 1300);
    expect(await file.exists(), isFalse);
    expect(await other.exists(), isTrue);
    expect(await other.length(), 400);
    expect(await unrelated.exists(), isTrue);
    expect(await offlineDirBytes(dir), 1200);
  });
}
