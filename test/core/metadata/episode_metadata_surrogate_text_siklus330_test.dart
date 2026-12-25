import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus330 unpaired-surrogate-only text fails closed', () {
    final junkOnly = <String>[
      String.fromCharCode(0xD800),
      String.fromCharCode(0xDC00),
      String.fromCharCodes([0xD800, 0xD800]),
      String.fromCharCodes([0xDC00, 0xD800]),
      ' ${String.fromCharCode(0xDFFF)} ',
      // Zl/Zp already closed by Dart trim on basis329; pinned so the
      // separator-only shape stays closed alongside Cs.
      '\u{2028}',
      '\u{2029}',
      '\u{2028}\u{2029}',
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
        {'episode_number': 99, 'name': String.fromCharCode(0xD800)},
        {'episode_number': 98, 'overview': String.fromCharCode(0xDC00)},
      ],
    });
    expect(t.containsKey(99), isFalse);
    expect(t.containsKey(98), isFalse);
  });

  test('siklus330 visible text with surrogate/separator unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'Real\u{2028}Title', 'x-jat': 'Other'},
          'overview':
              'Real ${String.fromCharCode(0xD800)} summary',
          'summary': 'Other summary',
        },
        '2': {
          'title': {'en': '\u{1F600}'},
          'overview': '\u{FFFD}',
        },
      },
    });
    expect(a[1]?.title, 'Real\u{2028}Title');
    expect(a[1]?.overview,
        'Real ${String.fromCharCode(0xD800)} summary');
    expect(a[2]?.title, '\u{1F600}');
    expect(a[2]?.overview, '\u{FFFD}');
  });
}
