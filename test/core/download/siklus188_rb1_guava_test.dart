import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_record.dart';

void main() {
  test('siklus188 corrupt persisted record fields fail closed', () {
    final r = DownloadRecord.fromMap({
      'id': 42,
      'sourceId': true,
      'showId': ['x'],
      'showTitle': 7,
      'cover': 9,
      'coverHeaders': 'nope',
      'showUrl': null,
      'episodeId': 1.5,
      'episodeUrl': {},
      'episodeNumber': '3',
      'episodeSeason': '2',
      'episodeTitle': false,
      'episodeThumbnail': 3,
      'category': 4,
      'quality': 5,
      'status': 6,
      'progress': 'half',
      'bytesTotal': '100',
      'partialBytes': '50',
      'filePath': 8,
      'supersededPath': 9,
      'error': 10,
      'subtitles': 'none',
      'malId': '11',
      'isTorrent': 'yes',
      'isHls': 'yes',
      'createdAt': 'now',
      'origin': 12,
      'profileId': 13,
      'pinned': 'yes',
      'smartAttempts': '2',
      'nextRetryAtMs': 'soon',
      'finishedObservedAtMs': 'then',
      'deferredMetered': 'yes',
      'queuePriority': 'high',
      99: 'non-string key',
    });
    expect(r.id, '');
    expect(r.showTitle, '');
    expect(r.cover, isNull);
    expect(r.coverHeaders, isNull);
    expect(r.episodeNumber, isNull);
    expect(r.category, 'sub');
    expect(r.quality, 'best');
    expect(r.status, DownloadStatus.queued);
    expect(r.progress, 0);
    expect(r.bytesTotal, 0);
    expect(r.filePath, isNull);
    expect(r.subtitles, isEmpty);
    expect(r.malId, isNull);
    expect(r.isTorrent, isFalse);
    expect(r.createdAt, 0);
    expect(r.profileId, isNull);
    expect(r.queuePriority, isNull);
  });

  test('siklus188 corrupt subtitle entries dropped, valid kept', () {
    final r = DownloadRecord.fromMap({
      'id': 'a',
      'subtitles': [
        {'lang': 1, 'label': 2, 'path': 3, 'publicPath': 4, 'default': 'yes'},
        {'lang': 'id', 'path': '/tmp/a.srt', 'default': true},
        'junk',
        42,
      ],
    });
    expect(r.subtitles, hasLength(1));
    expect(r.subtitles.single.lang, 'id');
    expect(r.subtitles.single.path, '/tmp/a.srt');
    expect(r.subtitles.single.isDefault, isTrue);
  });

  test('siklus188 valid record round-trips exactly', () {
    final r = DownloadRecord.fromMap({
      'id': 'a',
      'sourceId': 's',
      'showTitle': 'T',
      'coverHeaders': {'Referer': 'x'},
      'episodeNumber': 3,
      'status': 'done',
      'progress': 1,
      'bytesTotal': 100,
      'isTorrent': true,
      'createdAt': 123,
      'queuePriority': 2,
    });
    expect(r.id, 'a');
    expect(r.showTitle, 'T');
    expect(r.coverHeaders, {'Referer': 'x'});
    expect(r.episodeNumber, 3.0);
    expect(r.status, DownloadStatus.done);
    expect(r.progress, 1.0);
    expect(r.bytesTotal, 100);
    expect(r.isTorrent, isTrue);
    expect(r.createdAt, 123);
    expect(r.queuePriority, 2);
  });
}
