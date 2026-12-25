import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('search history gate host has no kids leg siklus208', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('SearchHistory(');
    final end = src.indexOf('SavedSearchStore.init()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('store.isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('store.dataProfileId != kGuestProfileId'), isTrue);
    expect(
      gate.contains('if (!sl.isRegistered<ViewerProfileStore>()) return false;'),
      isTrue,
    );
  });
}
