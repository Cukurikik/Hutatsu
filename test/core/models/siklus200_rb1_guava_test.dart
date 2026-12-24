// siklus200: html/title ChapterText.fromJson yang
// mistyped/legacy tidak boleh di-stringify jadi teks
// bab/judul sampah ('123','[x]') yang dirender reader;
// hanya String diterima persis, html mistyped jatuh ke
// text sah, sekelas PageImage siklus199.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/page_content.dart';

void main() {
  test('mistyped html/title dropped, text fallback kept', () {
    for (final bad in [123, true, ['x'], {'k': 'v'}]) {
      final t = ChapterText.fromJson({'html': bad, 'title': bad});
      expect(t.html, '', reason: '$bad');
      expect(t.title, isNull, reason: '$bad');
    }
    final fb = ChapterText.fromJson({'html': 123, 'text': 'plain'});
    expect(fb.html, 'plain');
    final fb2 = ChapterText.fromJson({'html': null, 'text': 'plain'});
    expect(fb2.html, 'plain');
  });

  test('valid/absent/empty exact', () {
    final v = ChapterText.fromJson({'html': '<p>hi</p>', 'title': 'Ch 1'});
    expect(v.html, '<p>hi</p>');
    expect(v.title, 'Ch 1');
    expect(ChapterText.fromJson({'text': 'plain'}).html, 'plain');
    final empty = ChapterText.fromJson({'html': '', 'text': 'plain'});
    expect(empty.html, '');
    final absent = ChapterText.fromJson({});
    expect(absent.html, '');
    expect(absent.title, isNull);
  });
}
