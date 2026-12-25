import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus329 unassigned/private-use-only text fails closed', () {
    final junkOnly = <String>[
      '\u{FFFE}',
      '\u{FFFF}',
      '\u{FDD0}',
      '\u{0378}',
      '\u{E000}',
      '\u{F8FF}',
      '\u{10FFFE}',
      ' \u{E000}\u{FFFE} ',
    ];
    for (final junk in junkOnly) {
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
        {'episode_number': 99, 'name': '\u{FFFE}\u{E000}'},
        {'episode_number': 98, 'overview': '\u{FFFF}'},
      ],
    });
    expect(t.containsKey(99), isFalse);
    expect(t.containsKey(98), isFalse);
  });

  test('siklus329 visible text with unassigned/private-use unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'Real \u{E000} Title', 'x-jat': 'Other'},
          'overview': 'Real \u{FFFE} summary',
          'summary': 'Other summary',
        },
        '2': {
          'title': {'en': '\u{FFFD}'},
          'overview': '\u{1F600}',
        },
      },
    });
    expect(a[1]?.title, 'Real \u{E000} Title');
    expect(a[1]?.overview, 'Real \u{FFFE} summary');
    expect(a[2]?.title, '\u{FFFD}');
    expect(a[2]?.overview, '\u{1F600}');
  });
}
