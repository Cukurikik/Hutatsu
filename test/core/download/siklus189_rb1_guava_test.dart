import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/smart_download.dart'
    show DownloadOrigin;
import 'package:hutatsu/core/mode/content_mode.dart';

void main() {
  test('siklus189 corrupt persisted chapter fields fail closed', () {
    final r = ChapterDownload.fromJson({
      'id': 'a',
      'cover': 9,
      'thumbnail': true,
      'mode': 3,
      'status': 6,
      'pageCount': '3',
      'pagesDone': ['x'],
      'bytes': {},
      'error': 10,
      'createdAt': 'now',
      'pagePaths': 'none',
      'textPath': 3,
      'number': '1.5',
      'archivePath': 4,
      'origin': 12,
      'profileId': 13,
      'pinned': 'yes',
      'smartAttempts': '2',
      'nextRetryAtMs': 'soon',
      'finishedObservedAtMs': 'then',
      'deferredMetered': 'yes',
      99: 'non-string key',
    })!;
    expect(r.id, 'a');
    expect(r.cover, isNull);
    expect(r.thumbnail, isNull);
    expect(r.mode, ContentMode.manga);
    expect(r.status, ChapterDownloadStatus.failed);
    expect(r.pageCount, 0);
    expect(r.pagesDone, 0);
    expect(r.bytes, 0);
    expect(r.error, isNull);
    expect(r.createdAt, 0);
    expect(r.pagePaths, isEmpty);
    expect(r.textPath, isNull);
    expect(r.number, isNull);
    expect(r.archivePath, isNull);
    expect(r.origin, DownloadOrigin.manual);
    expect(r.profileId, isNull);
    expect(r.pinned, isFalse);
    expect(r.smartAttempts, 0);
    expect(r.nextRetryAtMs, isNull);
    expect(r.finishedObservedAtMs, isNull);
    expect(r.deferredMetered, isFalse);
  });

  test('siklus189 corrupt page path entries dropped, valid kept', () {
    final r = ChapterDownload.fromJson({
      'id': 'a',
      'pagePaths': ['/a/001.jpg', 42, null, '/a/002.jpg'],
    })!;
    expect(r.pagePaths, ['/a/001.jpg', '/a/002.jpg']);
  });

  test('siklus189 valid chapter round-trips exactly', () {
    final r = ChapterDownload.fromJson({
      'id': 'a',
      'sourceId': 's',
      'showTitle': 'T',
      'cover': 'https://x/c.jpg',
      'mode': 'novel',
      'status': 'done',
      'pageCount': 12,
      'pagesDone': 12,
      'bytes': 100,
      'createdAt': 123,
      'pagePaths': ['/a/001.jpg'],
      'textPath': '/a/text.html',
      'number': 1.5,
      'archivePath': '/a/x.cbz',
      'origin': 'smart',
      'profileId': 'p1',
      'pinned': true,
      'smartAttempts': 2,
      'nextRetryAtMs': 456,
      'finishedObservedAtMs': 789,
      'deferredMetered': true,
    })!;
    expect(r.cover, 'https://x/c.jpg');
    expect(r.mode, ContentMode.novel);
    expect(r.status, ChapterDownloadStatus.done);
    expect(r.pageCount, 12);
    expect(r.bytes, 100);
    expect(r.createdAt, 123);
    expect(r.pagePaths, ['/a/001.jpg']);
    expect(r.textPath, '/a/text.html');
    expect(r.number, 1.5);
    expect(r.archivePath, '/a/x.cbz');
    expect(r.origin, DownloadOrigin.smart);
    expect(r.profileId, 'p1');
    expect(r.pinned, isTrue);
    expect(r.smartAttempts, 2);
    expect(r.nextRetryAtMs, 456);
    expect(r.finishedObservedAtMs, 789);
    expect(r.deferredMetered, isTrue);
  });
}
