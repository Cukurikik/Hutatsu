import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/external_subtitle_export.dart';

void main() {
  test('jarum160 traversal ke root privat tidak ekspor sidecar publik', () {
    expect(
      shouldExportSubtitleSidecars(
        videoPath: '/public/../data/user/0/app/files/Show/episode.mp4',
        privateStorageRoot: '/data/user/0/app/files',
      ),
      isFalse,
    );
    expect(
      shouldExportSubtitleSidecars(
        videoPath: '/data/user/0/app/./files/Show/episode.mp4',
        privateStorageRoot: '/data/user/0/app/files/',
      ),
      isFalse,
    );
    // Nilai sah tetap: di luar root sungguhan tetap ekspor.
    expect(
      shouldExportSubtitleSidecars(
        videoPath: '/storage/../storage/Download/episode.mp4',
        privateStorageRoot: '/data/user/0/app/files',
      ),
      isTrue,
    );
  });

  test('jarum160 ekstensi sidecar tidak bisa injeksi path', () {
    expect(
      externalSubtitleFileName(
        videoPath: '/x/episode.mkv',
        language: 'en',
        extension: '../../evil',
      ),
      'episode.en.srt',
    );
    expect(
      externalSubtitleFileName(
        videoPath: '/x/episode.mkv',
        language: 'en',
        extension: '.srt/../../evil',
      ),
      'episode.en.srt',
    );
    expect(
      externalSubtitleFileName(
        videoPath: '/x/',
        language: 'en',
        extension: '.srt',
      ),
      'subtitle.en.srt',
    );
    expect(
      externalSubtitleFileName(
        videoPath: '/x/episode.mkv',
        language: 'en',
        extension: 'ass',
      ),
      'episode.en.ass',
    );
  });

  test('jarum160 publicSubtitleExtension hanya ekstensi basename sah', () {
    expect(publicSubtitleExtension('/a.b/c'), '.srt');
    expect(publicSubtitleExtension('/a/en.'), '.srt');
    expect(publicSubtitleExtension('/a/en.srt/../../evil'), '.srt');
    expect(publicSubtitleExtension('/a/en.ass'), '.ass');
    expect(publicSubtitleExtension('/a/en.vtt'), '.srt');
  });

  test('jarum160 webVttToSrt jam invalid/end<=start dibuang, sah utuh', () {
    expect(
      webVttToSrt(
        'WEBVTT\n\n'
        '00:99:01.000 --> 00:99:02.000\nBadMinute\n\n'
        '00:00:99.000 --> 00:01:00.000\nBadSecond\n\n'
        '00:00:03.000 --> 00:00:03.000\nZeroCue\n\n'
        '00:00:04.000 --> 00:00:03.000\nBackwards\n\n'
        '999999999:00:00.000 --> 999999999:00:01.000\nHugeHour\n\n'
        '00:00:05.000 --> 00:00:06.500\nGood\n',
      ),
      '1\n00:00:05,000 --> 00:00:06,500\nGood\n',
    );
  });
}
