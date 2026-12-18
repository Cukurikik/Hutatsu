// Release year moves with a my-list row through device transfer:
// allowlisted, range-checked (dropped, never clamped), and filled
// into an existing row that never recorded one.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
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
}
