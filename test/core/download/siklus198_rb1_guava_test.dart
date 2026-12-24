// siklus198: entri coverHeaders DownloadRecord.fromMap
// yang mistyped/legacy tidak boleh di-stringify jadi
// header sampah ('null','[x]','123') yang diteruskan ke
// pemuat gambar cover; saring hanya kunci+nilai String,
// peta sah/absen/non-Map/kosong dipertahankan persis,
// sekelas field lain fromMap yang sudah fail-closed.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_record.dart';

void main() {
  test('mistyped cover header entries are dropped, valid kept', () {
    final r = DownloadRecord.fromMap({
      'id': 'a',
      'coverHeaders': {
        'Referer': 'https://c.test/',
        'X-Null': null,
        'X-List': ['x'],
        'X-Map': {'k': 'v'},
        'X-Int': 123,
        'X-Bool': true,
        42: 'numeric-key',
        true: 'bool-key',
      },
    });
    expect(r.coverHeaders, {'Referer': 'https://c.test/'});
  });

  test('valid/absent/non-map/empty cover headers exact', () {
    final valid = DownloadRecord.fromMap({
      'id': 'a',
      'coverHeaders': {'Referer': 'x', 'User-Agent': 'y'},
    });
    expect(valid.coverHeaders, {'Referer': 'x', 'User-Agent': 'y'});
    final absent = DownloadRecord.fromMap({'id': 'a'});
    expect(absent.coverHeaders, isNull);
    final nonMap = DownloadRecord.fromMap({
      'id': 'a',
      'coverHeaders': 'nope',
    });
    expect(nonMap.coverHeaders, isNull);
    final empty = DownloadRecord.fromMap({
      'id': 'a',
      'coverHeaders': <String, String>{},
    });
    expect(empty.coverHeaders, <String, String>{});
  });
}
