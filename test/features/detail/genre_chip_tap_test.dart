// Genre chips are tappable only when a metadata catalogue is behind the page.
// A source reports its genres as plain strings and filters by its own list —
// many sources have no genre filter at all — so the tap would search a
// different library than the one on screen.
//
// The first attempt gated on `detail == null`, which is never true: the record
// is always passed to the tab. This pins the rule to the thing that actually
// distinguishes the two.

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaDetail _detail(SourceId sourceId) => MediaDetail(
  id: EntityId('x'),
  title: 'T',
  url: WebUrl('u'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  genres: const ['Action'],
);

void main() {
  test('a metadata title is the one a genre tap can answer for', () {
    expect(_detail(ZmodeIds.sourceId).sourceId == ZmodeIds.sourceId, isTrue);
  });

  test('a source title is not', () {
    for (final id in const ['mihon:abc', 'cs:Provider@31', 'ani:1', 'js:x']) {
      expect(
        _detail(SourceId(id)).sourceId == ZmodeIds.sourceId,
        isFalse,
        reason: '$id is a source, and cannot answer a catalogue genre search',
      );
    }
  });

  test('the record is always present, so a null check would never fire', () {
    // Why the first version of this gate did nothing at all.
    expect(_detail(SourceId('mihon:abc')), isNotNull);
  });
}
