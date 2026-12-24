// siklus194: field opsional job HLS mistyped/legacy dari
// jurnal persisten tidak boleh membuang job yang bisa
// jalan dengan default existing; nilai sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_service.dart';

void main() {
  test('mistyped optional fields fall back to existing defaults', () {
    final f = hlsJobOptionalFields({
      'quality': 720,
      'label': 3,
      'showTitle': true,
      'sharedSubDir': 42,
      'connections': '4',
      'customUri': 7,
      'headers': {'Referer': 'https://example.com/', 'X-Bad': 9},
    });
    expect(f.quality, 'best');
    expect(f.label, 'Episode');
    expect(f.showTitle, '');
    expect(f.sharedSubDir, isNotEmpty);
    expect(f.connections, isNull);
    expect(f.customUri, isNull);
    expect(f.headers, {'Referer': 'https://example.com/'});
  });

  test('valid optional fields are preserved exactly', () {
    final f = hlsJobOptionalFields({
      'quality': '720p',
      'label': 'Episode 9',
      'showTitle': 'Show',
      'sharedSubDir': 'Hutatsu/Show',
      'connections': 4,
      'customUri': 'content://tree/x',
      'headers': {'Referer': 'https://example.com/'},
    });
    expect(f.quality, '720p');
    expect(f.label, 'Episode 9');
    expect(f.showTitle, 'Show');
    expect(f.sharedSubDir, 'Hutatsu/Show');
    expect(f.connections, 4);
    expect(f.customUri, 'content://tree/x');
    expect(f.headers, {'Referer': 'https://example.com/'});
  });

  test('absent and non-map headers keep existing defaults', () {
    final absent = hlsJobOptionalFields(const {});
    expect(absent.quality, 'best');
    expect(absent.headers, isEmpty);
    final bad = hlsJobOptionalFields({'headers': 'nope'});
    expect(bad.headers, isEmpty);
  });
}
