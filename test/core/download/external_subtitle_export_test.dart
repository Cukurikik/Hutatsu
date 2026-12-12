import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/external_subtitle_export.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('exports subtitles into the same custom destination as the video', () {
    expect(
      externalSubtitleDestination(
        videoPath:
            'content://com.android.externalstorage.documents/tree/primary%3AZangetsu/document/primary%3AZangetsu%2FE1.mp4',
        privateStorageRoot: '/data/user/0/app/files',
        locationUri:
            ResourceUri('content://com.android.externalstorage.documents/tree/primary%3AZangetsu'),
      ),
      ExternalSubtitleDestination.safTree,
    );
    expect(
      externalSubtitleDestination(
        videoPath:
            '/storage/ABCD-1234/Android/data/app/files/Downloads/Zangetsu/Show/E1.mp4',
        privateStorageRoot: '/data/user/0/app/files',
        locationUri: ResourceUri('/storage/ABCD-1234/Android/data/app/files/Downloads'),
      ),
      ExternalSubtitleDestination.besideVideo,
    );
  });

  test('recovers the SAF tree from the saved video URI', () {
    expect(
      externalSubtitleTreeUri(
        'content://com.android.externalstorage.documents/tree/primary%3AZangetsu/document/primary%3AZangetsu%2FE1.mp4',
      ),
      'content://com.android.externalstorage.documents/tree/primary%3AZangetsu',
    );
  });

  test('keeps private sidecars private and default sidecars in Downloads', () {
    expect(
      externalSubtitleDestination(
        videoPath: '/data/user/0/app/files/Zangetsu/Show/E1.mp4',
        privateStorageRoot: '/data/user/0/app/files',
        locationUri: null,
      ),
      ExternalSubtitleDestination.privateStorage,
    );
    expect(
      externalSubtitleDestination(
        videoPath: '/storage/emulated/0/Download/Zangetsu/Show/E1.mp4',
        privateStorageRoot: '/data/user/0/app/files',
        locationUri: null,
      ),
      ExternalSubtitleDestination.sharedDownloads,
    );
  });

  test('videos inside app storage never export public subtitle sidecars', () {
    expect(
      shouldExportSubtitleSidecars(
        videoPath: '/data/user/0/app/files/Zangetsu/Show/episode.mp4',
        privateStorageRoot: '/data/user/0/app/files',
      ),
      isFalse,
    );
    expect(
      shouldExportSubtitleSidecars(
        videoPath: '/storage/emulated/0/Download/Zangetsu/Show/episode.mp4',
        privateStorageRoot: '/data/user/0/app/files',
      ),
      isTrue,
    );
    expect(
      shouldExportSubtitleSidecars(
        videoPath: '/data/user/0/app/files-backup/episode.mp4',
        privateStorageRoot: '/data/user/0/app/files',
      ),
      isTrue,
    );
  });

  test('names the public sidecar after the video and its language', () {
    expect(
      externalSubtitleFileName(
        videoPath: '/storage/Download/Zangetsu/Show/episode_1080p.mp4',
        language: 'en',
        extension: '.srt',
      ),
      'episode_1080p.en.srt',
    );
  });

  test('sanitizes subtitle language labels for public filenames', () {
    expect(
      externalSubtitleFileName(
        videoPath: '/storage/Download/Zangetsu/Show/episode.mp4',
        language: 'pt-BR/commentary',
        extension: '.vtt',
      ),
      'episode.pt-BR_commentary.vtt',
    );
  });

  test('converts WebVTT timestamps to SRT and keeps multiline cue text', () {
    expect(
      webVttToSrt('''
WEBVTT

00:00:01.250 --> 00:00:03.500 align:start position:10%
First line
Second line
'''),
      '1\n00:00:01,250 --> 00:00:03,500\nFirst line\nSecond line\n',
    );
  });

  test('adds an hour field to WebVTT short timestamps', () {
    expect(
      webVttToSrt('WEBVTT\n\n01:02.5 --> 01:04.000\nHello\n'),
      '1\n00:01:02,500 --> 00:01:04,000\nHello\n',
    );
  });

  test('webVttToSrt strips a BOM and reads comma timestamps', () {
    expect(
      webVttToSrt(
        '\uFEFFWEBVTT\r\n\r\n00:00:01.250 --> 00:00:03.500\r\nHi\r\n',
      ),
      '1\n00:00:01,250 --> 00:00:03,500\nHi\n',
    );
    expect(
      webVttToSrt('00:00:01,250 --> 00:00:03,500\nHi\n'),
      '1\n00:00:01,250 --> 00:00:03,500\nHi\n',
    );
  });

  test('webVttToSrt splits cue blocks on whitespace-only blank lines', () {
    expect(
      webVttToSrt(
        'WEBVTT\n\n'
        '00:00:01.000 --> 00:00:02.000\nFirst\n'
        '   \n'
        '00:00:03.000 --> 00:00:04.000\nSecond\n',
      ),
      '1\n00:00:01,000 --> 00:00:02,000\nFirst\n\n'
      '2\n00:00:03,000 --> 00:00:04,000\nSecond\n',
    );
  });

  test('sidecar naming table: only the language label is sanitized', () {
    final cases = <(String, String, String, String)>[
      (
        r'C:\Show\episode 01.mkv',
        r' pt-BR/commentary\forced:*.? ',
        'srt',
        'episode 01.pt-BR_commentary_forced____.srt',
      ),
      (
        '/x/episode.final.cut.mkv',
        'id_ID-2',
        '.srt',
        'episode.final.cut.id_ID-2.srt',
      ),
      (
        '/x/episode.final.cut.mkv',
        '   ',
        '.srt',
        'episode.final.cut.sub.srt',
      ),
      (
        '/x/episode.final.cut.mkv',
        '///',
        '.srt',
        'episode.final.cut.___.srt',
      ),
      ('/x/episode.mkv', 'Bahasa \u00e9', '.srt', 'episode.Bahasa__.srt'),
      ('/x/episode.mkv', 'en\u{1f3ac}', '.srt', 'episode.en__.srt'),
    ];
    for (final (path, language, extension, want) in cases) {
      expect(
        externalSubtitleFileName(
          videoPath: path,
          language: language,
          extension: extension,
        ),
        want,
        reason: '$path / $language',
      );
    }
  });

  test('publishes WebVTT as SRT while preserving other subtitle formats', () {
    expect(publicSubtitleExtension('/private/subs/en.vtt'), '.srt');
    expect(publicSubtitleExtension('/private/subs/en.ass'), '.ass');
    expect(publicSubtitleExtension('/private/subs/en.srt'), '.srt');
  });
}
