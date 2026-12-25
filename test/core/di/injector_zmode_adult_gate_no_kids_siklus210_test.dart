import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('injector zmode adult gate host has no kids leg siklus210', () {
    final src = File('lib/core/di/injector_zmode.dart').readAsStringSync();
    final start = src.indexOf('AniListCatalogue(');
    final end = src.indexOf('tmdb: TmdbCatalogue', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(
      gate.contains('sl<PlaybackPrefs>().adultMetadata &&'),
      isTrue,
    );
    expect(
      gate.contains('sl<ViewerProfileStore>().isLoadedForCurrentUser'),
      isTrue,
    );
  });
}
