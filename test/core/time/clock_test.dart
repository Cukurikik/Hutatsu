import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/provider/cf_clearance_store.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/tracker/airing_countdown.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Round 36: one injectable [Clock] replaces direct [DateTime.now]
/// reads in the migrated core cluster and the five ad-hoc
/// `DateTime Function()?` seams that preceded it. These tests pin the
/// two halves of "no behaviour change": the system clock is the real
/// wall clock, and a [FakeClock] drives the migrated expiry logic at
/// exact boundaries without waiting.
void main() {
  group('SystemClock', () {
    test('reads the real local wall clock', () {
      const clock = SystemClock();
      final before = DateTime.now();
      final read = clock.now();
      final after = DateTime.now();
      expect(read.isUtc, isFalse);
      expect(read.isBefore(before), isFalse);
      expect(read.isAfter(after), isFalse);
    });
  });

  group('FakeClock', () {
    test('is frozen until advanced or set', () {
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      expect(clock.now(), DateTime(2026, 1, 1, 12));
      expect(clock.now(), DateTime(2026, 1, 1, 12));
      clock.advance(const Duration(minutes: 90));
      expect(clock.now(), DateTime(2026, 1, 1, 13, 30));
      clock.advance(const Duration(days: -1));
      expect(clock.now(), DateTime(2025, 12, 31, 13, 30));
      clock.set(DateTime(2027, 6, 15));
      expect(clock.now(), DateTime(2027, 6, 15));
    });

    test('keeps the zone it was constructed with', () {
      final utc = FakeClock(DateTime.utc(2026, 7, 2));
      expect(utc.now().isUtc, isTrue);
      utc.advance(const Duration(hours: 1));
      expect(utc.now(), DateTime.utc(2026, 7, 2, 1));
      expect(FakeClock(DateTime(2026)).now().isUtc, isFalse);
    });
  });

  group('migrated expiry logic under a FakeClock', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('clock_r36');
      Hive.init(tmp.path);
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('a dead source becomes retryable exactly at the recheck window',
        () async {
      await SourceHealthStore.init();
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final store = SourceHealthStore(clock: clock);
      await store.record(EntityId('src:1'), SourceOutcome.error);
      expect(store.isSkippable(EntityId('src:1')), isTrue);
      expect(store.statusOf(EntityId('src:1')), SourceHealth.dead);

      clock.advance(
          SourceHealthStore.recheckWindow - const Duration(seconds: 1));
      expect(store.isSkippable(EntityId('src:1')), isTrue);

      clock.advance(const Duration(seconds: 1));
      expect(store.isSkippable(EntityId('src:1')), isFalse);
      expect(store.statusOf(EntityId('src:1')), SourceHealth.ok);
    });

    test('AniList token validity flips at its expiry instant', () async {
      await AniListStore.init();
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final store = AniListStore(clock: clock);
      final expiry = clock.now().add(const Duration(hours: 1));
      await store.saveSession(
        token: 'token',
        expiresAt: expiry.millisecondsSinceEpoch,
      );
      expect(store.hasValidToken, isTrue);
      clock.advance(const Duration(minutes: 59));
      expect(store.hasValidToken, isTrue);
      clock.advance(const Duration(minutes: 1));
      expect(store.hasValidToken, isFalse);
    });

    test('a saved CF clearance is pruned once past maxAge', () async {
      await CfClearanceStore.init();
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final store = CfClearanceStore(clock: clock);
      store.remember(HostName('example.com'), 'cookie', 'ua');
      expect(store.restore().keys, contains('example.com'));

      clock.advance(CfClearanceStore.maxAge);
      expect(store.restore().keys, contains('example.com'));

      clock.advance(const Duration(milliseconds: 1));
      expect(store.restore(), isEmpty);
    });
  });

  group('airsIn under a FakeClock', () {
    test('counts down to the airing instant, then reads now', () {
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final at = DateTime(2026, 1, 3, 15, 30);
      expect(airsIn(at, clock: clock), '2d 3h');
      expect(airsIn(at, long: true, clock: clock), '2 days 3 hours');
      clock.set(at);
      expect(airsIn(at, clock: clock), '0m');
      clock.advance(const Duration(minutes: 1));
      expect(airsIn(at, clock: clock), 'now');
    });
  });

  group('sweep', () {
    // The migrated cluster must not read the wall clock directly, and
    // the five unified seams must not re-grow a function seam. The one
    // sanctioned DateTime.now() in the cluster is SystemClock itself.
    const migrated = [
      'lib/core/anilist/anilist_network_policy.dart',
      'lib/core/anilist/anilist_store.dart',
      'lib/core/announce/announcement.dart',
      'lib/core/backup/backup_service.dart',
      'lib/core/notify/episode_alert_log.dart',
      'lib/core/notify/notify_sync.dart',
      'lib/core/subscriptions/subscription_store.dart',
      'lib/core/playback/source_health_store.dart',
      'lib/core/profiles/offline_profile_pin.dart',
      'lib/core/provider/cf_clearance_store.dart',
      'lib/core/schedule/coming_soon_service.dart',
      'lib/core/stremio/stremio_home_cache.dart',
      'lib/core/stremio/stremio_manager.dart',
      'lib/core/stremio/stremio_provider.dart',
      'lib/core/stremio/stremio_sync.dart',
      'lib/core/tracker/airing_countdown.dart',
    ];

    test('migrated files contain no direct DateTime.now()', () {
      for (final path in migrated) {
        final source = File(path).readAsStringSync();
        expect(source.contains('DateTime.now()'), isFalse, reason: path);
        expect(source.contains('DateTime Function'), isFalse, reason: path);
        expect(source.contains('time/clock.dart'), isTrue, reason: path);
      }
    });

    test('SystemClock is the only DateTime.now() in core/time', () {
      final source = File('lib/core/time/clock.dart').readAsStringSync();
      expect('DateTime.now()'.allMatches(source).length, 1);
    });
  });
}
