import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/search/browse_sources_list.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// The Sources tab floats pinned sources into one group at the top, matching
// the source switcher. Pure ordering, so it needs neither Hive nor a widget
// tree — the widget test that tried was fighting the fake clock.

SourceRow _row(EntityId id) => (id: EntityId(id), label: id, repo: null, icon: null);

List<(String, List<SourceRow>)> _groups() => [
  ('Anime', [_row(EntityId('a1')), _row(EntityId('a2'))]),
  ('Movies', [_row(EntityId('m1'))]),
];

void main() {
  test('nothing pinned leaves the groups exactly as they were', () {
    final out = groupWithPinned(_groups(), const [], 'Pinned');
    expect(out.map((g) => g.$1), ['Anime', 'Movies']);
    expect(out.first.$2.map((s) => s.id), ['a1', 'a2']);
  });

  test('a pinned source leads, and leaves its category', () {
    final out = groupWithPinned(_groups(), const [EntityId('a2')], 'Pinned');
    expect(out.map((g) => g.$1), ['Pinned', 'Anime', 'Movies']);
    expect(out.first.$2.map((s) => s.id), ['a2']);
    // Listed once, not in both places.
    expect(out[1].$2.map((s) => s.id), ['a1']);
  });

  test('the pinned group crosses categories, in pin order', () {
    // Pin order, not the order the categories happen to be in: the list is
    // the user's own arrangement.
    final out = groupWithPinned(_groups(), const [EntityId('m1'), EntityId('a1')], 'Pinned');
    expect(out.first.$2.map((s) => s.id), ['m1', 'a1']);
    expect(out.map((g) => g.$1), ['Pinned', 'Anime']);
  });

  test('a category emptied by pinning is dropped, not left as a header', () {
    final out = groupWithPinned(_groups(), const [EntityId('m1')], 'Pinned');
    expect(out.map((g) => g.$1), ['Pinned', 'Anime']);
  });

  test('a pinned id that is not on screen is ignored', () {
    // Pins survive an uninstall, and the other kind-tabs hide rows too.
    final out = groupWithPinned(_groups(), const [EntityId('gone'), EntityId('a1')], 'Pinned');
    expect(out.first.$2.map((s) => s.id), ['a1']);
  });
}
