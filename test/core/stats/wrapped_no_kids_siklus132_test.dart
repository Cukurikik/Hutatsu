import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pin132 wrapped share tanpa gate Kids, fail-closed lain utuh', () {
    final card =
        File('lib/core/stats/wrapped_share_card.dart').readAsStringSync();
    expect(card.contains('isKids'), isFalse);
    expect(card.contains('kidsProfile'), isFalse);
    expect(card.contains('WrappedShareBlock.kids'), isFalse);
    // Fail-closed lain utuh: identity, incognito, empty/adult-only.
    expect(card.contains('WrappedShareBlock.identityNotLoaded'), isTrue);
    expect(card.contains('WrappedShareBlock.incognito'), isTrue);
    expect(card.contains('WrappedShareBlock.empty'), isTrue);
    expect(card.contains('e.isAdult != true'), isTrue);

    final screen =
        File('lib/features/statistics/statistics_screen.dart')
            .readAsStringSync();
    final start = screen.indexOf('WrappedShareOutcome _shareOutcome()');
    expect(start, greaterThanOrEqualTo(0));
    final end = screen.indexOf('Future<void> _share()', start);
    expect(end, greaterThan(start));
    final wiring = screen.substring(start, end);
    expect(wiring.contains('isKids'), isFalse);
    expect(wiring.contains('identityLoaded'), isTrue);
    expect(wiring.contains('incognito'), isTrue);
  });
}
