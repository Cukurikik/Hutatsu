import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus314 junk episode keys do not block the real episode', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '0x1': {'title': {'en': 'HexKey'}},
        '1': {'title': {'en': 'RealOne'}},
        ' 2': {'title': {'en': 'SpaceKey'}},
        '+3': {'title': {'en': 'PlusKey'}},
        '4': {'title': {'en': 'Four'}},
      },
    });
    expect(a[1]?.title, 'RealOne');
    expect(a.containsKey(2), isFalse);
    expect(a.containsKey(3), isFalse);
    expect(a[4]?.title, 'Four');
  });

  test('siklus314 junk rating/runtime strings fall back / fail closed', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '4': {
          'title': {'en': 'Four'},
          'rating': '8.5e0',
          'runtime': '0x18',
          'length': 27,
        },
        '5': {
          'title': {'en': 'Five'},
          'rating': ' 7.5 ',
          'runtime': ' 24 ',
          'length': 30,
        },
        '6': {
          'title': {'en': 'Six'},
          'rating': '+6.5',
          'runtime': '+22',
          'length': 31,
        },
      },
    });
    expect(a[4]?.rating, isNull);
    expect(a[4]?.runtime, 27);
    expect(a[5]?.rating, isNull);
    expect(a[5]?.runtime, 30);
    expect(a[6]?.rating, isNull);
    expect(a[6]?.runtime, 31);
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'T1', 'vote_average': '8.5e0', 'runtime': '0x18'},
      ],
    });
    expect(t[1]?.rating, isNull);
    expect(t[1]?.runtime, isNull);
  });

  test('siklus314 legitimate plain numeric strings unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '7': {
          'title': {'en': 'Seven'},
          'rating': '8.02',
          'runtime': '24',
          'length': 99,
        },
        '8': {'title': {'en': 'Eight'}, 'rating': '8', 'runtime': 25},
        '9': {'title': {'en': 'Nine'}, 'rating': 7.5, 'runtime': '26'},
      },
    });
    expect(a[7]?.rating, 8.02);
    expect(a[7]?.runtime, 24);
    expect(a[8]?.rating, 8.0);
    expect(a[8]?.runtime, 25);
    expect(a[9]?.rating, 7.5);
    expect(a[9]?.runtime, 26);
  });
}
