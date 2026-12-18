// Release year moves with a my-list row through device transfer:
// allowlisted, range-checked (dropped, never clamped), and filled
// into an existing row that never recorded one.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';

Map<String, dynamic> _profile() => {
  'id': 'prof-b',
  'name': 'Bee',
  'bio': '',
  'avatar': 1,
  'isKids': false,
};

Map<String, dynamic> _row({Object? year, bool withYear = true}) => {
  'sourceId': 'src',
  'id': '1',
  'title': 'Show',
  'url': 'https://example.com/show/1',
  'type': 'anime',
  'isAdult': false,
  if (withYear) 'releaseYear': year,
};

ValidatedTransferPayload _validated(List<Map<String, dynamic>> myList) =>
    validateTransferPayload(
      utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: TransferSnapshot(profile: _profile(), myList: myList),
            transferId: 'a' * 64,
            createdAtMs: 1,
          ),
        ),
      ),
    );

TransferMergePlan _plan(
  List<Map<String, dynamic>> incoming,
  List<Map<String, dynamic>> current,
) => computeTransferPlan(
  payload: _validated(incoming),
  current: TransferSnapshot(profile: _profile(), myList: current),
  targetProfileId: 'prof-b',
  applySettings: false,
);

void main() {
  test('a new row carries its year; the write validates', () {
    final plan = _plan([_row(year: 2020)], const []);
    final write = plan.writes.singleWhere((w) => w.box == 'my_list');
    expect((write.value as Map)['releaseYear'], 2020);
    expect(isValidTransferWrite(write.box, write.key, write.value), isTrue);
  });

  test('out-of-range and wrong-typed years drop, never clamp', () {
    for (final bad in [1899, 2101, 99999, '2020', 2020.5, true]) {
      final plan = _plan([_row(year: bad)], const []);
      final write = plan.writes.singleWhere((w) => w.box == 'my_list');
      expect(
        (write.value as Map).containsKey('releaseYear'),
        isFalse,
        reason: '$bad',
      );
    }
  });

  test('existing row without a year is filled, other fields kept', () {
    final plan = _plan([_row(year: 2020)], [_row(withYear: false)]);
    final write = plan.writes.singleWhere((w) => w.box == 'my_list');
    final value = write.value as Map;
    expect(value['releaseYear'], 2020);
    expect(value['title'], 'Show');
    expect(plan.preview.updatedRows, 1);
    expect(isValidTransferWrite(write.box, write.key, write.value), isTrue);
  });

  test('existing valid year is never replaced', () {
    final plan = _plan([_row(year: 2020)], [_row(year: 2011)]);
    expect(plan.writes.where((w) => w.box == 'my_list'), isEmpty);
  });

  test('existing row outside the allowlist is left untouched', () {
    final current = _row(withYear: false)
      ..['coverHeaders'] = {'Authorization': 'secret'};
    final plan = _plan([_row(year: 2020)], [current]);
    expect(plan.writes.where((w) => w.box == 'my_list'), isEmpty);
  });

  // The receiver snapshot is the raw Hive row: MediaItem.toJson()
  // verbatim, many null-valued keys and coverHeaders: null. The
  // fill must work on THAT shape, not only on minimal rows.
  Map<String, dynamic> productionRow() => MediaItem(
    id: const EntityId('1'),
    title: 'Show',
    englishTitle: 'Show EN',
    cover: const ImageUrl('https://example.com/cover.jpg'),
    url: const WebUrl('https://example.com/show/1'),
    type: ProviderType.anime,
    sourceId: const SourceId('src'),
    savedAtMs: 1700000000000,
    genres: const ['Action'],
    score: 80,
  ).toJson();

  test('production toJson row without a year is filled losslessly', () {
    final current = productionRow();
    // Pin the production shape this regressed on.
    expect(current['coverHeaders'], isNull);
    expect(current['releaseYear'], isNull);
    expect(current.values.where((v) => v == null).length, greaterThan(5));

    final plan = _plan([_row(year: 2020)], [current]);
    final write = plan.writes.singleWhere((w) => w.box == 'my_list');
    final value = Map<String, dynamic>.from(write.value as Map);
    expect(value['releaseYear'], 2020);
    expect(plan.preview.updatedRows, 1);
    // Every non-null field survives; only nulls are gone.
    for (final e in current.entries) {
      if (e.value != null) expect(value[e.key], e.value, reason: e.key);
    }
    expect(value.values.any((v) => v == null), isFalse);
    expect(MediaItem.fromJson(value).releaseYear, 2020);
    // The write passes commit validation, and the journal can
    // restore the previous production row verbatim.
    expect(isValidTransferWrite(write.box, write.key, write.value), isTrue);
    expect(
      isValidJournalRestore(write.box, write.key, current, existed: true),
      isTrue,
    );
  });

  test('production row with real coverHeaders is left untouched', () {
    final current = productionRow()
      ..['coverHeaders'] = {'Referer': 'https://example.com/'};
    final plan = _plan([_row(year: 2020)], [current]);
    expect(plan.writes.where((w) => w.box == 'my_list'), isEmpty);
  });

  test('non-null future field, truncation and clamp all skip the fill', () {
    final future = productionRow()..['futureField'] = 'keep-me';
    expect(
      _plan([_row(year: 2020)], [future]).writes.where(
        (w) => w.box == 'my_list',
      ),
      isEmpty,
    );
    final manyGenres = productionRow()
      ..['genres'] = [for (var i = 0; i < 33; i++) 'g$i'];
    expect(
      _plan([_row(year: 2020)], [manyGenres]).writes.where(
        (w) => w.box == 'my_list',
      ),
      isEmpty,
    );
    final clamped = productionRow()..['score'] = 150;
    expect(
      _plan([_row(year: 2020)], [clamped]).writes.where(
        (w) => w.box == 'my_list',
      ),
      isEmpty,
    );
  });

  test('existing year in string/double/ISO shape is never replaced', () {
    for (final existing in ['2011', 2011.0, '2011-04-01']) {
      final current = productionRow()..['releaseYear'] = existing;
      final plan = _plan([_row(year: 2020)], [current]);
      expect(
        plan.writes.where((w) => w.box == 'my_list'),
        isEmpty,
        reason: '$existing',
      );
    }
  });

  test('journal restore still refuses non-null extra fields', () {
    final current = productionRow()
      ..['coverHeaders'] = {'Referer': 'https://example.com/'};
    final plan = _plan([_row(year: 2020)], [productionRow()]);
    final write = plan.writes.singleWhere((w) => w.box == 'my_list');
    expect(
      isValidJournalRestore(write.box, write.key, current, existed: true),
      isFalse,
    );
    // And a plan write may not carry nulls: tolerance is journal-only.
    expect(
      isValidTransferWrite(write.box, write.key, productionRow()),
      isFalse,
    );
  });
}
