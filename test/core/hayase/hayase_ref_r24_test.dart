// R24 karakterisasi HayaseRef parse: test lama memin
// round-trip; di sini dipin perilaku input rusak/tepi dari
// URL yang bisa datang dari deep link/backup: skema/host/
// versi/id salah throw, judul rusak jadi kosong (bukan
// crash), judul dibatasi 12 x 300 char, angka non-positif
// jadi null, format di-uppercase.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hayase/hayase_ref.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

String _titlesParam(List<Object?> titles) =>
    base64Url.encode(utf8.encode(jsonEncode(titles)));

void main() {
  test('foreign scheme/host/version/id throw FormatException', () {
    for (final bad in [
      'https://ref?v=1&id=5',
      'hayase://other?v=1&id=5',
      'hayase://ref?v=2&id=5',
      'hayase://ref?v=1',
      'hayase://ref?v=1&id=0',
      'hayase://ref?v=1&id=-3',
      'hayase://ref?v=1&id=abc',
      'bukan url sama sekali',
    ]) {
      expect(
        () => HayaseRef.parse(WebUrl(bad)),
        throwsFormatException,
        reason: bad,
      );
      expect(HayaseRef.isRef(WebUrl(bad)), bad.startsWith('hayase://ref'));
    }
  });

  test('broken titles payload degrades to empty, ref still parses', () {
    final ref = HayaseRef.parse(
      const WebUrl('hayase://ref?v=1&id=5&t=%%%bukan-base64%%%&f=movie'),
    );
    expect(ref.anilistId, 5);
    expect(ref.titles, isEmpty);
    expect(ref.displayTitle, '');
    expect(ref.isMovie, isTrue, reason: 'format di-uppercase saat parse');
  });

  test('titles are trimmed, capped at 12 entries of 300 chars', () {
    final titles = <Object?>[
      '  First  ',
      '',
      42,
      'x' * 400,
      for (var i = 0; i < 15; i++) 'Title $i',
    ];
    final ref = HayaseRef.parse(
      WebUrl('hayase://ref?v=1&id=5&t=${_titlesParam(titles)}'),
    );
    expect(ref.titles, hasLength(12));
    expect(ref.titles.first, 'First');
    expect(ref.titles[1], hasLength(300));
  });

  test('non-positive counts/episode become null; adult only on a=1', () {
    final ref = HayaseRef.parse(
      const WebUrl('hayase://ref?v=1&id=5&n=0&e=-2&a=yes'),
    );
    expect(ref.episodeCount, isNull);
    expect(ref.episode, isNull);
    expect(ref.isAdult, isFalse);
    final adult = HayaseRef.parse(
      const WebUrl('hayase://ref?v=1&id=5&n=12&e=3&a=1'),
    );
    expect((adult.episodeCount, adult.episode, adult.isAdult), (12, 3, true));
  });

  test('source id parse rejects empty tag or extension', () {
    expect(parseHayaseSourceId('hayase:tag/ext'), isNotNull);
    expect(parseHayaseSourceId('hayase:/ext'), isNull);
    expect(parseHayaseSourceId('hayase:tag/'), isNull);
    expect(parseHayaseSourceId('nuvio:tag/ext'), isNull);
    expect(isHayaseSourceId('hayase:tag/ext'), isTrue);
    // Tag stabil untuk kunci sama, beda untuk kunci beda.
    expect(hayaseRepoTag('repo-a'), hayaseRepoTag('repo-a'));
    expect(hayaseRepoTag('repo-a'), isNot(hayaseRepoTag('repo-b')));
    expect(hayaseRepoTag('repo-a'), matches(RegExp(r'^-?[0-9a-f]{16}$')));
  });
}
