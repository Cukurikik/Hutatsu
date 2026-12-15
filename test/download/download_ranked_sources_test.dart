import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Round 62: the quality cluster is stable-only. Provider order at equal
// height is the provider's own mirror preference (the rule
// sortByQuality already documents), and the head of the ranked list is
// what gets downloaded first — an alphabetical tie-break would pick a
// different mirror than the provider intended.
VideoSource _s(String url, String quality) =>
    VideoSource(url: WebUrl(url), quality: quality, label: url);

void main() {
  test('best: equal heights keep provider order, not label order', () {
    final sources = [
      _s('z-mirror', '1080p'),
      _s('a-mirror', '1080p'),
      _s('low', '360p'),
      _s('m-mirror', '1080p'),
    ];
    final ranked = DownloadManager.rankedSourcesForTest(sources, 'best');
    expect(ranked.map((s) => s.url),
        ['z-mirror', 'a-mirror', 'm-mirror', 'low']);
    // Input untouched.
    expect(sources.map((s) => s.url),
        ['z-mirror', 'a-mirror', 'low', 'm-mirror']);
  });

  test('closest: distance, then higher, then provider order', () {
    final sources = [
      _s('z-720', '720p'),
      _s('a-720', '720p'),
      _s('near-480', '480p'),
      _s('far-1080', '1080p'),
    ];
    // Want 600: 720s are 120 away, 480 is 120 away too — the higher
    // quality wins that tie, and the two 720s keep provider order.
    final ranked = DownloadManager.rankedSourcesForTest(sources, '600p');
    expect(ranked.map((s) => s.url),
        ['z-720', 'a-720', 'near-480', 'far-1080']);
  });
}
