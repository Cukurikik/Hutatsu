// Siklus128: box session_snapshot terbuka tipe lain jalur lain
// tidak boleh abort save/read/clear/purge; tipe asing
// fail-closed utuh, Box<dynamic> junk dilewati.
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
    Episode(
      id: const EntityId('ep1'),
      title: 'Episode 1',
      number: 1,
      url: const WebUrl('https://example.invalid/ep1'),
    ),
    Episode(
      id: const EntityId('ep2'),
      title: 'Episode 2',
      number: 2,
      url: const WebUrl('https://example.invalid/ep2'),
    ),
  ],
  index: 0,
  positionMs: 1000,
  durationMs: 100000,
  updatedMs: 1000000,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('siklus128 session box String fail-closed utuh', () async {
    final dir = await Directory.systemTemp.createTemp('ss128s');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
    final foreign = await Hive.openBox<String>(SessionSnapshotStore.boxName);
    await foreign.put('asing', 'tetap');
    final store = SessionSnapshotStore();
    expect(store.read(nowMs: 1000060), isNull);
    await store.save(snap());
    await store.clear();
    await store.clearIfMatches(
      kind: SessionKind.player,
      sourceId: const SourceId('src1'),
      showId: 'show1',
    );
    expect(await store.purgeProfile('default'), 0);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('siklus128 session box dynamic junk dilewati', () async {
    final dir = await Directory.systemTemp.createTemp('ss128d');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
    final dyn = await Hive.openBox<dynamic>(SessionSnapshotStore.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = SessionSnapshotStore();
    await store.save(snap());
    final read = store.read(nowMs: 1000060);
    expect(read, isNotNull);
    expect(read!.showId, 'show1');
    expect(dyn.get('junk'), 'bukan-map');
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
