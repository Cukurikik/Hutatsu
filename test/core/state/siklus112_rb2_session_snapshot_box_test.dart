import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/state/session_snapshot.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus112 RB2 lime: a foreign-typed or closed
// 'session_snapshot' box must fail closed (null reads, inert
// writes, box untouched) instead of crashing with a HiveError
// from Hive.box<Map> in SessionSnapshotStore.
void main() {
  late Directory tempDir;

  SessionSnapshot snap() => SessionSnapshot(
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
    positionMs: 1000,
    durationMs: 100000,
    updatedMs: 1000000,
  );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('session112_test');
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

  test('foreign-typed open box: read null, no crash', () async {
    await Hive.openBox<int>(SessionSnapshotStore.boxName);
    final s = SessionSnapshotStore();
    expect(s.read(nowMs: 1000000), isNull);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(SessionSnapshotStore.boxName);
    await foreign.put('keep', 7);
    final s = SessionSnapshotStore();
    await s.save(snap());
    await s.clear();
    await s.clearIfMatches(
      kind: SessionKind.player,
      sourceId: const SourceId('src1'),
      showId: 'show1',
    );
    expect(await s.purgeProfile('default'), 0);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(SessionSnapshotStore.boxName), isTrue);
  });

  test('closed box: read null, writes inert, no reopen', () async {
    final s = SessionSnapshotStore();
    expect(s.read(nowMs: 1000000), isNull);
    await s.save(snap());
    await s.clear();
    expect(await s.purgeProfile('default'), 0);
    expect(Hive.isBoxOpen(SessionSnapshotStore.boxName), isFalse);
  });

  test('normal box: save/read/clear round-trip still works', () async {
    await SessionSnapshotStore.init();
    final s = SessionSnapshotStore();
    await s.save(snap());
    final read = s.read(nowMs: 1000000);
    expect(read, isNotNull);
    expect(read!.showId, 'show1');
    expect(read.index, 0);
    await s.clear();
    expect(s.read(nowMs: 1000000), isNull);
  });
}
