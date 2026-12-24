// S86 jarum86: cast mentah anilist_service parseAniListCollection
// (jalur fetchList) — status/format/cover `as String?`, idMal/id/
// score/progress/episodes/chapters/nextAiringEpisode/updatedAt
// `as num?` (+ `as Map?`). Satu entri rusak tidak boleh TypeError
// meruntuhkan seluruh daftar atau terpotong senyap jadi id lain;
// fail-closed per-field, data valid tidak berubah (pin valid).
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

Map<String, Object?> _collection(List<Object?> entries) => {
      'data': {
        'MediaListCollection': {
          'lists': [
            {'entries': entries},
          ],
        },
      },
    };

Map<String, Object?> _entry({
  Object? status = 'CURRENT',
  Object? id = 100,
  Object? idMal = 21,
  Object? format = 'TV',
  Object? cover = 'https://img.example/21.jpg',
  Object? score = 9,
  Object? progress = 3,
  Object? episodes = 12,
  Object? chapters,
  Object? nextAiring,
  Object? updatedAt = 1700000000,
}) =>
    {
      'status': status,
      'score': score,
      'progress': progress,
      'updatedAt': updatedAt,
      'media': {
        'id': id,
        'idMal': idMal,
        'format': format,
        'coverImage': {'large': cover},
        'episodes': episodes,
        'chapters': chapters,
        'nextAiringEpisode': nextAiring,
        'title': {'romaji': 'Judul', 'english': 'Title'},
      },
    };

void main() {
  test('S86 status/format/cover rusak fail-closed, valid utuh', () {
    final out = parseAniListCollection(
      _collection([
        _entry(status: 7, idMal: 1),
        _entry(format: 7, cover: 7, idMal: 2),
        _entry(idMal: 3),
      ]),
      MediaKind.manga,
    );
    expect(out.length, 2);
    expect(out.first.item.malId, 2);
    expect(out.first.item.type, ProviderType.manga);
    expect(out.first.item.cover, isNull);
    expect(out.last.item.malId, 3);
    expect(out.last.item.cover, 'https://img.example/21.jpg');
  });

  test('S86 idMal/id rusak atau non-integral fail-closed', () {
    final out = parseAniListCollection(
      _collection([
        _entry(idMal: '21', id: 100),
        _entry(idMal: 1.5, id: '100'),
        _entry(idMal: 21, id: 100),
      ]),
      MediaKind.anime,
    );
    expect(out.length, 3);
    expect(out[0].item.malId, isNull);
    expect(out[0].item.anilistId, 100);
    expect(out[0].item.id, 'tracker:anilist:100');
    expect(out[1].item.malId, isNull);
    expect(out[1].item.anilistId, isNull);
    expect(out[2].item.malId, 21);
    expect(out[2].item.anilistId, 100);
  });

  test('S86 score/progress/total/nextAiring/updatedAt rusak fail-closed',
      () {
    final out = parseAniListCollection(
      _collection([
        _entry(
          idMal: 5,
          score: '9',
          progress: '3',
          episodes: '12',
          chapters: 24,
          nextAiring: 'x',
          updatedAt: 'x',
        ),
        _entry(
          idMal: 6,
          nextAiring: {'episode': '4'},
        ),
        _entry(idMal: 7, nextAiring: {'episode': 4}),
      ]),
      MediaKind.anime,
    );
    expect(out.length, 3);
    expect(out[0].score, isNull);
    expect(out[0].progress, isNull);
    expect(out[0].totalEpisodes, 24);
    expect(out[0].nextAiringEpisode, isNull);
    expect(out[0].updatedAt, isNull);
    expect(out[1].nextAiringEpisode, isNull);
    expect(out[2].score, 9.0);
    expect(out[2].progress, 3);
    expect(out[2].totalEpisodes, 12);
    expect(out[2].nextAiringEpisode, 4);
    expect(out[2].updatedAt, isNotNull);
  });
}
