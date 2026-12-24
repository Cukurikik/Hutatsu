// S111 jarum111: non-finite (JSON 1e999 -> Infinity / NaN box)
// di definisi anilist_service _svcInt/_svcId/_svcRowInt/_svcDouble
// + anilist_store _rowInt, sisa siklus110 (anilist_api saja).
// truncate()/toInt() non-finite throw Unsupported operation,
// meruntuhkan seluruh daftar/pending; field rusak fail-closed
// null, baris sah utuh (pin di tiap test).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

Map<String, Object?> _entry({
  Object? id = 100,
  Object? idMal = 21,
  Object? score = 9,
  Object? progress = 3,
  Object? episodes = 12,
  Object? updatedAt = 1700000000,
}) =>
    {
      'status': 'CURRENT',
      'score': score,
      'progress': progress,
      'updatedAt': updatedAt,
      'media': {
        'id': id,
        'idMal': idMal,
        'format': 'TV',
        'coverImage': {'large': 'https://img.example/21.jpg'},
        'episodes': episodes,
        'chapters': null,
        'nextAiringEpisode': null,
        'title': {'romaji': 'Judul', 'english': 'Title'},
      },
    };

void main() {
  test('S111 collection non-finite fail-closed, sah utuh', () {
    final out = parseAniListCollection(
      {
        'data': {
          'MediaListCollection': {
            'lists': [
              {
                'entries': [
                  _entry(
                    id: double.infinity,
                    idMal: double.nan,
                    score: double.infinity,
                    progress: double.infinity,
                    episodes: double.nan,
                    updatedAt: double.infinity,
                  ),
                  _entry(id: 101, idMal: 22),
                ],
              },
            ],
          },
        },
      },
      MediaKind.anime,
    );
    expect(out.length, 2);
    expect(out[0].item.malId, isNull);
    expect(out[0].item.anilistId, isNull);
    expect(out[0].score, isNull);
    expect(out[0].progress, isNull);
    expect(out[0].totalEpisodes, isNull);
    expect(out[0].updatedAt, isNull);
    expect(out[1].item.malId, 22);
    expect(out[1].progress, 3);
    expect(out[1].totalEpisodes, 12);
    expect(out[1].score, 9);
  });

  test('S111 pending box non-finite fail-closed, sah utuh', () async {
    final dir = await Directory.systemTemp.createTemp('jarum111_test');
    Hive.init(dir.path);
    await AniListStore.init();
    try {
      await Hive.box('anilist').put('pending', [
        {
          'malId': double.infinity,
          'title': 'Rusak',
          'episode': double.nan,
          'kind': 'anime',
          'novel': false,
        },
        {
          'malId': 21,
          'title': 'Naruto',
          'episode': 3,
          'kind': 'anime',
          'novel': false,
        },
      ]);
      final rows = AniListStore().pendingScrobbles;
      expect(rows.length, 2);
      expect(rows[0]['malId'], isNull);
      expect(rows[0]['episode'], isNull);
      expect(rows[0]['title'], 'Rusak');
      expect(rows[1]['malId'], 21);
      expect(rows[1]['episode'], 3);
    } finally {
      await Hive.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });
}
