import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus326 invisible-only text fails closed, fallback wins', () {
    final invisible = <String>[
      '\u200b',
      '\u200c',
      '\u200d',
      '\u200e',
      '\u200f',
      '\u202a',
      '\u202e',
      '\u2060',
      '\u2066\u2069',
      ' \u200b\ufeff ',
    ];
    for (final junk in invisible) {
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
      expect(a[1]?.overview, 'Real summary', reason: junk.codeUnits.toString());
    }
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 99, 'name': '\u200b\ufeff'},
        {'episode_number': 98, 'overview': '\u2060'},
      ],
    });
    expect(t.containsKey(99), isFalse);
    expect(t.containsKey(98), isFalse);
  });

  test('siklus326 visible text with format chars unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'A\u200dB', 'x-jat': 'Other'},
          'overview': 'Real\u2060 summary',
          'summary': 'Other summary',
        },
        '2': {
          'title': '  Visible  ',
          'overview': '\ufeffVisible overview',
        },
      },
    });
    expect(a[1]?.title, 'A\u200dB');
    expect(a[1]?.overview, 'Real\u2060 summary');
    expect(a[2]?.title, 'Visible');
    expect(a[2]?.overview, 'Visible overview');
  });
}
