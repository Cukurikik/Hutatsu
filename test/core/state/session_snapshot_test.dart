import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/state/session_snapshot.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode ep(int n) => Episode(
  id: EntityId('ep$n'),
  title: 'Episode $n',
  number: n.toDouble(),
  url: WebUrl('https://example.invalid/ep$n'),
);

SessionSnapshot playerSnap({
  int index = 1,
  int positionMs = 600000,
  int durationMs = 1440000,
  int updatedMs = 1000000,
  int queueLength = 3,
}) => SessionSnapshot(
  kind: SessionKind.player,
  sourceId: const SourceId('src1'),
  showId: 'https://example.invalid/show',
  showTitle: 'Show',
  showUrl: 'https://example.invalid/show',
  category: 'sub',
  queue: [for (var i = 1; i <= queueLength; i++) ep(i)],
  index: index,
  positionMs: positionMs,
  durationMs: durationMs,
  updatedMs: updatedMs,
);

void main() {
  late Directory dir;
  late SessionSnapshotStore store;
  var profile = 'default';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('session_snapshot_test');
    Hive.init(dir.path);
    await SessionSnapshotStore.init();
    profile = 'default';
    store = SessionSnapshotStore(currentProfileId: () => profile);
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('player snapshot round-trips queue, index and position', () async {
    await store.save(playerSnap());
    final read = store.read(nowMs: 1000000 + 60000);
    expect(read, isNotNull);
    expect(read!.kind, SessionKind.player);
    expect(read.queue.map((e) => e.id), ['ep1', 'ep2', 'ep3']);
    expect(read.index, 1);
    expect(read.current.id, 'ep2');
    expect(read.positionMs, 600000);
    expect(read.category, 'sub');
  });

  test('reader snapshot round-trips chapter and page', () async {
    await store.save(
      SessionSnapshot(
        kind: SessionKind.reader,
        sourceId: const SourceId('src2'),
        showId: 'show2',
        showTitle: 'Manga',
        queue: [ep(1), ep(2)],
        index: 0,
        pagePos: 7,
        pageTotal: 20,
        updatedMs: 1000000,
      ),
    );
    final read = store.read(nowMs: 1000000);
    expect(read!.kind, SessionKind.reader);
    expect(read.pagePos, 7);
    expect(read.pageTotal, 20);
  });

  test('stale snapshot is dropped, not offered', () async {
    await store.save(playerSnap());
    final later = 1000000 + SessionSnapshot.maxAgeMs + 1;
    expect(store.read(nowMs: later), isNull);
    expect(store.read(nowMs: 1000000), isNull, reason: 'entry deleted');
  });

  test('finished player session clears instead of saving', () async {
    await store.save(playerSnap());
    await store.save(playerSnap(positionMs: 1400000));
    expect(store.read(nowMs: 1000000), isNull);
  });

  test('last page of last chapter is finished', () async {
    await store.save(
      SessionSnapshot(
        kind: SessionKind.reader,
        sourceId: const SourceId('src2'),
        showId: 'show2',
        showTitle: 'Manga',
        queue: [ep(1)],
        index: 0,
        pagePos: 19,
        pageTotal: 20,
        updatedMs: 1000000,
      ),
    );
    expect(store.read(nowMs: 1000000), isNull);
  });

  test('incognito neither writes nor reads', () async {
    IncognitoMode.notifier.value = true;
    await store.save(playerSnap());
    IncognitoMode.notifier.value = false;
    expect(store.read(nowMs: 1000000), isNull);

    await store.save(playerSnap());
    IncognitoMode.notifier.value = true;
    expect(store.read(nowMs: 1000000), isNull);
    IncognitoMode.notifier.value = false;
    expect(store.read(nowMs: 1000000), isNotNull);
  });

  test('profile isolation and purge', () async {
    await store.save(playerSnap());
    profile = 'profile-b';
    expect(store.read(nowMs: 1000000), isNull);
    await store.save(playerSnap());
    expect(await store.purgeProfile('profile-b'), 1);
    expect(store.read(nowMs: 1000000), isNull);
    profile = 'default';
    expect(store.read(nowMs: 1000000), isNotNull);
  });

  test('clearIfMatches only clears the same session', () async {
    await store.save(playerSnap());
    await store.clearIfMatches(
      kind: SessionKind.reader,
      sourceId: const SourceId('src1'),
      showId: 'https://example.invalid/show',
    );
    expect(store.read(nowMs: 1000000), isNotNull);
    await store.clearIfMatches(
      kind: SessionKind.player,
      sourceId: const SourceId('src1'),
      showId: 'https://example.invalid/show',
    );
    expect(store.read(nowMs: 1000000), isNull);
  });

  test('long queue is windowed around the current index', () async {
    await store.save(playerSnap(index: 900, queueLength: 1000));
    final read = store.read(nowMs: 1000000)!;
    expect(read.queue.length, SessionSnapshotStore.maxQueue);
    expect(read.current.id, 'ep901');
    expect(read.index, 200); // window clamped to queue end
  });

  test('exit clear issued after unawaited save wins the race', () async {
    final saving = store.save(playerSnap());
    final clearing = store.clearIfMatches(
      kind: SessionKind.player,
      sourceId: const SourceId('src1'),
      showId: 'https://example.invalid/show',
    );
    await Future.wait([saving, clearing]);
    expect(store.read(nowMs: 1000000), isNull);
  });

  test('finished save does not clear a different session', () async {
    await store.save(playerSnap());
    await store.save(
      SessionSnapshot(
        kind: SessionKind.reader,
        sourceId: const SourceId('src2'),
        showId: 'show2',
        showTitle: 'Manga',
        queue: [ep(1)],
        index: 0,
        pagePos: 19,
        pageTotal: 20,
        updatedMs: 1000000,
      ),
    );
    expect(store.read(nowMs: 1000000), isNotNull);
  });

  test('corrupt entries decode to null', () {
    expect(SessionSnapshot.fromMap(null), isNull);
    expect(SessionSnapshot.fromMap({'v': 2}), isNull);
    final good = playerSnap().toMap();
    expect(SessionSnapshot.fromMap({...good, 'index': 99}), isNull);
    expect(SessionSnapshot.fromMap({...good, 'queue': []}), isNull);
    expect(
      SessionSnapshot.fromMap({
        ...good,
        'queue': [
          {'id': 'x'},
        ],
      }),
      isNull,
    );
    expect(SessionSnapshot.fromMap({...good, 'kind': 'echo'}), isNull);
  });
}
