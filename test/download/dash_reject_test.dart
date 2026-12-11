import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

VideoSource _src(WebUrl url, {SourceContainer c = SourceContainer.unknown}) =>
    VideoSource(url: WebUrl(url), container: c);

void main() {
  test('a DASH manifest is not a downloadable source', () {
    // It is a few KB of XML pointing at the video, so downloading it "succeeds"
    // and leaves a file that is not an episode. The size guard used to be the
    // only thing that noticed — after a request, a write and a delete.
    expect(DownloadManager.isDash(_src(WebUrl('https://x.com/v/master.mpd'))), isTrue);
    expect(
      DownloadManager.isDash(_src(WebUrl('https://x.com/v/master.mpd?token=abc'))),
      isTrue,
      reason: 'a query string must not hide the extension',
    );
  });

  test('real sources are not mistaken for DASH', () {
    for (final u in const [
      'https://x.com/v/ep1.mp4',
      'https://x.com/v/index.m3u8',
      'https://x.com/v/mpd-player/ep1.mp4', // "mpd" in the path, not the ext
      'magnet:?xt=urn:btih:abc',
    ]) {
      expect(DownloadManager.isDash(_src(WebUrl(u))), isFalse, reason: u);
    }
  });
}
