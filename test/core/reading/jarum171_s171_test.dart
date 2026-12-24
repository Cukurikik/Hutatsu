import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/tap_zones.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('jarum171 non-finite or offscreen zone is rejected', () {
    expect(
      TapZone.fromJson({'l': double.nan, 't': 0, 'r': 1, 'b': 1, 'a': 'nextPage'}),
      isNull,
    );
    expect(
      TapZone.fromJson({'l': 0, 't': 0, 'r': double.infinity, 'b': 1, 'a': 'nextPage'}),
      isNull,
    );
    expect(
      TapZone.fromJson({'l': 2, 't': 0, 'r': 3, 'b': 1, 'a': 'nextPage'}),
      isNull,
    );
    expect(
      TapZone.fromJson({'l': -5, 't': -5, 'r': 5, 'b': 5, 'a': 'nextPage'}),
      isNull,
    );
  });

  test('jarum171 layout of only invalid zones falls back to default', () {
    final layout = TapZoneLayout.fromJsonString(
      '{"zones":[{"l":2,"t":0,"r":3,"b":1,"a":"nextPage"}]}',
      const EntityId(TapZoneLayout.paged),
    );
    expect(layout.zones.length, 3);
    expect(layout.actionAt(const Offset(0.9, 0.5)), ReaderAction.nextPage);
  });

  test('jarum171 valid zone is preserved exactly', () {
    final z = TapZone.fromJson(
      {'l': 0.25, 't': 0, 'r': 0.75, 'b': 1, 'a': 'nextPage'},
    );
    expect(z, isNotNull);
    expect(z!.bounds, Rect.fromLTRB(0.25, 0, 0.75, 1));
    expect(z.action, ReaderAction.nextPage);
  });
}
