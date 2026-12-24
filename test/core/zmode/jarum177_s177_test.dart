import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/source_order_prefs.dart';

void main() {
  List<({EntityId id, String name})> pool(List<String> ids) =>
      [for (final i in ids) (id: EntityId(i), name: i)];
  SourceRecord Function(EntityId) records(Map<String, SourceRecord> m) =>
      (id) => m[id] ?? (plays: 0, health: SourceHealth.ok, responseMs: null);
  List<String> ids(List<({EntityId id, String name})> l) =>
      [for (final s in l) s.id];

  test('jarum177 negative responseMs is unknown, never fastest', () {
    final out = rankByRecord(
      pool(['corrupt', 'legit', 'unknown']),
      records({
        'corrupt': (plays: 5, health: SourceHealth.ok, responseMs: -9999),
        'legit': (plays: 5, health: SourceHealth.ok, responseMs: 50),
        'unknown': (plays: 5, health: SourceHealth.ok, responseMs: null),
      }),
      trialSlots: 0,
    );
    expect(ids(out), ['legit', 'corrupt', 'unknown']);
  });

  test('jarum177 legit zero responseMs preserved exactly', () {
    final out = rankByRecord(
      pool(['legit', 'instant']),
      records({
        'legit': (plays: 5, health: SourceHealth.ok, responseMs: 50),
        'instant': (plays: 5, health: SourceHealth.ok, responseMs: 0),
      }),
      trialSlots: 0,
    );
    expect(ids(out), ['instant', 'legit']);
  });
}
