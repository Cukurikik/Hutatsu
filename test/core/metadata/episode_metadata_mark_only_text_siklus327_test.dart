import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus327 mark-only text fails closed, fallback wins', () {
    final markOnly = <String>[
      '́',
      '⃝',
      '️',
      '\u{E0100}',
      '͏',
      '឴',
      'ा',
      ' ́ ️ ',
    ];
    for (final junk in markOnly) {
      final a = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {
            'title': {'en': junk, 'x-jat': 'Real Title'},
            'overview': junk,
            'summary': 'Real summary',
          },
        },
      });
      expect(a[1]?.title, 'Real Title', reason: junk.codeUnits.toString());
      expect(a[1]?.overview, 'Real summary',
          reason: junk.codeUnits.toString());
    }
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 99, 'name': '́️'},
        {'episode_number': 98, 'overview': '\u{E0100}'},
      ],
    });
    expect(t.containsKey(99), isFalse);
    expect(t.containsKey(98), isFalse);
  });

  test('siklus327 visible text with marks unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'Café', 'x-jat': 'Other'},
          'overview': 'Real ️ summary',
          'summary': 'Other summary',
        },
        '2': {
          'title': {'en': 'कि'},
          'overview': 'नमस्ते',
        },
      },
    });
    expect(a[1]?.title, 'Café');
    expect(a[1]?.overview, 'Real ️ summary');
    expect(a[2]?.title, 'कि');
    expect(a[2]?.overview, 'नमस्ते');
  });
}
