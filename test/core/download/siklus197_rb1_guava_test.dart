// siklus197: field string wajib ChapterDownload.fromJson
// yang mistyped/legacy tidak boleh di-stringify jadi
// identitas/judul/URL sampah; baca sebagai jalur absen
// existing (''), string sah dipertahankan persis,
// sekelas field opsional siklus189 + DownloadRecord.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/chapter_download.dart';

void main() {
  test('mistyped required chapter fields read as absent', () {
    final r = ChapterDownload.fromJson({
      'id': 'a',
      'sourceId': 123,
      'showId': true,
      'showTitle': ['x'],
      'chapterId': {'k': 'v'},
      'chapterUrl': 4.5,
      'chapterTitle': ['Chapter 1'],
    })!;
    expect(r.sourceId, '');
    expect(r.showId, '');
    expect(r.showTitle, '');
    expect(r.chapterId, '');
    expect(r.chapterUrl, '');
    expect(r.chapterTitle, '');
  });

  test('valid required chapter fields exact, absent empty', () {
    final r = ChapterDownload.fromJson({
      'id': 'a',
      'sourceId': 's',
      'showId': 'show1',
      'showTitle': 'T',
      'chapterId': 'c1',
      'chapterUrl': 'https://x/c1',
      'chapterTitle': 'Chapter 1',
    })!;
    expect(r.sourceId, 's');
    expect(r.showId, 'show1');
    expect(r.showTitle, 'T');
    expect(r.chapterId, 'c1');
    expect(r.chapterUrl, 'https://x/c1');
    expect(r.chapterTitle, 'Chapter 1');
    final bare = ChapterDownload.fromJson({'id': 'b'})!;
    expect(bare.sourceId, '');
    expect(bare.chapterUrl, '');
    expect(ChapterDownload.fromJson({'id': 7}), isNull);
  });
}
