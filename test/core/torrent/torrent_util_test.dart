import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/torrent/torrent_util.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('detects magnet and .torrent, not direct urls', () {
    expect(isTorrentUrl(WebUrl('magnet:?xt=urn:btih:abc')), isTrue);
    expect(isTorrentUrl(WebUrl('https://x.com/file.torrent')), isTrue);
    expect(isTorrentUrl(WebUrl('https://x.com/video.mp4')), isFalse);
    expect(isTorrentUrl(WebUrl('https://x.com/master.m3u8')), isFalse);
  });
}
