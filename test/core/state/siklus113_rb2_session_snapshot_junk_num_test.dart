import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/state/session_snapshot.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus113 RB2 lime: junk non-num values (String/List/Map/bool,
// legacy/hand-edited) in numeric fields of a stored snapshot must
// fail closed in SessionSnapshot.fromMap instead of crashing with
// a TypeError from an `as num?` cast. Required numerics
// (index/updatedMs) drop the snapshot; optional numerics
// (malId/positionMs/durationMs/pagePos/pageTotal) fall back to
// null/0, mirroring optString.
void main() {
  late Directory tempDir;

  Map<String, dynamic> goodMap() => SessionSnapshot(
    kind: SessionKind.player,
    sourceId: const SourceId('src1'),
    showId: 'show1',
    showTitle: 'Show',
    queue: [
      Episode(
        id: const EntityId('ep1'),
        title: 'Episode 1',
        number: 1,
        url: const WebUrl('https://example.invalid/ep1'),
      ),
    ],
    index: 0,
    malId: 42,
    positionMs: 1000,
    durationMs: 100000,
    updatedMs: 1000000,
  ).toMap();

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('session113_test');
    Hive.init(tempDir.path);
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('junk index/updatedMs drop snapshot, no crash', () {
    for (final junk in ['0', true, [0], {'v': 0}]) {
      expect(
        SessionSnapshot.fromMap(goodMap()..['index'] = junk),
        isNull,
        reason: 'index junk $junk',
      );
      expect(
        SessionSnapshot.fromMap(goodMap()..['updatedMs'] = junk),
        isNull,
        reason: 'updatedMs junk $junk',
      );
    }
  });

  test('junk optional numerics fall back, snapshot kept', () {
    final s = SessionSnapshot.fromMap(
      goodMap()
        ..['malId'] = '42'
        ..['positionMs'] = [1000]
        ..['durationMs'] = true
        ..['pagePos'] = {'p': 1}
        ..['pageTotal'] = '9',
    );
    expect(s, isNotNull);
    expect(s!.malId, isNull);
    expect(s.positionMs, 0);
    expect(s.durationMs, 0);
    expect(s.pagePos, 0);
    expect(s.pageTotal, 0);
    expect(s.index, 0);
  });

  test('non-finite numerics do not crash', () {
    expect(
      SessionSnapshot.fromMap(goodMap()..['index'] = double.nan),
      isNull,
    );
    expect(
      SessionSnapshot.fromMap(goodMap()..['updatedMs'] = double.infinity),
      isNull,
    );
    final s = SessionSnapshot.fromMap(
      goodMap()
        ..['malId'] = double.nan
        ..['positionMs'] = double.infinity,
    );
    expect(s, isNotNull);
    expect(s!.malId, isNull);
    expect(s.positionMs, 0);
  });

  test('store read of junk-numeric entry: null + dropped', () async {
    await SessionSnapshotStore.init();
    final box = Hive.box<Map>(SessionSnapshotStore.boxName);
    final junk = goodMap()..['index'] = '0';
    // Profile-scoped key shape is internal; seed every key the
    // store could read by saving a good snapshot first, then
    // overwriting its entry with the junk map.
    final store = SessionSnapshotStore();
    await store.save(SessionSnapshot.fromMap(goodMap())!);
    final key = box.keys.single;
    await box.put(key, junk);
    expect(store.read(nowMs: 1000000), isNull);
    expect(box.containsKey(key), isFalse);
  });

  test('valid numerics round-trip exactly', () {
    final s = SessionSnapshot.fromMap(
      goodMap()
        ..['index'] = 0.0
        ..['malId'] = 42.0
        ..['positionMs'] = 1500.9,
    );
    expect(s, isNotNull);
    expect(s!.index, 0);
    expect(s.malId, 42);
    expect(s.positionMs, 1500);
    expect(s.updatedMs, 1000000);
  });
}
