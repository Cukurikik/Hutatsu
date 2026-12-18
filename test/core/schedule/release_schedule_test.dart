import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/schedule/release_schedule.dart';
import 'package:hutatsu/core/schedule/release_subscription_store.dart';

void main() {
  group('strict parsing', () {
    test('epoch seconds: int in range only, kept UTC', () {
      final at = ReleaseSchedule.parseEpochSeconds(1798761600);
      expect(at, DateTime.utc(2027, 1, 1));
      expect(at!.isUtc, isTrue);
      expect(ReleaseSchedule.parseEpochSeconds('1798761600'), isNull);
      expect(ReleaseSchedule.parseEpochSeconds(1798761600.0), isNull);
      expect(ReleaseSchedule.parseEpochSeconds(0), isNull);
      expect(ReleaseSchedule.parseEpochSeconds(-5), isNull);
      expect(ReleaseSchedule.parseEpochSeconds(null), isNull);
    });

    test('ISO: explicit zone required, naive and date-only are unknown', () {
      expect(
        ReleaseSchedule.parseIsoStrict('2027-01-01T09:00:00+09:00'),
        DateTime.utc(2027, 1, 1),
      );
      expect(
        ReleaseSchedule.parseIsoStrict('2027-01-01T00:00Z'),
        DateTime.utc(2027, 1, 1),
      );
      // TMDB air_date shape: a calendar day, not an instant.
      expect(ReleaseSchedule.parseIsoStrict('2027-01-01'), isNull);
      expect(ReleaseSchedule.parseIsoStrict('2027-01-01T09:00:00'), isNull);
      expect(ReleaseSchedule.parseIsoStrict('01/02/2027 09:00'), isNull);
    });

    test('ISO: invalid components never normalise into a real date', () {
      expect(ReleaseSchedule.parseIsoStrict('2027-02-30T00:00Z'), isNull);
      expect(ReleaseSchedule.parseIsoStrict('2027-01-01T24:00Z'), isNull);
      expect(ReleaseSchedule.parseIsoStrict('2027-13-01T00:00Z'), isNull);
      expect(
        ReleaseSchedule.parseIsoStrict('2027-01-01T00:00+15:00'),
        isNull,
      );
      expect(
        ReleaseSchedule.parseIsoStrict('2028-02-29T12:00Z'),
        DateTime.utc(2028, 2, 29, 12),
      );
    });
  });

  group('known vs unknown', () {
    final at = DateTime.utc(2027, 1, 8, 15);
    test('provenance is mandatory: dateless or sourceless is unknown', () {
      expect(
        ReleaseSchedule.fromFields(episode: 5, airsAt: at, source: null)
            .isKnown,
        isFalse,
      );
      expect(
        ReleaseSchedule.fromFields(episode: 5, airsAt: null, source: 'MAL')
            .isKnown,
        isFalse,
      );
      expect(
        ReleaseSchedule.fromFields(episode: 0, airsAt: at, source: 'AniList')
            .isKnown,
        isFalse,
      );
      final known = ReleaseSchedule.fromFields(
        episode: 5,
        airsAt: at.toLocal(),
        source: ' AniList ',
        fetchedAt: DateTime.utc(2027, 1, 1),
      );
      expect(known.isKnown, isTrue);
      expect(known.airsAtUtc, at);
      expect(known.source, 'AniList');
    });

    test('countdown is absolute across a DST boundary and never negative',
        () {
      // US spring-forward 2027-03-14: wall clocks jump, instants do not.
      final schedule = ReleaseSchedule.fromFields(
        episode: 9,
        airsAt: DateTime.utc(2027, 3, 15, 1),
        source: 'AniList',
        fetchedAt: DateTime.utc(2027, 3, 13),
      );
      final now = DateTime.utc(2027, 3, 13, 1);
      expect(schedule.remainingAt(now), const Duration(days: 2));
      expect(schedule.countdownPartsAt(now), (days: 2, hours: 0, minutes: 0));
      final past = DateTime.utc(2027, 3, 16);
      expect(schedule.stateAt(past), ReleaseScheduleState.released);
      expect(schedule.remainingAt(past), Duration.zero);
      expect(
        schedule.countdownPartsAt(DateTime.utc(2027, 3, 15, 0, 59, 30)),
        (days: 0, hours: 0, minutes: 1),
      );
    });

    test('stale and freshness-unknown are distinct, honest states', () {
      final fresh = ReleaseSchedule.fromFields(
        episode: 5,
        airsAt: at,
        source: 'AniList',
        fetchedAt: DateTime.utc(2027, 1, 7, 16),
      );
      expect(fresh.isStaleAt(DateTime.utc(2027, 1, 8, 15)), isFalse);
      expect(fresh.freshnessUnknown, isFalse);
      final old = ReleaseSchedule.fromFields(
        episode: 5,
        airsAt: at,
        source: 'AniList',
        fetchedAt: DateTime.utc(2027, 1, 5),
      );
      expect(old.isStaleAt(DateTime.utc(2027, 1, 8)), isTrue);
      final noStamp = ReleaseSchedule.fromFields(
        episode: 5,
        airsAt: at,
        source: 'AniList',
      );
      expect(noStamp.freshnessUnknown, isTrue);
      expect(noStamp.isStaleAt(DateTime.utc(2027, 1, 8)), isFalse);
    });
  });

  group('gate', () {
    ReleaseGate gate({
      bool signedIn = true,
      bool profileLoaded = true,
      bool isKids = false,
      bool incognito = false,
      bool isAdult = false,
      bool adultMetadataEnabled = false,
    }) => ReleaseGate(
      signedIn: signedIn,
      profileLoaded: profileLoaded,
      isKids: isKids,
      incognito: incognito,
      isAdult: isAdult,
      adultMetadataEnabled: adultMetadataEnabled,
    );

    test('non-adult: visible to guest, subscribable only signed-in adult '
        'profile with incognito off', () {
      expect(gate(signedIn: false).canShow, isTrue);
      expect(gate(signedIn: false).canSubscribe, isFalse);
      expect(gate(isKids: true).canSubscribe, isFalse);
      expect(gate(incognito: true).canSubscribe, isFalse);
      expect(gate(profileLoaded: false).canSubscribe, isFalse);
      expect(gate().canSubscribe, isTrue);
    });

    test('adult: hidden unless every adult condition holds', () {
      expect(gate(isAdult: true).canShow, isFalse);
      expect(
        gate(isAdult: true, adultMetadataEnabled: true).canShow,
        isTrue,
      );
      expect(
        gate(isAdult: true, adultMetadataEnabled: true, isKids: true)
            .canShow,
        isFalse,
      );
      expect(
        gate(isAdult: true, adultMetadataEnabled: true, incognito: true)
            .canShow,
        isFalse,
      );
      expect(
        gate(isAdult: true, adultMetadataEnabled: true, signedIn: false)
            .canShow,
        isFalse,
      );
      expect(
        gate(isAdult: true, adultMetadataEnabled: true).canSubscribe,
        isTrue,
      );
    });

    test('adult titles are never named in a notification', () {
      expect(
        releaseNotificationTitle(
          title: 'Sensitive Title',
          isAdult: true,
          generic: 'Generic',
        ),
        'Generic',
      );
      expect(
        releaseNotificationTitle(
          title: 'Family Show',
          isAdult: false,
          generic: 'Generic',
        ),
        'Family Show',
      );
    });

    test('notification id is stable per identity and distinct across '
        'profiles', () {
      expect(
        releaseNotificationId('a|p1|src|url'),
        releaseNotificationId('a|p1|src|url'),
      );
      expect(
        releaseNotificationId('a|p1|src|url'),
        isNot(releaseNotificationId('a|p2|src|url')),
      );
      expect(releaseNotificationId('a|p1|src|url'), greaterThan(0));
    });
  });

  group('store', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('release_subs');
      Hive.init(dir.path);
      await ReleaseSubscriptionStore.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    ReleaseSubscription row(String owner, String profile) =>
        ReleaseSubscription(
          owner: owner,
          profileId: profile,
          sourceId: 'zm',
          url: 'zm://anime/1',
          episode: 5,
          airsAtUtc: DateTime.utc(2027, 1, 8, 15),
          source: 'AniList',
          isAdult: false,
          createdAtMs: 1,
        );

    test('isolated per account and per profile, removable', () async {
      final store = ReleaseSubscriptionStore();
      await store.put(row('acct-a', 'p1'));
      expect(store.contains('acct-a', 'p1', 'zm', 'zm://anime/1'), isTrue);
      expect(store.contains('acct-a', 'p2', 'zm', 'zm://anime/1'), isFalse);
      expect(store.contains('acct-b', 'p1', 'zm', 'zm://anime/1'), isFalse);
      expect(store.allFor('acct-a', 'p1'), hasLength(1));
      expect(store.allFor('acct-b', 'p1'), isEmpty);
      await store.remove('acct-a', 'p1', 'zm', 'zm://anime/1');
      expect(store.contains('acct-a', 'p1', 'zm', 'zm://anime/1'), isFalse);
    });

    test('stored row carries no title; malformed rows are dropped, '
        'untrusted adult flag redacts', () async {
      final store = ReleaseSubscriptionStore();
      await store.put(row('acct-a', 'p1'));
      final raw = Hive.box(ReleaseSubscriptionStore.boxName).values.first;
      expect((raw as Map).containsKey('title'), isFalse);
      expect(ReleaseSubscription.fromMap({'owner': 'x'}), isNull);
      final untrusted = Map<String, dynamic>.from(row('a', 'p').toMap())
        ..remove('isAdult');
      expect(ReleaseSubscription.fromMap(untrusted)!.isAdult, isTrue);
    });
  });
}
