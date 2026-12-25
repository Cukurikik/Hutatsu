import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus328 empty-glyph-only text fails closed, fallback wins', () {
    final emptyGlyphOnly = <String>[
      '\u{2800}',
      '\u{115F}',
      '\u{1160}',
      '\u{3164}',
      '\u{FFA0}',
      '\u{FFFC}',
      ' \u{2800}\u{3164} ',
    ];
    for (final junk in emptyGlyphOnly) {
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
        {'episode_number': 99, 'name': '\u{2800}\u{3164}'},
        {'episode_number': 98, 'overview': '\u{FFFC}'},
      ],
    });
    expect(t.containsKey(99), isFalse);
    expect(t.containsKey(98), isFalse);
  });

  test('siklus328 visible text with empty glyphs unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': '\u{2801}\u{2803}', 'x-jat': 'Other'},
          'overview': 'Real \u{2800} summary',
          'summary': 'Other summary',
        },
        '2': {
          'title': {'en': '\u{FFFD}'},
          'overview': '\u{D55C}\u{AD6D}',
        },
      },
    });
    expect(a[1]?.title, '\u{2801}\u{2803}');
    expect(a[1]?.overview, 'Real \u{2800} summary');
    expect(a[2]?.title, '\u{FFFD}');
    expect(a[2]?.overview, '\u{D55C}\u{AD6D}');
  });
}
