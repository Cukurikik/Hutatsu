import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/series_groups.dart';

// Siklus108 RB2 lime: SeriesGroup.fromMap must fail closed on
// junk position/cover_member_key instead of crashing with a
// cast TypeError. fromMap runs synchronously in all() during
// My List / series build and on cloud pull rows, so one junk
// row must not take down the whole list.
void main() {
  Map<String, Object?> row({Object? position = 3, Object? cover = 'k1'}) => {
        'id': 'g1',
        'title': 'Fate',
        'position': position,
        'member_keys': ['k1', 'k2'],
        'cover_mode': 'entry',
        'cover_member_key': cover,
      };

  test('junk position fails closed to 0, group survives', () {
    for (final junk in ['3', true, [3], {'p': 3}]) {
      final g = SeriesGroup.fromMap(row(position: junk));
      expect(g, isNotNull, reason: 'position=$junk');
      expect(g!.position, 0, reason: 'position=$junk');
      expect(g.coverMemberKey, 'k1');
    }
  });

  test('junk cover_member_key fails closed to null, group survives', () {
    for (final junk in [7, true, ['k1'], {'k': 'k1'}]) {
      final g = SeriesGroup.fromMap(row(cover: junk));
      expect(g, isNotNull, reason: 'cover=$junk');
      expect(g!.coverMemberKey, isNull, reason: 'cover=$junk');
      expect(g.position, 3);
    }
  });

  test('valid values round-trip exactly', () {
    final g = SeriesGroup.fromMap(row(position: 2.9));
    expect(g!.position, 2);
    expect(g.coverMemberKey, 'k1');
    expect(g.memberKeys, ['k1', 'k2']);
    final back = SeriesGroup.fromMap(g.toMap());
    expect(back!.position, 2);
    expect(back.coverMemberKey, 'k1');
    expect(SeriesGroup.fromMap(row(position: null, cover: null))!.position, 0);
  });

  test('all() with one junk row keeps the valid groups', () async {
    final dir = await Directory.systemTemp.createTemp('series108_test');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(SeriesGroupStore.boxName);
      await box.put('__series_groups__', [
        row(position: 'junk', cover: 42),
        {...row(), 'id': 'g2', 'title': 'Other', 'position': 1},
      ]);
      final all = SeriesGroupStore().all();
      expect(all.map((g) => g.id).toList(), ['g1', 'g2']);
      expect(all.first.position, 0);
      expect(all.first.coverMemberKey, isNull);
    } finally {
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}
