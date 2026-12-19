import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/inbox_download_observer.dart';
import 'package:hutatsu/core/notify/inbox_gate.dart';
import 'package:hutatsu/core/notify/inbox_log.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// UX4 notification inbox: gate, record, cap, purge, observer.
void main() {
  late Directory dir;
  late AnnouncementStore store;
  var ctx = const InboxContext(
    identityLoaded: true,
    isKids: false,
    incognito: false,
    profileId: 'adult-1',
  );
  late InboxLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('inbox-ux4');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    store = AnnouncementStore();
    ctx = const InboxContext(
      identityLoaded: true,
      isKids: false,
      incognito: false,
      profileId: 'adult-1',
    );
    log = InboxLog(store, context: () => ctx);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Announcement row(
    String id,
    String type, {
    String? profileId,
    bool seen = false,
  }) => Announcement(
    id: EntityId(id),
    title: 'T $id',
    body: 'B',
    type: type,
    profileId: profileId,
    seen: seen,
  );

  group('gate', () {
    test('unloaded identity sees and counts nothing', () {
      const unloaded = InboxContext.unloaded;
      final items = [
        row('a', 'info'),
        row('b', 'episode', profileId: 'adult-1'),
        row('c', 'extension'),
      ];
      expect(inboxVisibleItems(items, unloaded), isEmpty);
      expect(inboxUnreadCount(items, unloaded), 0);
    });

    test('kids sees announcements only', () {
      const kids = InboxContext(
        identityLoaded: true,
        isKids: true,
        incognito: false,
        profileId: 'kid-1',
      );
      final items = [
        row('a', 'info'),
        row('b', 'episode'),
        row('c', 'download', profileId: 'kid-1'),
        row('d', 'extension'),
        row('e', 'warning'),
      ];
      expect(inboxVisibleItems(items, kids).map((a) => a.id), ['a', 'e']);
    });

    test('incognito hides personal, keeps device rows', () {
      const incognito = InboxContext(
        identityLoaded: true,
        isKids: false,
        incognito: true,
        profileId: 'adult-1',
      );
      final items = [
        row('a', 'episode', profileId: 'adult-1'),
        row('b', 'download', profileId: 'adult-1'),
        row('c', 'extension'),
        row('d', 'info'),
      ];
      expect(inboxVisibleItems(items, incognito).map((a) => a.id), [
        'c',
        'd',
      ]);
    });

    test('guest-stamped rows show to the adult who signs in', () {
      final items = [row('a', 'episode', profileId: '__device_guest__')];
      expect(inboxVisibleItems(items, ctx), hasLength(1));
      const kids = InboxContext(
        identityLoaded: true,
        isKids: true,
        incognito: false,
        profileId: 'kid-1',
      );
      expect(inboxVisibleItems(items, kids), isEmpty);
    });

    test('another profile rows stay hidden; legacy rows show to adult', () {
      final items = [
        row('a', 'episode', profileId: 'adult-2'),
        row('b', 'episode', profileId: 'adult-1'),
        row('c', 'episode'),
      ];
      expect(inboxVisibleItems(items, ctx).map((a) => a.id), ['b', 'c']);
      expect(inboxUnreadCount(items, ctx), 2);
    });
  });

  group('record', () {
    test('download done/failed record stamped, local-only, deduped', () async {
      await log.recordDownload(
        eventKey: 'e1',
        showTitle: 'Show A',
        itemTitle: 'Episode 3',
        done: true,
      );
      await log.recordDownload(
        eventKey: 'e1',
        showTitle: 'Show A',
        itemTitle: 'Episode 3',
        done: true,
      );
      await log.recordDownload(
        eventKey: 'e2',
        showTitle: 'Show B',
        itemTitle: 'Episode 4',
        done: false,
      );
      final all = store.all();
      expect(all, hasLength(2));
      expect(all.every((a) => a.type == 'download' && a.localOnly), isTrue);
      expect(all.every((a) => a.profileId == 'adult-1'), isTrue);
      expect(parseDownloadBody(all.first.body)?.done, isFalse);
    });

    test('kids, incognito and unloaded record no personal title', () async {
      for (final gated in [
        const InboxContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          profileId: 'kid-1',
        ),
        const InboxContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
          profileId: 'adult-1',
        ),
        InboxContext.unloaded,
      ]) {
        ctx = gated;
        await log.recordDownload(
          eventKey: 'g${gated.profileId}${gated.incognito}',
          showTitle: 'Secret Show',
          itemTitle: 'Episode 1',
          done: true,
        );
      }
      expect(store.all(), isEmpty);
    });

    test('download owned by another profile is not stamped here', () async {
      await log.recordDownload(
        eventKey: 'other',
        showTitle: 'Other Show',
        itemTitle: 'Episode 1',
        done: true,
        ownerProfileId: 'adult-2',
      );
      expect(store.all(), isEmpty);
    });

    test('extension outcome records once per run, not for kids', () async {
      await log.recordExtensionsUpdated(
        eventKey: 'run1',
        updated: 3,
        deferred: 1,
      );
      await log.recordExtensionsUpdated(
        eventKey: 'run1',
        updated: 3,
        deferred: 1,
      );
      expect(store.all(), hasLength(1));
      final a = store.all().single;
      expect(a.type, 'extension');
      expect(a.localOnly, isTrue);
      expect(a.profileId, isNull);
      expect(parseExtensionBody(a.body), (updated: 3, deferred: 1));

      ctx = const InboxContext(
        identityLoaded: true,
        isKids: true,
        incognito: false,
        profileId: 'kid-1',
      );
      await log.recordExtensionsUpdated(eventKey: 'run2', updated: 1);
      expect(store.all(), hasLength(1));
    });

    test('titles are sanitized of control and bidi characters', () async {
      await log.recordDownload(
        eventKey: 'san',
        showTitle: 'A\u202eB\nC\u0007  D',
        itemTitle: 'Ep\u200b 1',
        done: true,
      );
      final a = store.all().single;
      expect(a.title, 'A B C D');
      expect(parseDownloadBody(a.body)?.itemTitle, 'Ep 1');
    });

    test('episode alerts stamp profile and obey the gate', () async {
      final alerts = EpisodeAlertLog(store, context: () => ctx);
      await alerts.record(
        sourceId: SourceId('src'),
        url: WebUrl('https://s.test/show'),
        title: 'Show A',
        number: 5,
        mode: ContentMode.anime,
      );
      expect(store.all().single.profileId, 'adult-1');

      ctx = const InboxContext(
        identityLoaded: true,
        isKids: false,
        incognito: true,
        profileId: 'adult-1',
      );
      await alerts.record(
        sourceId: SourceId('src'),
        url: WebUrl('https://s.test/show'),
        title: 'Show A',
        number: 6,
        mode: ContentMode.anime,
      );
      expect(store.all(), hasLength(1));
    });
  });

  group('store', () {
    test('feed cannot claim download/extension types', () {
      final a = Announcement.fromJson({
        'id': 'x',
        'title': 'Hi',
        'type': 'download',
      });
      expect(a?.type, 'info');
    });

    test('profileId and localOnly survive a backup round-trip', () async {
      await log.recordDownload(
        eventKey: 'rt',
        showTitle: 'Show A',
        itemTitle: 'Episode 1',
        done: true,
      );
      final raw = store.rows().single;
      final clean = AnnouncementStore.cleanRow(raw);
      expect(clean['profileId'], 'adult-1');
      expect(clean['localOnly'], isTrue);
      expect(clean['type'], 'download');
    });

    test('markSeenIds marks exactly the given rows', () async {
      await store.saveNew(row('a', 'info'), 1);
      await store.saveNew(row('b', 'info'), 2);
      await store.markSeenIds([EntityId('a')]);
      final byId = {for (final a in store.all()) a.id: a.seen};
      expect(byId, {'a': true, 'b': false});
    });

    test('purgeProfile drops only that profile rows, tombstoned', () async {
      await store.saveNew(row('a', 'episode', profileId: 'adult-1'), 1);
      await store.saveNew(row('b', 'episode', profileId: 'adult-2'), 2);
      await store.saveNew(row('c', 'info'), 3);
      await store.purgeProfile('adult-1');
      expect(store.all().map((a) => a.id), containsAll(['b', 'c']));
      expect(store.all(), hasLength(2));
      expect(store.isDeleted(EntityId('a')), isTrue);
    });

    test('store is capped, oldest seen pruned first', () async {
      for (var i = 0; i < AnnouncementCaps.maxStoredItems + 5; i++) {
        await store.saveNew(row('r$i', 'info'), i);
      }
      expect(store.all(), hasLength(AnnouncementCaps.maxStoredItems));
      // Oldest unseen were pruned (nothing was seen).
      expect(store.all().map((a) => a.id), isNot(contains('r0')));
      expect(store.isDeleted(EntityId('r0')), isTrue);
    });
  });

  group('observer', () {
    DownloadRecord video(DownloadStatus status) => DownloadRecord(
      id: EntityId('v1'),
      sourceId: SourceId('src'),
      showId: ShowId('show'),
      showTitle: 'Show A',
      showUrl: ShowUrl('https://s.test/show'),
      episodeId: EpisodeId('ep1'),
      episodeUrl: EpisodeUrl('https://s.test/ep1'),
      episodeTitle: 'Episode 1',
      category: 'sub',
      quality: '720p',
      status: status,
      createdAt: 1,
    );

    test('baseline does not flood; transitions record once', () async {
      final changes = ChangeNotifier();
      var records = [video(DownloadStatus.done)];
      final observer = InboxDownloadObserver(
        log: log,
        videoChanges: changes,
        videoRecords: () => records,
        chapterChanges: ChangeNotifier(),
        chapterRecords: () => const [],
      )..start();
      changes.notifyListeners();
      await Future<void>.delayed(Duration.zero);
      expect(store.all(), isEmpty, reason: 'already done at boot');

      records = [video(DownloadStatus.downloading)];
      changes.notifyListeners();
      records = [video(DownloadStatus.failed)];
      changes.notifyListeners();
      changes.notifyListeners();
      await Future<void>.delayed(Duration.zero);
      expect(store.all(), hasLength(1));
      expect(parseDownloadBody(store.all().single.body)?.done, isFalse);

      // Retry that succeeds is a second row.
      records = [video(DownloadStatus.downloading)];
      changes.notifyListeners();
      records = [video(DownloadStatus.done)];
      changes.notifyListeners();
      await Future<void>.delayed(Duration.zero);
      expect(store.all(), hasLength(2));
      observer.dispose();
    });

    test('chapter transitions record', () async {
      final changes = ChangeNotifier();
      ChapterDownload chapter(ChapterDownloadStatus status) => ChapterDownload(
        id: EntityId('c1'),
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Manga A',
        chapterId: ChapterId('ch1'),
        chapterUrl: ChapterUrl('https://s.test/ch1'),
        chapterTitle: 'Chapter 1',
        mode: ContentMode.manga,
        status: status,
      );
      var records = [chapter(ChapterDownloadStatus.downloading)];
      final observer = InboxDownloadObserver(
        log: log,
        videoChanges: ChangeNotifier(),
        videoRecords: () => const [],
        chapterChanges: changes,
        chapterRecords: () => records,
      )..start();
      records = [chapter(ChapterDownloadStatus.done)];
      changes.notifyListeners();
      await Future<void>.delayed(Duration.zero);
      expect(store.all(), hasLength(1));
      expect(store.all().single.title, 'Manga A');
      observer.dispose();
    });
  });
}
