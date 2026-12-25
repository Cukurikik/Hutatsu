import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail source transparency host gate has no kids leg siklus192', () {
    final src = File(
      'lib/features/detail/detail_source_transparency.dart',
    ).readAsStringSync();
    final start = src.indexOf('SourceTransparencyContext _readContext()');
    final end = src.indexOf('Label for the direct candidate', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('kGuestProfileId'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('dataProfileId'), isTrue);
    expect(gate.contains('torrentIdentity'), isTrue);
  });
}
