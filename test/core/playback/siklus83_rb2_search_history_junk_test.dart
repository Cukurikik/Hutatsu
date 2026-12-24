// Siklus83 RB2 lime: entri junk di box search_history fail-closed.
// _stored() dulu men-stringify semua entri ('$e'), jadi null/angka/
// bool/list/map tampil sebagai chip riwayat palsu, whitespace lolos
// jadi chip blank, duplikat beda kapital dan daftar >12 melanggar
// invarian add() (trim + dedupe case-insensitive + cap 12).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_history.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('search_history_s83');
    Hive.init(dir.path);
    await SearchHistory.init();
    await IncognitoMode.init();
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> seed(List<Object?> raw) =>
      Hive.box(SearchHistory.boxName).put('queries', raw);

  test('junk non-string tidak tampil sebagai riwayat palsu', () async {
    await seed([null, 123, true, ['x'], {'a': 1}, 'Naruto']);
    expect(SearchHistory().recent(), ['Naruto']);
    expect(SearchHistory().suggestionsFor('nul'), isEmpty);
    expect(SearchHistory().suggestionsFor('12'), isEmpty);
  });

  test('entri whitespace dibuang, padding dinormalisasi trim', () async {
    await seed(['   ', '\t\n', '  One Piece  ', 'Bleach']);
    expect(SearchHistory().recent(), ['One Piece', 'Bleach']);
  });

  test('duplikat beda kapital disimpan sekali, yang terbaru menang',
      () async {
    await seed(['Naruto', 'naruto', 'NARUTO', 'Boruto']);
    expect(SearchHistory().recent(), ['Naruto', 'Boruto']);
  });

  test('daftar junk panjang dicap 12 seperti invarian add', () async {
    await seed([for (var i = 0; i < 20; i++) 'query $i']);
    final recent = SearchHistory().recent();
    expect(recent.length, 12);
    expect(recent.first, 'query 0');
    expect(recent.last, 'query 11');
  });

  test('riwayat sah utuh persis dan add membersihkan junk lama',
      () async {
    await seed([null, '  ', 'Naruto Shippuden', 'the naruto movie']);
    final s = SearchHistory();
    expect(s.recent(), ['Naruto Shippuden', 'the naruto movie']);
    await s.add('Boruto');
    expect(Hive.box(SearchHistory.boxName).get('queries'),
        ['Boruto', 'Naruto Shippuden', 'the naruto movie']);
  });
}
