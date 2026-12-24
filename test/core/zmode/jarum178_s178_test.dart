import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/zmode/match_store.dart';

void main() {
  test('jarum178 blank sourceId or showUrl is corrupt, never a pin', () {
    expect(
      SourceMatch.fromMap({
        'sourceId': '',
        'showUrl': 'https://x/show',
        'showId': '1',
        'showTitle': 'T',
        'pinned': true,
      }),
      isNull,
    );
    expect(
      SourceMatch.fromMap({
        'sourceId': '   ',
        'showUrl': 'https://x/show',
        'pinned': true,
      }),
      isNull,
    );
    expect(
      SourceMatch.fromMap({
        'sourceId': 'hianime',
        'showUrl': '  ',
        'pinned': true,
      }),
      isNull,
    );
  });

  test('jarum178 pinned empty showUrl is the chosen-but-no-match sentinel',
      () {
    final m = SourceMatch.fromMap({
      'sourceId': 'mihon:nato',
      'showUrl': '',
      'showId': '',
      'showTitle': '',
      'pinned': true,
    });
    expect(m?.sourceId, 'mihon:nato');
    expect(m?.showUrl, '');
    expect(m?.pinned, isTrue);
    // Unpinned empty url stays corruption.
    expect(
      SourceMatch.fromMap({
        'sourceId': 'mihon:nato',
        'showUrl': '',
        'pinned': false,
      }),
      isNull,
    );
  });

  test('jarum178 legit match preserved exactly', () {
    final m = SourceMatch.fromMap({
      'sourceId': 'cs:4K HDHUB',
      'showUrl': 'https://x/show',
      'showId': '7',
      'showTitle': 'T',
      'pinned': true,
    });
    expect(m?.sourceId, 'cs:4K HDHUB');
    expect(m?.showUrl, 'https://x/show');
    expect(m?.pinned, isTrue);
  });
}
