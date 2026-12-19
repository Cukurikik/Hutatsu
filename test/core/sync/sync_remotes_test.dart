import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_cloud.dart';
import 'package:hutatsu/core/collections/keyset_cursor.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'fake_sync_server.dart';

/// The 8 R61-degraded remotes over the C5 engine, against an
/// in-memory imitation of the Worker+RPC contract.
void main() {
  late FakeSyncServer server;
  late SyncEngine engine;
  var idCounter = 0;

  setUp(() {
    server = FakeSyncServer();
    idCounter = 0;
    engine = SyncEngine(
      transport: server,
      store: MemorySyncStateStore(),
      gate: () => const SyncGateState(
        userId: 'user-1',
        hasAccessToken: true,
        identityLoaded: true,
        isKids: false,
        incognito: false,
        isGuest: false,
      ),
      mutationIdGenerator: () => 'mut-${++idCounter}',
      sleeper: (_) async {},
    );
  });

  test('my-list: upsert/list/changes/tombstone/currentVersion', () async {
    final remote = MyListRemote(engine: engine);
    await remote.upsert({
      'user_key': 'user-1',
      'source_id': 'src',
      'item_id': 'one',
      'title': 'One',
    });
    await remote.upsert({
      'user_key': 'user-1',
      'profile_id': 'p1',
      'source_id': 'src',
      'item_id': 'two',
      'title': 'Two',
    });
    final rows = await remote.listFor('user-1');
    expect(rows.map((r) => r['title']), ['One']);
    final profileRows = await remote.listFor(
      'user-1',
      profileId: ProfileId('p1'),
    );
    expect(profileRows.map((r) => r['title']), ['Two']);
    expect(await remote.currentVersion('user-1'), 1);

    await remote.deleteRow('user-1', SourceId('src'), ItemId('one'));
    expect(await remote.listFor('user-1'), isEmpty);
    expect(await remote.deletedKeysFor('user-1'), {'ml1:3:src:3:one'});
    final version = await remote.currentVersion('user-1');
    final changes = await remote.changesFor(
      'user-1',
      afterVersion: 0,
      throughVersion: version,
    );
    // Latest state per item in the window: the tombstone.
    expect(changes.single['deleted'], isTrue);
    expect(changes.single['source_id'], 'src');
    expect(changes.single['item_id'], 'one');
  });

  test('watch history: page order, cursor, getFor, deleteAll', () async {
    final remote = HistoryRemote(engine: engine);
    Map<String, dynamic> row(String show, int updated) => {
      'user_key': 'user-1',
      'source_id': 'src',
      'show_id': show,
      'updated_at': updated,
    };
    await remote.upsert(row('b', 100));
    await remote.upsert(row('a', 100));
    await remote.upsert(row('c', 50));
    final page = await remote.pageFor('user-1');
    expect(page.map((r) => r['show_id']), ['a', 'b', 'c']);
    final after = await remote.pageFor(
      'user-1',
      after: const HistoryCursor(updated: 100, sourceId: 'src', showId: 'a'),
    );
    expect(after.map((r) => r['show_id']), ['b', 'c']);
    expect(
      (await remote.getFor(
        'user-1',
        sourceId: SourceId('src'),
        showId: ShowId('b'),
      ))?['updated_at'],
      100,
    );
    await remote.deleteAllFor('user-1');
    expect(await remote.listFor('user-1'), isEmpty);
    expect(
      server.items.values.where((i) => i.deleted).length,
      3,
      reason: 'clear history tombstones every row',
    );
  });

  test('reading history: manga/novel pages stay separate', () async {
    final remote = ReadingHistoryRemote(engine: engine);
    Map<String, dynamic> row(String show, String? type, int updated) => {
      'user_key': 'user-1',
      'source_id': 'src',
      'show_id': show,
      'type': type,
      'updated_ms': updated,
    };
    await remote.upsert(row('m1', 'manga', 10));
    await remote.upsert(row('n1', 'novel', 20));
    await remote.upsert(row('legacy', null, 30));
    final manga = await remote.pageFor('user-1', type: ProviderType.manga);
    expect(manga.map((r) => r['show_id']), ['m1']);
    final novel = await remote.pageFor('user-1', type: ProviderType.novel);
    expect(novel.map((r) => r['show_id']), ['legacy', 'n1']);
    await remote.deleteAllForType('user-1', 'manga');
    expect(
      (await remote.pageFor('user-1', type: ProviderType.novel)).length,
      2,
    );
  });

  test('categories: kinds and assignments round-trip', () async {
    final remote = CategoryRemote(engine: engine);
    await remote.upsertCategory({
      'id': 'cat-1',
      'user_key': 'user-1',
      'name': 'Favorites',
      'position': 0,
    });
    await remote.addAssignment({
      'user_key': 'user-1',
      'source_id': 'src',
      'item_id': 'one',
      'category_id': 'cat-1',
    });
    expect((await remote.categoriesFor('user-1')).single['name'], 'Favorites');
    expect(
      (await remote.assignmentsFor('user-1')).single['category_id'],
      'cat-1',
    );
    await remote.removeAssignment(
      'user-1',
      SourceId('src'),
      ItemId('one'),
      CategoryId('cat-1'),
    );
    expect(await remote.assignmentsFor('user-1'), isEmpty);
    await remote.deleteCategory('user-1', EntityId('cat-1'));
    expect(await remote.categoriesFor('user-1'), isEmpty);
  });

  test('series groups round-trip and delete', () async {
    final remote = SeriesGroupRemote(engine: engine);
    await remote.upsertGroup({
      'id': 'g1',
      'user_key': 'user-1',
      'title': 'Fate',
      'position': 0,
      'member_keys': ['a', 'b'],
      'cover_mode': 'auto',
      'cover_member_key': null,
    });
    expect((await remote.groupsFor('user-1')).single['title'], 'Fate');
    await remote.deleteGroup('user-1', EntityId('g1'));
    expect(await remote.groupsFor('user-1'), isEmpty);
  });

  test('viewer profiles: tombstone rows and lease-marked writes', () async {
    final remote = ViewerProfileRemote(engine: engine);
    const profile = ViewerProfile(
      id: EntityId('p1'),
      name: 'Kid',
      isKids: true,
    );
    await remote.upsert(UserId('user-1'), profile);
    final rows = await remote.listFor(UserId('user-1'));
    expect(rows.single['name'], 'Kid');
    expect(rows.single['is_kids'], isFalse); // flag kids lama diabaikan
    await remote.delete(UserId('user-1'), ProfileId('p1'));
    final after = await remote.listFor(UserId('user-1'));
    expect(after.single, {'profile_id': 'p1', 'deleted': true});
  });

  test('notify: subscriptions and notifications round-trip', () async {
    final remote = CloudNotifyRemote(engine: engine);
    await remote.upsertSubscriptions([
      {
        'user_key': 'user-1',
        'profile_id': '',
        'id': 'sub-1',
        'source_id': 'src',
        'url': 'https://example.test/show',
        'title': 'Show',
        'deleted_at': null,
      },
    ]);
    await remote.upsertNotifications([
      {
        'user_key': 'user-1',
        'id': 'note-1',
        'ref_id': 'ref-1',
        'title': 'New episode',
        'deleted_at': null,
      },
    ]);
    expect((await remote.subscriptions('user-1')).single['id'], 'sub-1');
    expect((await remote.notifications('user-1')).single['id'], 'note-1');
  });

  test('backup: small payload syncs, oversized is explicit', () async {
    final cloud = BackupCloud(remote: BackupRemote(engine: engine));
    await cloud.upload(UserId('user-1'), {'settings': 'small'});
    expect(await cloud.download(UserId('user-1')), {'settings': 'small'});
    expect(await cloud.lastBackupAt(UserId('user-1')), isNotNull);

    await expectLater(
      cloud.upload(UserId('user-1'), {'blob': 'x' * 40000}),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'payload_too_large',
        ),
      ),
    );
    // The previous backup is untouched by the rejected upload.
    expect(await cloud.download(UserId('user-1')), {'settings': 'small'});
  });

  test('backup conflict throws instead of claiming success', () async {
    final cloud = BackupCloud(remote: BackupRemote(engine: engine));
    await cloud.upload(UserId('user-1'), {'v': 1});
    server.otherDeviceUpsert('backups', 'backup', {
      'user_key': 'user-1',
      'payload': '{"v":2}',
      'updated_at': '2026-12-18T00:00:00Z',
    });
    await expectLater(
      cloud.upload(UserId('user-1'), {'v': 3}),
      throwsA(isA<SyncException>()),
    );
    expect((await engine.conflicts()).single.collection, 'backups');
  });

  test('remote without a configured engine fails closed', () async {
    SyncEngine.shared = null;
    final remote = MyListRemote();
    await expectLater(
      remote.upsert({'source_id': 's', 'item_id': 'i'}),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'sync_unavailable',
        ),
      ),
    );
  });
}
