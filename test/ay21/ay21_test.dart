import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/notify/inbox_gate.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_catalog_identity.dart';
import 'package:hutatsu/features/watch_together/sync_math.dart';
import 'package:hutatsu/features/watch_together/watch_chat_moderation.dart';
import 'package:hutatsu/features/watch_together/watch_send_ack.dart';

class _Kv implements ProfileKeyValueStore {
  final Map<String, String> data = {};
  int writes = 0;
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async {
    writes++;
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async => data.remove(key);
}

Announcement _a(String id, {String? profileId}) => Announcement(
      id: EntityId(id),
      title: 'T$id',
      body: 'B',
      profileId: profileId,
    );

void main() {
  group('AY21 announcement seen per profile', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay21');
      Hive.init(dir.path);
      await AnnouncementStore.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('profile A reading does not mark seen for profile B', () async {
      final store = AnnouncementStore();
      await store.saveNew(_a('feed1'), 1);
      await store.markSeen(const EntityId('feed1'), profileId: 'profA');
      expect(store.isUnseen(const EntityId('feed1'), profileId: 'profA'),
          isFalse);
      expect(store.isUnseen(const EntityId('feed1'), profileId: 'profB'),
          isTrue);
      expect(store.unseenCount(profileId: 'profA'), 0);
      expect(store.unseenCount(profileId: 'profB'), 1);
      final row = store.all().single;
      expect(row.seenFor('profA'), isTrue);
      expect(row.seenFor('profB'), isFalse);
    });

    test('unseen count for a profile excludes other profiles rows',
        () async {
      final store = AnnouncementStore();
      await store.saveNew(_a('feed1'), 1);
      await store.saveNew(_a('ep1', profileId: 'profB'), 2);
      expect(store.unseenCount(profileId: 'profA'), 1);
      expect(store.unseenCount(profileId: 'profB'), 2);
      expect(store.unseenSummary(profileId: 'profA').unseenTotal, 1);
    });

    test('legacy global seen stays seen for everyone; system mark too',
        () async {
      final store = AnnouncementStore();
      await store.saveNew(_a('old'), 1);
      await store.markSeen(const EntityId('old')); // system suppression
      expect(store.isUnseen(const EntityId('old'), profileId: 'profB'),
          isFalse);
    });

    test('inbox unread count is per profile', () {
      final items = [
        const Announcement(
          id: EntityId('f'),
          title: 't',
          body: 'b',
          seenByProfiles: {'profA'},
        ),
      ];
      const ctxA = InboxContext(
          identityLoaded: true, isKids: false, incognito: false,
          profileId: 'profA');
      const ctxB = InboxContext(
          identityLoaded: true, isKids: false, incognito: false,
          profileId: 'profB');
      expect(inboxUnreadCount(items, ctxA), 0);
      expect(inboxUnreadCount(items, ctxB), 1);
    });

    test('sheet marks only the shown announcement seen', () {
      final fresh = [_a('1'), _a('2'), _a('3')];
      expect(announcementsSeenAfterSheet(fresh, const EntityId('1')),
          [const EntityId('1')]);
      expect(announcementsSeenAfterSheet(fresh, null), isEmpty);
    });

    test('seenBy survives backup cleanRow junk-safely', () {
      final clean = AnnouncementStore.cleanRow({
        'id': 'x',
        'title': 't',
        'seenBy': ['profA', 42, '', 'profA'],
      });
      expect(clean['seenBy'], ['profA']);
    });
  });

  group('AY21 party', () {
    test('secure room code: alphabet, length, not timestamp-seeded', () {
      final codes = {for (var i = 0; i < 200; i++) generateSecureRoomCode()};
      expect(codes.length, greaterThan(190));
      for (final c in codes) {
        expect(c, matches(RegExp(r'^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$')));
      }
      // Injectable rng proves the secure path is the one used.
      expect(generateSecureRoomCode(Random(7)), generateRoomCode(7));
    });

    test('moderation mute filters sender, persists per profile', () async {
      final kv = _Kv();
      final mod = WatchChatModeration(
          store: kv, ownerKey: 'owner1', profileId: 'profA');
      await mod.mute('user-x');
      expect(mod.accepts('user-x'), isFalse);
      expect(mod.accepts('user-y'), isTrue);
      final reloaded = WatchChatModeration(
          store: kv, ownerKey: 'owner1', profileId: 'profA');
      await reloaded.load();
      expect(reloaded.isMuted('user-x'), isTrue);
      final other = WatchChatModeration(
          store: kv, ownerKey: 'owner1', profileId: 'profB');
      await other.load();
      expect(other.isMuted('user-x'), isFalse);
      await mod.unmute('user-x');
      expect(mod.accepts('user-x'), isTrue);
    });

    test('moderation incognito never writes; junk restore safe', () async {
      final kv = _Kv();
      final mod = WatchChatModeration(
          store: kv, ownerKey: 'o', profileId: 'p', incognito: true);
      await mod.mute('user-x');
      expect(kv.writes, 0);
      expect(mod.isMuted('user-x'), isTrue); // session-only still filters
      kv.data[profileScopedKey(
          namespace: 'watch-mute', ownerKey: 'o2', profileId: 'p')] =
          'not json';
      final junk = WatchChatModeration(
          store: kv, ownerKey: 'o2', profileId: 'p');
      await junk.load();
      expect(junk.mutedIds, isEmpty);
    });

    test('send ack mapping is honest', () {
      expect(watchSendAckFromName('ok'), WatchSendAck.acked);
      expect(watchSendAckFromName('timedOut'), WatchSendAck.timedOut);
      expect(watchSendAckFromName('error'), WatchSendAck.rejected);
      expect(watchSendAckFromName(null), WatchSendAck.rejected);
      expect(WatchSendAck.acked.delivered, isTrue);
      expect(WatchSendAck.timedOut.delivered, isFalse);
    });
  });

  group('AY21 catalog identity', () {
    test('score value sourced and range-honest', () {
      expect(detailScoreValue(score: 85, source: 'AniList'),
          '8.5 / 10 · AniList');
      expect(detailScoreValue(score: 85), '8.5 / 10');
      expect(detailScoreValue(score: 0, source: 'AniList'), isNull);
      expect(detailScoreValue(score: 150), isNull);
      expect(detailScoreValue(score: null), isNull);
      expect(detailScoreValue(score: 100, source: '  '), '10.0 / 10');
    });

    test('studio labels cleaned and deduped', () {
      expect(cleanCatalogLabels([' MAPPA ', '', 'mappa', 'Wit', ' wit ']),
          ['MAPPA', 'Wit']);
    });

    test('synonyms drop duplicates of title and native title', () {
      expect(
        detailSynonymsCleaned(
          title: 'Frieren',
          nativeTitle: 'Sousou no Frieren',
          synonyms: ['frieren', 'Sousou no Frieren', 'Frieren: Beyond', ''],
        ),
        ['Frieren: Beyond'],
      );
    });

    test('MediaDetail carries score provenance runtime-only', () {
      const d = MediaDetail(
        id: EntityId('1'),
        title: 'T',
        url: WebUrl('https://example.com'),
        type: ProviderType.anime,
        sourceId: SourceId('s'),
        score: 85,
        scoreSource: 'AniList',
      );
      expect(d.scoreSource, 'AniList');
      expect(d.copyWith(score: 90).scoreSource, 'AniList');
      expect(d.toJson().containsKey('scoreSource'), isFalse);
    });
  });
}
