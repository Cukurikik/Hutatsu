import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/local_video_link.dart';

// Jarum169: titleFor receives an external file/content URI. Uri.pathSegments
// are already percent-decoded once, so decoding again throws on a literal
// percent in a real file name and double-decodes escapes like %252F.
void main() {
  group('jarum169 LocalVideoLink.titleFor', () {
    test('literal percent in file name does not throw', () {
      expect(
        LocalVideoLink.titleFor(Uri.parse('file:///x/100%25.mkv')),
        '100%.mkv',
      );
      expect(
        LocalVideoLink.titleFor(Uri.parse('content://a/%25zz.mp4')),
        '%zz.mp4',
      );
    });

    test('does not double-decode percent escapes', () {
      expect(
        LocalVideoLink.titleFor(Uri.parse('file:///x/My%2520Show.mp4')),
        'My%20Show.mp4',
      );
    });

    test('valid names stay exact', () {
      expect(
        LocalVideoLink.titleFor(Uri.parse('file:///x/My%20Show%20E01.mp4')),
        'My Show E01.mp4',
      );
      expect(
        LocalVideoLink.titleFor(Uri.parse('file:///sdcard/Movies/Dune.mkv')),
        'Dune.mkv',
      );
      expect(LocalVideoLink.titleFor(Uri.parse('content://a/')), 'Video');
    });
  });
}
