// R24 karakterisasi kotatsu_mapping + KotatsuSourceInfo:
// pemetaan JSON bridge sebelumnya hanya teruji lewat
// provider. Dipin langsung: status state, genre stringify,
// id episode branch/scanlator tidak menyatu, judul fallback
// nomor, halaman rusak dibuang per halaman + marker
// x-kota-src, cap halaman throw, dan getter source info.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_mapping.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_source_info.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  const sourceId = SourceId('kota:tag1/parser_a');

  test('media item maps state, genres and cover headers', () {
    final item = kotatsuMediaItem(
      {
        'url': 'ref-1',
        'title': 'Manga',
        'thumbnail_url': 'https://img.example/c.jpg',
        'state': 'ONGOING',
        'genres': ['Action', '', 7],
      },
      sourceId: sourceId,
      headers: const {'x-kota-src': 'tag1@pkg/parser_a'},
    );
    expect(item.title, 'Manga');
    expect(item.status, MediaStatus.ongoing);
    expect(item.genres, ['Action', '7']);
    expect(item.coverHeaders, {'x-kota-src': 'tag1@pkg/parser_a'});
    expect(item.sourceId, sourceId);

    final unknown = kotatsuMediaItem(
      {'url': 'r', 'title': 'T', 'state': 'WHATEVER'},
      sourceId: sourceId,
    );
    expect(unknown.status, isNull, reason: 'state asing = tanpa status');
    expect(unknown.coverHeaders, isNull);
    expect(unknown.cover, isNull);
  });

  test('detail prefers large cover and maps authors to studios', () {
    final detail = kotatsuMediaDetail(
      {
        'url': 'ref-1',
        'title': 'Manga',
        'large_cover_url': 'https://img.example/large.jpg',
        'thumbnail_url': 'https://img.example/small.jpg',
        'description': 'Desc',
        'state': 'FINISHED',
        'authors': ['Author A'],
      },
      const [],
      sourceId: sourceId,
    );
    expect(detail.cover, 'https://img.example/large.jpg');
    expect(detail.status, MediaStatus.completed);
    expect(detail.studios, ['Author A']);
    expect(detail.description, 'Desc');
  });

  test('episode id separates branch/scanlator, title falls back', () {
    final a = kotatsuEpisode({
      'url': 'u1',
      'number': 12.5,
      'volume': 2,
      'branch': 'EN',
      'scanlator': 'Group A',
    });
    expect(a.id, 'ch-12.5-EN · Group A');
    expect(a.title, 'Chapter 12.5');
    expect(a.number, 12.5);
    expect(a.season, 2);
    expect(a.scanlator, 'EN · Group A');

    final b = kotatsuEpisode({'url': 'u2', 'number': 12.5, 'branch': 'ID'});
    expect(b.id, isNot(a.id),
        reason: 'nomor sama cabang beda tidak menyatu progresnya');

    final unnumbered = kotatsuEpisode({'url': 'u3', 'number': 0});
    expect(unnumbered.id, 'u3');
    expect(unnumbered.number, isNull);
    expect(unnumbered.title, '');
    expect(unnumbered.date, isNull);

    final dated = kotatsuEpisode({
      'url': 'u4',
      'number': 3,
      'title': '  Named  ',
      'upload_date': 1700000000000,
    });
    expect(dated.title, 'Named');
    expect(dated.date, contains('2023-11-1'));
  });

  test('pages drop broken entries, keep headers + native marker', () {
    final pages = kotatsuPagesFromJson(
      [
        {'imageUrl': 'https://img.example/1.jpg', 'headers': {'Referer': 'r'}},
        {'imageUrl': null},
        {'imageUrl': ''},
        'bukan-map',
        {'imageUrl': 'https://img.example/2.jpg'},
      ],
      sourceId: sourceId,
      channelKey: 'tag1@pkg/parser_a',
    );
    expect(pages.map((p) => p.url), [
      'https://img.example/1.jpg',
      'https://img.example/2.jpg',
    ]);
    expect(pages.first.headers, {
      'Referer': 'r',
      'x-kota-src': 'tag1@pkg/parser_a',
    });
    expect(kotatsuPagesFromJson('bukan list', sourceId: sourceId), isEmpty);
    expect(
      () => kotatsuPagesFromJson(
        List.filled(kotatsuMaxPages + 1, {'imageUrl': 'x'}),
        sourceId: sourceId,
      ),
      throwsStateError,
      reason: 'melewati cap = error terlihat, bukan truncasi diam',
    );
  });

  test('source info getters derive repo tag, source id, channel key', () {
    const info = KotatsuSourceInfo(
      artifactKey: 'tag1@com.example.parser',
      runtimeKey: 'PARSER_A',
      name: 'Parser A',
      lang: 'en',
      baseUrl: BaseUrl('https://example.com'),
      pkg: 'com.example.parser',
      nsfw: false,
      contentType: 'MANGA',
      version: '1.0',
      versionCode: 3,
    );
    expect(info.repoTag, 'tag1');
    expect(info.sourceId, 'kota:tag1/PARSER_A');
    expect(info.channelKey, 'tag1@com.example.parser/PARSER_A');
    final flagged = info.withNsfw(true);
    expect(flagged.nsfw, isTrue);
    expect(flagged.artifactKey, info.artifactKey);
    expect(flagged.versionCode, 3);
    expect(info.nsfw, isFalse);

    const brokenKey = KotatsuSourceInfo(
      artifactKey: 'tanpa-at',
      runtimeKey: 'P',
      name: 'P',
      lang: 'en',
      baseUrl: BaseUrl(''),
      pkg: 'p',
      nsfw: true,
    );
    expect(brokenKey.repoTag, '');
  });
}
