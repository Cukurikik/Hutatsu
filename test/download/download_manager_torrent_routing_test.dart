import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('isTorrentSource is true only for the torrent container', () {
    const torrent = VideoSource(
      url: WebUrl('magnet:?xt=urn:btih:abc'),
      container: SourceContainer.torrent,
    );
    const hls = VideoSource(
      url: WebUrl('https://x/y.m3u8'),
      container: SourceContainer.hls,
    );
    const mp4 = VideoSource(
      url: WebUrl('https://x/y.mp4'),
      container: SourceContainer.mp4,
    );

    expect(DownloadManager.isTorrentSource(torrent), true);
    expect(DownloadManager.isTorrentSource(hls), false);
    expect(DownloadManager.isTorrentSource(mp4), false);
  });
}
