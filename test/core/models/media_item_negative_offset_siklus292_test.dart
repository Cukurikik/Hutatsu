// Siklus292 pin: a catalogue release date carrying an impossible
// negative UTC offset (-12:01..-14:00) states no real instant, so
// it must state no release year either. Real offsets run
// -12:00..+14:00; the boundary values stay valid.

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';

void main() {
  test('impossible negative offsets state no year', () {
    for (final s in [
      '2021-01-01T10:00:00-12:01',
      '2021-01-01T10:00:00-13:30',
      '2021-01-01T10:00:00-14:00',
      '2021-01-01T10:00-1245',
    ]) {
      expect(parseReleaseYear(date: s), isNull, reason: s);
    }
    // An impossible-offset date does not block a valid later field.
    expect(
      parseReleaseYear(
        date: '2021-01-01T10:00:00-14:00',
        startDate: '2019-05-01',
      ),
      2019,
    );
  });

  test('real boundary offsets still state the year', () {
    for (final s in [
      '2021-01-01T10:00:00-12:00',
      '2021-01-01T10:00:00-11:59',
      '2021-01-01T10:00:00+14:00',
      '2021-01-01T10:00:00+09:00',
      '2021-01-01T10:00:00Z',
      '2021-01-01',
    ]) {
      expect(parseReleaseYear(date: s), 2021, reason: s);
    }
  });

  test('impossible positive offsets stay rejected', () {
    for (final s in [
      '2021-01-01T10:00:00+14:01',
      '2021-01-01T10:00:00+14:30',
      '2021-01-01T10:00:00+24:00',
      '2021-01-01T10:00:00-12:60',
    ]) {
      expect(parseReleaseYear(date: s), isNull, reason: s);
    }
  });
}
