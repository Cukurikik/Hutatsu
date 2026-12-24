// siklus199: entri headers PageImage.fromJson yang
// mistyped/legacy tidak boleh di-stringify jadi header
// sampah ('null','[x]','123') yang diteruskan ke pemuat
// gambar halaman; saring hanya kunci+nilai String, peta
// sah/absen/non-Map/kosong dipertahankan persis, sekelas
// url fromJson yang sudah fail-closed.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/page_content.dart';

void main() {
  test('mistyped header entries are dropped, valid kept', () {
    final p = PageImage.fromJson({
      'url': 'https://c.test/p1.jpg',
      'headers': {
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
    expect(p, isNotNull);
    expect(p!.headers, {'Referer': 'https://c.test/'});
  });

  test('valid/absent/non-map/empty headers exact', () {
    final valid = PageImage.fromJson({
      'url': 'https://c.test/p1.jpg',
      'headers': {'Referer': 'x', 'User-Agent': 'y'},
    });
    expect(valid!.headers, {'Referer': 'x', 'User-Agent': 'y'});
    final absent = PageImage.fromJson({'url': 'https://c.test/p1.jpg'});
    expect(absent!.headers, isNull);
    final nonMap = PageImage.fromJson({
      'url': 'https://c.test/p1.jpg',
      'headers': 'nope',
    });
    expect(nonMap!.headers, isNull);
    final empty = PageImage.fromJson({
      'url': 'https://c.test/p1.jpg',
      'headers': <String, String>{},
    });
    expect(empty!.headers, <String, String>{});
  });
}
