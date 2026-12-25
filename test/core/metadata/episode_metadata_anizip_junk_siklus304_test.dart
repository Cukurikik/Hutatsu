import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus304 junk duplicate AniZip episode keys never poison', () {
    final m = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '-3': {'title': 'Neg', 'image': 'https://x/neg.jpg'},
        '0': {'title': 'Zero', 'image': 'https://x/zero.jpg'},
        '1': {'title': 'Real1', 'image': 'https://x/real1.jpg'},
        '01': {'title': 'Dup1', 'image': 'https://x/dup1.jpg'},
        '2': {'title': 'Real2', 'image': 'https://x/real2.jpg'},
        '100001': {'title': 'Huge', 'image': 'https://x/huge.jpg'},
        'x': {'title': 'Junk'},
        '2.5': {'title': 'Frac'},
      },
    });
    expect(m.keys.toList()..sort(), [1, 2]);
    expect(m[1]?.title, 'Real1');
    expect(m[1]?.image, 'https://x/real1.jpg');
    expect(m[2]?.title, 'Real2');
  });

  test('siklus304 junk AniZip seasonNumber is dropped, never throws', () {
    int? season(Object? v) => EpisodeMetadataService.parseAniZipSeason({
          'episodes': {
            '1': {'seasonNumber': v},
          },
        });
    expect(season(1000), isNull);
    expect(season(2.9), isNull);
    expect(season('2'), isNull);
    expect(season(true), isNull);
    expect(season(0), isNull);
    expect(season(-3), isNull);
    // A junk entry must not hide or crash a real season beside it.
    expect(
      EpisodeMetadataService.parseAniZipSeason({
        'episodes': {
          '1': {'seasonNumber': '2'},
          '2': {'seasonNumber': 1000},
          '3': {'seasonNumber': 3},
          '4': {'seasonNumber': 0},
        },
      }),
      3,
    );
  });

  test('siklus304 valid AniZip payload stays exact', () {
    final m = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'title': 'One', 'image': 'https://x/1.jpg'},
        '100000': {'title': 'Last'},
      },
    });
    expect(m.keys.toList()..sort(), [1, 100000]);
    expect(m[1]?.image, 'https://x/1.jpg');
    expect(
      EpisodeMetadataService.parseAniZipSeason({
        'episodes': {
          '1': {'seasonNumber': 0},
          '2': {'seasonNumber': 999},
          '3': {'seasonNumber': 2.0},
        },
      }),
      2,
    );
  });
}
