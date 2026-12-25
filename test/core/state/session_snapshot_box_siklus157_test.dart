import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/state/session_snapshot.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

SessionSnapshot snap() => SessionSnapshot(
      kind: SessionKind.player,
      sourceId: const SourceId('src1'),
      showId: 'show1',
      showTitle: 'Show',
      queue: [
        for (var i = 1; i <= 3; i++)
          Episode(
            id: EntityId('ep$i'),
            title: 'Episode $i',
            number: i.toDouble(),
            url: WebUrl('https://example.invalid/ep$i'),
          ),
      ],
      index: 0,
      updatedMs: DateTime.now().millisecondsSinceEpoch,
    );

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sess157');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed session_snapshot fail-closed zero-write', () async {
    final foreign =
        await Hive.openBox<String>(SessionSnapshotStore.boxName);
    await foreign.put('k', 'v');
    final store = SessionSnapshotStore();
    expect(store.read(), isNull);
    await store.save(snap());
    await store.clear();
    expect(await store.purgeProfile('default'), 0);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object session_snapshot save read round-trip', () async {
    await Hive.openBox<Object>(SessionSnapshotStore.boxName);
    final store = SessionSnapshotStore();
    await store.save(snap());
    final back = store.read();
    expect(back, isNotNull);
    expect(back!.showId, 'show1');
    await store.clear();
    expect(store.read(), isNull);
  });
  test('mistyped dynamic read null; closed fail-closed', () async {
    final box = await Hive.openBox<dynamic>(SessionSnapshotStore.boxName);
    await box.put('current', 'junk');
    final store = SessionSnapshotStore();
    expect(store.read(), isNull);
    await store.save(snap());
    expect(store.read()!.showId, 'show1');
    await box.close();
    expect(store.read(), isNull);
    await store.save(snap());
    await store.clear();
    expect(await store.purgeProfile('default'), 0);
  });
}
