import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus331 control-only text fails closed', () {
    final junkOnly = <String>[
      '\u{0}',
      '\u{1}\u{2}',
      '\u{7}',
      '\u{8}',
      '\u{E}',
      '\u{1B}',
      '\u{7F}',
      '\u{80}',
      '\u{9F}',
      ' \u{0} ' ,
      // Whitespace Cc already closed by Dart trim on basis330; pinned
      // so the control-only shape stays closed alongside them.
      '\u{9}',
      '\u{A}',
      '\u{B}',
      '\u{C}',
      '\u{D}',
      '\u{85}',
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
        {'episode_number': 99, 'name': '\u{0}'},
        {'episode_number': 98, 'overview': '\u{7F}'},
      ],
    });
    expect(t.containsKey(99), isFalse);
    expect(t.containsKey(98), isFalse);
  });

  test('siklus331 visible text with controls unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'Real\u{0}Title', 'x-jat': 'Other'},
          'overview': 'Line1\nLine2\tEnd',
          'summary': 'Other summary',
        },
      },
    });
    expect(a[1]?.title, 'Real\u{0}Title');
    expect(a[1]?.overview, 'Line1\nLine2\tEnd');
  });
}
