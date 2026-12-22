import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus77 RB3 luna: one malformed AniList entry must not throw away the
// whole airing range. Broken optional fields degrade per-entry
// (null/0/empty); an entry with no usable title or an out-of-range
// airingAt is dropped alone, siblings survive.
Map<String, dynamic> _entry({
  Object? episode = 3,
  Object? airingAt = 1783000000,
  Map<String, dynamic>? media,
}) =>
    {
      'episode': episode,
      'airingAt': airingAt,
      'media': media ??
          {
            'idMal': 111,
            'isAdult': false,
            'title': {'english': 'English Name', 'romaji': 'Romaji Name'},
            'coverImage': {'large': 'http://x/c.jpg'},
            'bannerImage': 'http://x/b.jpg',
            'format': 'TV',
            'description': 'A <b>fine</b> show.',
          },
    };

Map<String, dynamic> _media(Map<String, dynamic> overrides) => {
      'idMal': 111,
      'isAdult': false,
      'title': {'english': 'English Name', 'romaji': 'Romaji Name'},
      'coverImage': {'large': 'http://x/c.jpg'},
      'bannerImage': 'http://x/b.jpg',
      'format': 'TV',
      'description': 'A <b>fine</b> show.',
      ...overrides,
    };

List<dynamic> _parse(List<dynamic> schedules) => parseAiringSchedules({
      'Page': {'airingSchedules': schedules},
    });

void main() {
  test('valid entry still maps every field', () {
    final out = _parse([_entry()]);
    expect(out.length, 1);
    expect(out.first.title, 'English Name');
    expect(out.first.altTitle, 'Romaji Name');
    expect(out.first.malId, 111);
    expect(out.first.episode, 3);
    expect(out.first.format, 'TV');
    expect(out.first.coverUrl, 'http://x/c.jpg');
    expect(out.first.bannerUrl, 'http://x/b.jpg');
    expect(out.first.synopsis, 'A fine show.');
  });

  test('broken optional field types degrade per-entry, siblings survive',
      () {
    final out = _parse([
      _entry(media: _media({'idMal': '111'})),
      _entry(media: _media({'idMal': -5})),
      _entry(
          media: _media({
        'title': {'english': 42, 'romaji': 'Romaji Only'}
      })),
      _entry(
          media: _media({
        'title': {'english': 'English Only', 'romaji': 42}
      })),
      _entry(media: _media({'coverImage': {'large': 42}})),
      _entry(media: _media({'bannerImage': 42})),
      _entry(media: _media({'format': 42})),
      _entry(media: _media({'description': 42})),
      _entry(episode: '3'),
      _entry(episode: -2),
      _entry(), // valid sibling last: whole range must not be lost
    ]);
    expect(out.length, 11);
    expect(out[0].malId, isNull);
    expect(out[1].malId, isNull);
    expect(out[2].title, 'Romaji Only');
    expect(out[2].altTitle, isNull);
    expect(out[3].title, 'English Only');
    expect(out[3].altTitle, isNull);
    expect(out[4].coverUrl, isNull);
    expect(out[5].bannerUrl, isNull);
    expect(out[6].format, '');
    expect(out[7].synopsis, isNull);
    expect(out[8].episode, 0);
    expect(out[9].episode, 0);
    expect(out[10].title, 'English Name');
    expect(out[10].malId, 111);
  });

  test('unusable title or out-of-range airingAt drops only that entry', () {
    final out = _parse([
      _entry(
          media: _media({
        'title': {'english': 42, 'romaji': null}
      })),
      _entry(airingAt: 9223372036854775807),
      _entry(airingAt: -1),
      _entry(airingAt: '1783000000'),
      _entry(),
    ]);
    expect(out.length, 1);
    expect(out.first.title, 'English Name');
  });

  test('whitespace-only english falls back to romaji', () {
    final out = _parse([
      _entry(
          media: _media({
        'title': {'english': '   ', 'romaji': 'Romaji Ws'}
      })),
    ]);
    expect(out.length, 1);
    expect(out.first.title, 'Romaji Ws');
  });
}
